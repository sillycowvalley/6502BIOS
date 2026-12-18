namespace Hopper6502.Hopper.Tests;

/// <summary>The IDE's VM assembler: what it writes and what it refuses.</summary>
public class HasmTests
{
    private static ProgramFile Assemble(string source)
    {
        var result = Hasm.Assemble(source);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result.Program!;
    }

    [Fact]
    public void AProgramFileIsItsHeaderImageAndFixups()
    {
        var program = Assemble("""
            .GLOBALS
                word G
            .DATA
                HI "hi"
            .MAIN
                ENTER 0
                PUSHC HI
                PUSHG G
                RET 0
            """);
        Assert.Equal(new byte[] { 1, 0, 1, 0, 2, 0, 2, 0, (byte)'h', (byte)'i', 0 }, program.Image[..11]);
        Assert.Equal(11, program.Entry);
        Assert.Equal(new byte[] { (byte)OpCode.ENTER, 0, (byte)OpCode.PUSHC, 0, 0, (byte)OpCode.PUSHG, 21, 0, (byte)OpCode.RET, 0 },
            program.Image[11..]);
        Assert.Equal(2, program.GlobalsSize);
        Assert.Equal(new[] { 14, 17 }, program.Fixups);
        var bytes = program.ToBytes();
        Assert.Equal((byte)'H', bytes[0]);
        Assert.Equal((byte)'B', bytes[1]);
        Assert.Equal(ProgramFile.HeaderSize + program.Image.Length + 4, bytes.Length);
        var again = ProgramFile.Parse(bytes);
        Assert.Equal(program.Image, again.Image);
        Assert.Equal(program.Fixups, again.Fixups);
        Assert.Equal(program.Entry, again.Entry);
        Assert.Equal(program.GlobalsSize, again.GlobalsSize);
    }

    [Fact]
    public void JumpsAreRelativeToTheByteAfterThem()
    {
        var program = Assemble("""
            .MAIN
            top:
                JMPB ahead
                JMPB top
            ahead:
                RET 0
            """);
        Assert.Equal(new byte[] { (byte)OpCode.JMPB, 2, (byte)OpCode.JMPB, 0xFC, (byte)OpCode.RET, 0 }, program.Image);
    }

    [Theory]
    [InlineData(".MAIN\n    FOO\n", "unknown instruction")]
    [InlineData(".MAIN\n    PUSHIB 256\n", "is not a byte")]
    [InlineData(".MAIN\n    PUSHI\n", "needs an operand")]
    [InlineData(".MAIN\n    ADD 1\n", "takes no operand")]
    [InlineData(".MAIN\n    CALL Nowhere\n", "unknown name")]
    [InlineData(".MAIN\n    JMPB nowhere\n", "unknown label")]
    [InlineData(".MAIN\n    PUSHA LATE\n.CONST\n    LATE 3\n", "defined after its use")]
    [InlineData(".FUNC A\n    ENTER 0\n    RET 0\n", "no .MAIN")]
    [InlineData(".FUNC A\n    RET 0\n.MAIN\n    RET 0\n", "a .FUNC starts with ENTER")]
    [InlineData("    RET 0\n", "a section")]
    public void ErrorsNameTheirLine(string source, string message)
    {
        var result = Hasm.Assemble(source);
        Assert.False(result.Success);
        Assert.Contains(message, result.Messages[0].Text);
    }

    [Fact]
    public void AJumpOutOfReachIsRefused()
    {
        string source = ".MAIN\nfar:\n" + string.Concat(Enumerable.Repeat("    NOT\n", 130)) + "    JMPB far\n";
        var result = Hasm.Assemble(source);
        Assert.Contains("out of reach", result.Messages.Single().Text);
    }

    [Fact]
    public void TheSamplesAssemble()
    {
        foreach (string file in Directory.GetFiles(TestPaths.Repo("Applets/Hopper/VM/Samples"), "*.hsa"))
            Assert.True(Hasm.Assemble(File.ReadAllText(file)).Success, file);
    }
}
