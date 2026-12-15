using Xunit.Abstractions;

namespace Hopper6502.Asm.Tests;

/// <summary>The BIOS for each board: BIOS/BIOS.asm (v2) and BIOS/V3/BIOS.asm (v3).</summary>
public class BiosTests
{
    private readonly ITestOutputHelper output;

    public BiosTests(ITestOutputHelper output) { this.output = output; }

    [Theory]
    [InlineData(2)]
    [InlineData(3)]
    public void BiosAssembles(int board)
    {
        var options = new AssemblerOptions { Defines = new List<string>(AssemblerOptions.HopperSbcDefinesFor(board)) };
        var result = Assembler.Assemble(Path.Combine(TestPaths.Root, board == 3 ? "BIOS/V3/BIOS.asm" : "BIOS/BIOS.asm"), options);
        foreach (var m in result.Messages.Take(40)) output.WriteLine(m.ToString());
        output.WriteLine($"origin 0x{result.Origin:X4} end 0x{result.End:X4} size {result.Size} methods {result.Methods.Count}");
        Assert.True(result.Success);
    }
}

/// <summary>The living copies of the applets in Applets/ (built against Interface/).</summary>
public class RepoAppletTests
{
    private readonly ITestOutputHelper output;

    public RepoAppletTests(ITestOutputHelper output) { this.output = output; }

    [Theory]
    [InlineData("Applets/Editor/edit.asm")]
    [InlineData("Applets/VM/VM.asm")]
    [InlineData("Applets/VM/vasm.asm")]
    [InlineData("Applets/C/CC.asm")]
    [InlineData("Applets/C/CC2.asm")]
    [InlineData("Applets/Turbo/turbo.asm")]
    [InlineData("Applets/dot.asm")]
    [InlineData("Benchmarks/NRL.asm")]
    [InlineData("Benchmarks/Sieve.asm")]
    [InlineData("Benchmarks/Fibo.asm")]
    [InlineData("Benchmarks/Mandelbrot.asm")]
    [InlineData("Benchmarks/Crunch.asm")]
    public void AppletAssembles(string path)
    {
        var result = Assembler.Assemble(Path.Combine(TestPaths.Root, path));
        foreach (var m in result.Messages.Take(40)) output.WriteLine(m.ToString());
        output.WriteLine($"size {result.Size}");
        Assert.True(result.Success);
        Assert.True(result.IsApplet);
        Assert.Contains(result.Files, f => f.Replace('\\', '/').Contains("/Interface/"));
    }
}
