using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// mku shares asm's units (Applets/Asm); what only mku needs is between <c>#ifdef MKU</c> and its
/// <c>#else</c> or <c>#endif</c>, so asm is the same program with or without it.
/// </summary>
public class MkuTests
{
    private readonly ITestOutputHelper log;

    public MkuTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>A source without its <c>#ifdef MKU</c> parts (each <c>#else</c> part kept).</summary>
    internal static string WithoutMku(string text)
    {
        var kept = new StringBuilder();
        int state = 0;                                  // 0 outside, 1 in MKU's part, 2 in its #else
        foreach (string line in text.Replace("\r", "").Split('\n'))
        {
            string t = line.Trim();
            if (state == 0 && t == "#ifdef MKU") { state = 1; continue; }
            if (state != 0 && t == "#else") { state = 2; continue; }
            if (state != 0 && t == "#endif") { state = 0; continue; }
            if (state != 1) kept.Append(line).Append('\n');
        }
        Assert.Equal(0, state);
        return kept.ToString();
    }

    [Fact]
    public void AsmIsTheSameWithoutMkusParts()
    {
        string folder = TestPaths.Repo(Path.Combine("Applets", "Asm"));
        int blocks = 0;
        string? Read(string p)
        {
            if (!File.Exists(p)) return null;
            string text = File.ReadAllText(p);
            if (Path.GetFullPath(p).StartsWith(folder, StringComparison.Ordinal) && text.Contains("#ifdef MKU"))
            {
                blocks++;
                return WithoutMku(text);
            }
            return text;
        }
        var without = Assembler.Assemble(Path.Combine(folder, "asm.asm"), new AssemblerOptions { ReadFile = Read });
        Assert.True(without.Success, string.Join("\n", without.Messages));
        var asm = Builds.Applet("Asm/asm.asm");
        log.WriteLine($"asm: {asm.End - asm.Origin:N0} bytes, ends at 0x{asm.End - 1:X4}; {blocks} files with MKU parts");
        Assert.True(blocks > 0);
        Assert.Equal(asm.Memory[asm.Origin..asm.End], without.Memory[without.Origin..without.End]);
    }
}
