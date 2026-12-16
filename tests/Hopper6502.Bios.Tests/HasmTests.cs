using System.Text;
using Hopper6502.Hopper;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The board's vasm (Applets/Hopper/VM/hasm.asm) against the IDE's <see cref="Hasm"/>: the same program
/// files, byte for byte; and its errors.
/// </summary>
public class HasmTests
{
    private readonly ITestOutputHelper log;

    public HasmTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Board(params (string Name, string Source)[] sources)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/hasm", Builds.Applet("Hopper/VM/hasm.asm").Image, true);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("bin/hvmf", Builds.Applet("Hopper/VM/hvmf.asm").Image, true);
        foreach (var (name, source) in sources) m.Disk.Write(name, Encoding.ASCII.GetBytes(source), false);
        m.Boot();
        return m;
    }

    private string Run(BiosMachine m, string line, long maxCycles = 4_000_000_000)
    {
        string text = m.Command(line, maxCycles).Replace("\r", "");
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    public static IEnumerable<object[]> Samples() =>
        Directory.GetFiles(TestPaths.Repo("Applets/Hopper/VM/Samples"), "*.hsa").Select(f => new object[] { Path.GetFileName(f) });

    [Theory]
    [MemberData(nameof(Samples))]
    public void TheBoardWritesWhatTheIdeWrites(string sample)
    {
        string source = File.ReadAllText(TestPaths.Repo(Path.Combine("Applets/Hopper/VM/Samples", sample)));
        string name = Path.GetFileNameWithoutExtension(sample).ToLowerInvariant();
        var m = Board((name + ".hsa", source));
        Assert.Equal($"{name} Created\n", Run(m, "hasm " + name));
        var file = m.Disk.Files().Single(f => f.Name == name);
        Assert.False(file.Executable);
        byte[] expected = Hasm.Assemble(source).Program!.ToBytes();
        Assert.Equal(expected, m.Disk.Read(name));
    }

    [Fact]
    public void AFloatProgramIsMarkedAndRunsInHvmf()
    {
        const string source = """
            .MAIN
                ENTER 0
                PUSHI 0x3FC0        ; 1.5: the high word first, as a long
                PUSHI0
                PUSHI 0x4020        ; 2.5
                PUSHI0
                FADD
                PUSHIB 2            ; two digits after the point
                SYS 40              ; FloatToString
                SYS 1
                SYS 2
                RET 0
            """;
        var m = Board(("float.hsa", source));
        Assert.Equal("float Created\n", Run(m, "hasm float"));
        byte[] expected = Hasm.Assemble(source).Program!.ToBytes();
        Assert.Equal(1, expected[3]);                           // the flags: it needs the float part
        Assert.Equal(expected, m.Disk.Read("float"));
        Assert.Equal("4.00\n", Run(m, "hvm float"));           // hvm hands it to hvmf
        Assert.Equal("4.00\n", Run(m, "hvmf float"));
        Assert.Equal("4.00\n", Run(m, "float"));               // vm, then hvm, hand it on
        Assert.Equal("usage: hvmf name\n", Run(m, "hvmf"));
    }

    [Fact]
    public void HvmRunsWhatHasmWrites()
    {
        string source = File.ReadAllText(TestPaths.Repo("Applets/Hopper/VM/Samples/Hello.hsa"));
        var m = Board(("hello.hsa", source));
        Run(m, "hasm hello");
        Assert.Equal("Hello, World!\n", Run(m, "hvm hello"));
    }

    [Fact]
    public void EveryOperandKind()
    {
        // constants before and after, data, globals, labels back and ahead, a call ahead
        string source = """
            ; every operand kind
            .CONST
                SEVEN 7
                BIG 0x1234
                NEG -2
            .DATA
                TEXT "a \"quoted\"\tline\n"
                byte BYTES 1, 2, SEVEN, 255, -1
                word WORDS 0x1234, BIG, -2
            .GLOBALS
                word G
                long L
            .FUNC Later
                ENTER 0
                RET 0
            .MAIN
                ENTER 1
            back:
                PUSHI BIG
                PUSHIB SEVEN
                PUSHIB NEG
                PUSHIB 'x'
                PUSHA TEXT
                PUSHA BYTES
                PUSHA 0x0700
                PUSHA BIG
                PUSHC TEXT
                PUSHG G
                STGL L
                CALL Later
                CALL Ahead
                JMPB back
                JZB ahead
                JMP back
                JZ ahead
            ahead:
                JLE back
                ; the fused forms' operands, and the instructions behind EXT
                JLELI 0, 8190, back
                JNELI 0 SEVEN ahead2
                ADDLL 0, 0
                PUSHL2 0 0
                PADDUI 0, SEVEN
                AGETGL G, 0
                ASETGL WORDS 0
                AGETLL 0 0
                ADDL
                BIOS 3
                PUSHZP 0x80
                READW
            ahead2:
                RET 1
            .FUNC Ahead
                ENTER 0
            loop:
                JMP loop
                RET 0
            """;
        var ide = Hasm.Assemble(source);
        Assert.True(ide.Success, string.Join("\n", ide.Messages));
        var m = Board(("ops.hsa", source));
        Assert.Equal("ops Created\n", Run(m, "hasm ops"));
        Assert.Equal(ide.Program!.ToBytes(), m.Disk.Read("ops"));
    }

    [Theory]
    [InlineData(".MAIN\n    FOO\n", "OpCode expected")]
    [InlineData(".MAIN\n    PUSHIB 256\n", "Byte expected")]
    [InlineData(".MAIN\n    PUSHI NOTHING\n", "Undefined symbol")]
    [InlineData(".MAIN\n    CALL Nowhere\n", "Undefined symbol")]
    [InlineData(".MAIN\n    JMPB nowhere\n", "Undefined label")]
    [InlineData(".FUNC A\n    RET 0\n", ".MAIN required")]
    [InlineData(".CONST\n    A 1\n    A 2\n.MAIN\n", "Already defined")]
    public void ErrorsAreReported(string source, string message)
    {
        var m = Board(("bad.hsa", source));
        string text = Run(m, "hasm bad");
        Assert.Contains(message, text);
        Assert.DoesNotContain(m.Disk.Files(), f => f.Name == "bad");
        Assert.False(Hasm.Assemble(source).Success);
    }

    [Fact]
    public void AMissingSourceIsReported()
    {
        var m = Board();
        Assert.Contains("Source Not Found", Run(m, "hasm nothing"));
    }

    [Fact]
    public void VasmPrintsOnlyItsResult()
    {
        var m = Board(("hello.hsa", File.ReadAllText(TestPaths.Repo("Applets/Hopper/VM/Samples/Hello.hsa"))));
        Assert.Equal("hello Created\n", Run(m, "hasm hello"));
    }

    [Fact]
    public void VasmStopsCleanlyWhenMemoryRunsOut()
    {
        // thousands of labels in one function: their nodes fill the heap
        var source = new StringBuilder(".MAIN\n");
        for (int i = 0; i < 3500; i++) source.Append($"L{i:D4}:\n");
        source.Append("    HALT\n");
        var m = Board(("big.hsa", source.ToString()));
        string text = Run(m, "hasm big", 8_000_000_000);
        Assert.Contains("Failed to create new label", text);
        Assert.DoesNotContain("Created", text);
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Name == "big");
        Assert.Contains("memory 54526 bytes free", Run(m, "mem"));   // the heap is whole again
        m.Disk.Check();
    }
}
