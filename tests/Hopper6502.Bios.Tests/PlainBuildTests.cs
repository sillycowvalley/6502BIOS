namespace Hopper6502.Bios.Tests;

/// <summary>
/// The benchmarks built without the optimiser, and with only the optimisations the board's own
/// assembler makes (AssemblerOptions.AsTheBoard), run as the optimised builds do.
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
        var board = Builds.Board(source);
        var optimised = Builds.Get(TestPaths.Repo(source));
        Assert.True(plain.Size >= board.Size && board.Size >= optimised.Size,
            $"{source}: plain {plain.Size} bytes, as the board {board.Size}, optimised {optimised.Size}");
        foreach (var build in new[] { plain, board })
        {
            var m = new BiosMachine(boot: false);
            m.Disk.Write("prog", build.Image, true);
            m.Boot();
            string text = m.Command("prog", 20_000_000_000);
            Assert.Contains(expected, text);
            Assert.DoesNotContain(" ms", text);
        }
    }
}
