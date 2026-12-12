using Hopper6502.Asm;

namespace Hopper6502.Asm.Tests;

/// <summary>
/// Assembling without the optimiser (AssemblerOptions.Optimise = false): the layout the board's own
/// assembler (Applets/Asm) produces, byte for byte.
/// </summary>
public class PlainBuildTests
{
    private static string Plain(string program, params (string name, string text)[] units)
    {
        var files = new Dictionary<string, string>(StringComparer.Ordinal) { [Source.PathOf("Main.asm")] = program };
        foreach (var (name, text) in units) files[Source.PathOf(name + ".asm")] = text;
        var result = Assembler.Assemble(Source.PathOf("Main.asm"), new AssemblerOptions
        {
            ReadFile = path => files.TryGetValue(path, out var t) ? t : null,
            Optimise = false,
        });
        return Source.Hex(Source.Bytes(result));
    }

    private static string Applet(string body, string declarations = "") =>
        Plain("program Test\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n" + declarations + "\nHopper()\n{\n" + body + "\n}\n}\n");

    [Fact]
    public void JumpsStayAsWritten()
    {
        // the then-branch's jump to the end stays a BRA (the optimiser would make it an RTS)
        Assert.Equal("F0 03 E8 80 01 CA 60", Applet("if (NZ) { INX } else { DEX }"));
    }

    [Fact]
    public void EveryMethodEndsWithItsRts()
    {
        // return; then the closing RTS: both are kept
        Assert.Equal("D0 01 60 E8 60", Applet("if (Z) { return; } INX"));
    }

    [Fact]
    public void MethodsAreCalledNotCopiedAndPlacedInOrderOfFirstUse()
    {
        // small methods stay JSRs (no inlining, no tail call); b is used before a, so it comes first
        Assert.Equal("20 07 0B 20 09 0B 60 E8 60 CA 60", Applet("b(); a();", "a() { DEX } b() { INX }"));
    }

    [Fact]
    public void DataFollowsTheCode()
    {
        // LDA msg: absolute (data addresses are not known while compiling), then the string after the code
        Assert.Equal("AD 04 0B 60 68 69 00", Applet("LDA msg", "const string msg = \"hi\";"));
    }

    [Fact]
    public void InlineMethodsAreStillCopied()
    {
        // 'inline' is part of the language, not an optimisation
        Assert.Equal("E8 E8 60", Applet("two();", "two() inline { INX INX }"));
    }
}
