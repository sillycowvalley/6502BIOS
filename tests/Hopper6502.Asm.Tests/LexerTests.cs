namespace Hopper6502.Asm.Tests;

public class LexerTests
{
    private static AssemblyResult Build(string body)
    {
        string path = Path.Combine(Path.GetTempPath(), "LexerTest.asm");
        string source = "program LexerTest\n{\n    #define CPU_65C02\n    #define HOPPER_BIOS_APPLET\n" + body + "\n}\n";
        return Assembler.Assemble(path, new AssemblerOptions { ReadFile = p => p == path ? source : null });
    }

    [Fact]
    public void HexEscapesInStringsAndCharacters()
    {
        var result = Build("""
                const string clear = "\x1B[2J\e\n";
                Hopper()
                {
                    LDA #(clear % 256)
                    LDA #'\x41'
                    LDA #'\x7'
                }
            """);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        int at = result.Symbols["LexerTest.clear"];
        Assert.Equal(new byte[] { 0x1B, (byte)'[', (byte)'2', (byte)'J', 0x1B, (byte)'\n', 0 }, result.Memory[at..(at + 7)]);
        int code = result.Origin;
        Assert.Equal(new byte[] { 0xA9, 0x41, 0xA9, 0x07 }, result.Memory[(code + 2)..(code + 6)]);
    }
}
