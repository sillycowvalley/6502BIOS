namespace Hopper6502.Bios.Tests;

/// <summary>
/// The benchmarks built without the optimiser (the layout the board's own assembler produces) run as
/// the optimised builds do.
/// </summary>
public class PlainBuildTests
{
    /// <summary>A row of the Mandelbrot picture (its second).</summary>
    internal const string MandelbrotRow = ".......,,,,,,,,,,,,,,,,,,,,,'''''''''~~~==+%*O  ;;%=~~~~''''',,,,,,,,,.........";

    [Theory]
    [InlineData("Benchmarks/Sieve.asm", "1899 primes")]
    [InlineData("Benchmarks/Fibo.asm", "Fibo (16) = 987")]
    [InlineData("Benchmarks/NRL.asm", "500500")]
    [InlineData("Benchmarks/Crunch.asm", "Finished.")]
    [InlineData("Benchmarks/Mandelbrot.asm", PlainBuildTests.MandelbrotRow)]
    public void BenchmarksRun(string source, string expected)
    {
        var plain = Builds.Plain(source);
        var optimised = Builds.Get(TestPaths.Repo(source));
        Assert.True(plain.Size >= optimised.Size, $"{source}: plain {plain.Size} bytes, optimised {optimised.Size}");
        var m = new BiosMachine(boot: false);
        m.Disk.Write("prog", plain.Image, true);
        m.Boot();
        string text = m.Command("prog", 20_000_000_000);
        Assert.Contains(expected, text);
        Assert.DoesNotContain(" ms", text);
    }
}
