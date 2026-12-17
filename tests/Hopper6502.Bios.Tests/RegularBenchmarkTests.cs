using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The regular benchmarks (Benchmarks/*.asm, and sieve.c, mandel.c, crunch.c and Fibo.c from Applets/C/Samples compiled by cc on
/// the board) on the v2 board at 14.7456 MHz: each is built, run by name,
/// its printed result checked, and its emulated cycles reported (from the command's Enter to the next
/// prompt: the program's load, its output and its exit included). The figures are in Benchmarks/README.md;
/// each test fails if its benchmark gets more than 10% slower than the recorded figure.
/// </summary>
public class RegularBenchmarkTests
{
    private const double Hz = HopperSbcV2.FastClockHz;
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

    /// <summary>
    /// Compiles the C sample (Applets/C/Samples) with cc, which chains to asm, on the board (CcTests.Card), runs it
    /// and returns its output, without CRs.
    /// </summary>
    private string RunC(string sample, long recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample).ToLowerInvariant();
        var m = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)));
        string built = CcTests.Compile(m, name);
        Assert.Contains("Wrote " + name + ".asm", built);
        Assert.Contains(name + ": ", built);
        return Time(m, "/c/" + name, m.Disk.Read("c/" + name).Length, recorded);
    }

    /// <summary>
    /// Compiles the Hopper benchmark (Benchmarks/*.hs) with the IDE's compiler, puts it on the card as a VM
    /// program beside /bin/hvm, runs it as hvm NAME and returns its output, without CRs.
    /// </summary>
    private string RunHopper(string file, string name, long recorded)
    {
        var result = Hopper6502.Hopper.Compiler.HopperCompiler.Compile(TestPaths.Repo(Path.Combine("Benchmarks", file)),
            new Hopper6502.Hopper.Compiler.HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("bin/hvmf", Builds.Applet("Hopper/VM/hvmf.asm").Image, true);
        byte[] bytes = result.Program!.ToBytes();
        m.Disk.Write(name, bytes, (byte)0x20);
        m.Boot();
        return Time(m, "hvm " + name, bytes.Length, recorded);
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
        log.WriteLine($"{name}: {size} bytes, {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"{name}: {cycles} cycles, recorded {recorded}");
        return text;
    }

    [Fact]
    public void Sieve()
    {
        string text = Run("Sieve.asm", "SIEVE", Recorded.Sieve);
        Assert.Equal("10 iterations\n\n1899 primes\n", text);
    }

    [Fact]
    public void SieveC()
    {
        string text = RunC("sieve.c", Recorded.SieveC);
        Assert.Equal("10 iterations\n\n1899 primes\n", text);
    }

    [Fact]
    public void Fibo()
    {
        string text = Run("Fibo.asm", "FIBO", Recorded.Fibo);
        Assert.Equal("Fibo (16) = 987\n", text);
    }

    [Fact]
    public void Mandelbrot()
    {
        string text = Run("Mandelbrot.asm", "MANDELBRO", Recorded.Mandelbrot);
        Assert.Equal(MandelbrotPicture(), text);
    }

    [Fact]
    public void MandelbrotC()
    {
        string text = RunC("mandel.c", Recorded.MandelbrotC);
        Assert.Equal(MandelbrotPicture(), text);
    }

    [Fact]
    public void InterfaceAge()
    {
        string text = Run("Crunch.asm", "CRUNCH", Recorded.InterfaceAge);
        Assert.Equal("Starting:\n" + CruncherNumbers() + "\x07\nFinished.\n", text);
        Assert.Equal(169, CruncherNumbers().Split(' ', StringSplitOptions.RemoveEmptyEntries).Length);

    }

    [Fact]
    public void InterfaceAgeC()
    {
        string text = RunC("crunch.c", Recorded.InterfaceAgeC);
        Assert.Equal("Starting:\n" + CruncherNumbers() + "\x07\nFinished.\n", text);
    }

    [Fact]
    public void FiboC()
    {
        string text = RunC("Fibo.c", Recorded.FiboC);
        Assert.Equal("Fibo (16) = 987\n", text);
    }

    /// <summary>
    /// fmandel.c, the float Mandelbrot on the OLED (an SSD1306 on the I2C header): the whole picture, each
    /// pixel as .NET's single precision draws it.
    /// </summary>
    [Fact]
    public void FloatMandelbrotC()
    {
        var oled = new Ssd1306();
        var m = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "fmandel.c")), oled);
        string built = CcTests.Compile(m, "fmandel");
        Assert.Contains("fmandel: ", built);
        string text = Time(m, "/c/fmandel", m.Disk.Read("c/fmandel").Length, Recorded.FloatMandelbrotC);
        Assert.Equal("", text);
        for (int py = 0; py < 64; py++)
        {
            float cy = (py - 32) * 0.0390625f;
            for (int px = 0; px < 128; px++)
            {
                float cx = px * 0.0234375f - 2.1f;
                float zx = 0, zy = 0;
                int n = 0;
                while (n < 24)
                {
                    float xx = zx * zx, yy = zy * zy;
                    if (xx + yy > 4.0f) break;
                    zy = 2.0f * zx * zy + cy;
                    zx = xx - yy + cx;
                    n++;
                }
                Assert.True(oled.Lit(px, py) == (n == 24), $"({px}, {py})");
            }
        }
    }

    [Fact]
    public void SieveHopper()
    {
        string text = RunHopper("Sieve.hs", "hsieve", Recorded.SieveHopper);
        Assert.Equal("10 iterations\n1899 primes\n", text);
    }

    [Fact]
    public void FiboHopper()
    {
        string text = RunHopper("Fibo.hs", "hfibo", Recorded.FiboHopper);
        Assert.Equal("Fibo (16) = 987\n", text);
    }

    [Fact]
    public void FloatMandelbrotHopper()
    {
        int inside = 0;
        for (int py = 0; py < 64; py++)
        {
            float cy = (py - 32) * 0.0390625f;
            for (int px = 0; px < 128; px++)
            {
                float cx = px * 0.0234375f - 2.1f;
                float zx = 0, zy = 0;
                int n = 0;
                while (n < 24)
                {
                    float xx = zx * zx, yy = zy * zy;
                    if (xx + yy > 4.0f) break;
                    zy = 2.0f * zx * zy + cy;
                    zx = xx - yy + cx;
                    n++;
                }
                if (n == 24) inside++;
            }
        }
        Assert.Equal($"{inside} points inside\n", RunHopper("FMandelbrot.hs", "hfmandel", Recorded.FloatMandelbrotHopper));
    }

    [Fact]
    public void MandelbrotHopper()
    {
        string text = RunHopper("Mandelbrot.hs", "hmandel", Recorded.MandelbrotHopper);
        Assert.Equal(MandelbrotPicture(), text);
    }

    [Fact]
    public void InterfaceAgeHopper()
    {
        string text = RunHopper("Crunch.hs", "hcrunch", Recorded.InterfaceAgeHopper);
        Assert.Equal("Starting:\n" + CruncherNumbers() + "\x07\nFinished.\n", text);
    }

    [Fact]
    public void NrlHopper()
    {
        string text = RunHopper("NRL.hs", "hnrl", Recorded.NrlHopper);
        Assert.Equal("..........500500\n", text);
    }

    [Fact]
    public void Nrl()
    {
        string text = Run("NRL.asm", "NRL", Recorded.Nrl);
        Assert.Equal("Noel's RetroLab Benchmark\n..........\n500500\n", text);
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
    internal static string CruncherNumbers()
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

    /// <summary>The cycles in Benchmarks/README.md (14.7456 MHz).</summary>
    internal static class Recorded
    {
        public const long Sieve = 10_591_381;
        public const long Fibo = 121_801;
        public const long Mandelbrot = 43_159_278;
        public const long InterfaceAge = 27_974_689;
        public const long Nrl = 1_438_197;
        public const long SieveC = 9_826_362;
        public const long MandelbrotC = 36_156_299;
        public const long InterfaceAgeC = 25_700_511;
        public const long FiboC = 262_081;
        public const long FloatMandelbrotC = 333_347_564;
        public const long SieveHopper = 127_007_717;
        public const long FiboHopper = 1_957_235;
        public const long MandelbrotHopper = 85_199_088;
        public const long InterfaceAgeHopper = 72_034_950;
        public const long NrlHopper = 3_162_188;
        public const long FloatMandelbrotHopper = 505_478_897;
    }
}
