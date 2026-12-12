using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The regular benchmarks (Benchmarks/*.asm, and sieve.c and mandel.c from Applets/C/Samples compiled by CC on
/// the board) on the v2 board at 14 MHz: each is built, run by name,
/// its printed result checked, and its emulated cycles reported (from the command's Enter to the next
/// prompt: the program's load, its output and its exit included). The figures are in Benchmarks/README.md;
/// each test fails if its benchmark gets more than 10% slower than the recorded figure.
/// </summary>
public class RegularBenchmarkTests
{
    private const double Hz = 14_000_000;
    private readonly ITestOutputHelper log;

    public RegularBenchmarkTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>Builds the benchmark, runs it as NAME and returns its output, without CRs.</summary>
    private string Run(string file, string name, long recorded)
    {
        var build = Builds.Benchmark(file);
        var m = new BiosMachine(boot: false);
        m.Disk.Write(name, build.Image, true);
        m.Boot();
        return Time(m, name, build.Size, recorded);
    }

    /// <summary>Compiles the C sample (Applets/C/Samples) with CC on the board, runs it and returns its output, without CRs.</summary>
    private string RunC(string sample, long recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write(sample, File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample))), false);
        m.Boot();
        string compile = m.Command("cc " + name, 8_000_000_000);
        var program = m.Disk.Files().SingleOrDefault(f => f.Name == name && f.Executable);
        Assert.True(program != null, compile);
        return Time(m, name, m.Disk.Read(name).Length, recorded);
    }

    /// <summary>
    /// Compiles the C sample (Applets/C/Samples) with cca and asm on the board (CcaTests.Card), runs it
    /// and returns its output, without CRs.
    /// </summary>
    private string RunCca(string sample, long recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var m = CcaTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)));
        Assert.Contains("Wrote " + name + ".asm", m.Command("cca " + name, 8_000_000_000));
        Assert.Contains(name + ": ", m.Command("asm " + name, 20_000_000_000));
        return Time(m, "/c/" + name, m.Disk.Read("c/" + name).Length, recorded);
    }

    /// <summary>Runs NAME, checks its cycles against the recorded figure and returns its output, without CRs.</summary>
    private string Time(BiosMachine m, string name, int size, long recorded)
    {
        m.Mark();
        m.Type(name + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
        long cycles = m.LastMatchCycle - start;
        log.WriteLine(text);
        log.WriteLine($"{name}: {size} bytes, {cycles:N0} cycles, {cycles / Hz:F3} s at 14 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"{name}: {cycles} cycles, recorded {recorded}");
        return text;
    }

    [Fact]
    public void Sieve()
    {
        string text = Run("Sieve.asm", "SIEVE", Recorded.Sieve);
        Assert.StartsWith("10 iterations\n\n1899 primes\n", text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void SieveC()
    {
        string text = RunC("sieve.c", Recorded.SieveC);
        Assert.StartsWith("10 iterations\n\n1899 primes\n", text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void SieveCca()
    {
        string text = RunCca("sieve.c", Recorded.SieveCca);
        Assert.StartsWith("10 iterations\n\n1899 primes\n", text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void Fibo()
    {
        string text = Run("Fibo.asm", "FIBO", Recorded.Fibo);
        Assert.StartsWith("Fibo (16) = 987\n", text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void Mandelbrot()
    {
        string text = Run("Mandelbrot.asm", "MANDELBRO", Recorded.Mandelbrot);
        Assert.StartsWith(MandelbrotPicture(), text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void MandelbrotC()
    {
        string text = RunC("mandel.c", Recorded.MandelbrotC);
        Assert.StartsWith(MandelbrotPicture(), text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void MandelbrotCca()
    {
        string text = RunCca("mandel.c", Recorded.MandelbrotCca);
        Assert.StartsWith(MandelbrotPicture(), text);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void InterfaceAge()
    {
        string text = Run("InterfaceAge.asm", "INTERFACE", Recorded.InterfaceAge);
        Assert.StartsWith("Starting:\n" + CruncherNumbers() + "\x07\nFinished.\n", text);
        Assert.Equal(169, CruncherNumbers().Split(' ', StringSplitOptions.RemoveEmptyEntries).Length);
        Assert.Matches(@"\n\d+ ms\n$", text);
    }

    [Fact]
    public void Nrl()
    {
        string text = Run("NRL.asm", "NRL", Recorded.Nrl);
        Assert.StartsWith("Noel's RetroLab Benchmark\n..........\n500500\n", text);
        Assert.Matches(@"\n\d+ ms\n\d+ seconds\n$", text);
    }

    /// <summary>The picture the Mandelbrot listing draws, computed here in C#, the listing's C line for line.</summary>
    internal static string MandelbrotPicture()
    {
        const string glyphs = ".,'~=+:;*%&$OXB#";
        var sb = new StringBuilder();
        for (int y = -12; y <= 12; y++)
        {
            for (int x = -49; x <= 29; x++)
            {
                int c = x * 229 / 100, d = y * 416 / 100;
                int a = c, b = d, n = 0;
                while (n < 16)
                {
                    int q = b / 50;
                    int s = b - q * 50;
                    int t = (a * a - b * b) / 50 + c;
                    b = 2 * (a * q + a * s / 50) + d;
                    a = t;
                    int p = a / 50;
                    q = b / 50;
                    if (p * p + q * q >= 5) break;
                    n++;
                }
                sb.Append(n < 16 ? glyphs[n] : ' ');
            }
            sb.Append('\n');
        }
        return sb.ToString();
    }

    /// <summary>The numbers the Prime Number Cruncher prints, each followed by a space.</summary>
    private static string CruncherNumbers()
    {
        var sb = new StringBuilder();
        for (int n = 1; n <= 1000; n++)
        {
            bool composite = false;
            for (int k = 2; k <= 500; k++)
            {
                int l = n / k;
                if (l == 0) break;
                if (l != 1 && l * k == n) { composite = true; break; }
            }
            if (!composite) sb.Append(n).Append(' ');
        }
        return sb.ToString();
    }

    /// <summary>The cycles in Benchmarks/README.md (14 MHz).</summary>
    internal static class Recorded
    {
        public const long Sieve = 10_592_259;
        public const long Fibo = 137_159;
        public const long Mandelbrot = 58_297_634;
        public const long InterfaceAge = 55_528_883;
        public const long Nrl = 1_996_208;
        public const long SieveC = 151_265_409;
        public const long MandelbrotC = 231_294_144;
        public const long SieveCca = 20_984_215;
        public const long MandelbrotCca = 67_536_910;
    }
}
