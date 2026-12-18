using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Blink, sieve, Fibo, Mandelbrot and the Interface Age cruncher in C (Applets/C/Samples), Hopper Assembly
/// (Benchmarks), VM assembly (Applets/VM/Samples) and Hopper's (Applets/Hopper/VM/Samples): the same work in four
/// languages. The card is set up as the IDE's Install /usr leaves it (the sources in /usr/src/c, /usr/src/asm and
/// /usr/src/vasm, the units asm uses in /usr/include), and each program is built on the emulated v2 board at
/// 14.7456 MHz by cc, asm or vasm in its folder and run there; a Hopper one is built by the IDE's Hasm (Hopper is
/// built in the IDE) into /usr/src/hasm and run by hvm. Each version prints the same text, and each fails if it gets
/// more than 10% slower than its figure in Benchmarks/README.md; the blinks toggle pin 0 the same way and
/// stop on a key with "Stopped".
/// </summary>
public class SameWorkTests
{
    private const double Hz = HopperSbcV2.FastClockHz;
    private readonly ITestOutputHelper log;

    public SameWorkTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The language: its folder under /usr/src and the command that builds "name" there.</summary>
    public enum Language { C, Asm, Vm, Hopper }

    /// <summary>A card with cc, asm, vasm, vm and hvm in /bin and /usr as Install /usr fills it; the Hopper
    /// samples (Hopper Assembly) assembled by the IDE's Hasm into /usr/src/hasm, as the IDE builds them.</summary>
    private static BiosMachine UsrBoard()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("bin/cc2", Builds.Applet("C/CC2.asm").Image, true);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.Write("bin/vasm", Builds.Applet("VM/vasm.asm").Image, true);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/src", "usr/src/c", "usr/src/vasm", "usr/src/hasm", "usr/src/asm", "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c" })
            m.Disk.MakeFolder(folder);
        Copy(m, "Applets/C/Samples", "*.c", "usr/src/c");
        Copy(m, "Applets/VM/Samples", "*.vma", "usr/src/vasm");
        foreach (string file in Directory.GetFiles(TestPaths.Repo("Applets/Hopper/VM/Samples"), "*.hsa"))
        {
            var built = Hopper6502.Hopper.Hasm.Assemble(File.ReadAllText(file));
            Assert.True(built.Program != null, file);
            m.Disk.Write("usr/src/hasm/" + Path.GetFileNameWithoutExtension(file).ToLowerInvariant(), built.Program!.ToBytes(), (byte)0x20);
        }
        Copy(m, "Benchmarks", "*.asm", "usr/src/asm");
        Copy(m, "Applets/System", "*.asm", "usr/include/system");
        Copy(m, "Interface", "*.asm", "usr/include/interface");
        Copy(m, "Applets/C/Runtime", "*.asm", "usr/include/c");
        m.Boot();
        return m;
    }

    /// <summary>Copies a repository folder's files onto the card with lower-case names, as Install /usr does.</summary>
    private static void Copy(BiosMachine m, string repoFolder, string pattern, string diskFolder)
    {
        foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), pattern).OrderBy(f => f, StringComparer.Ordinal))
        {
            string name = Path.GetFileName(file).ToLowerInvariant();
            if (name.Length > 15 && name.EndsWith(".asm")) name = name[..^4];
            byte[] data = File.ReadAllBytes(file);
            if (name.Length > 15 || data.Length > 0x7FFF) continue;
            m.Disk.Write(diskFolder + "/" + name, data, false);
        }
    }

    private static string Folder(Language language) => language switch { Language.C => "c", Language.Asm => "asm", Language.Vm => "vasm", _ => "hasm" };

    /// <summary>Builds "name" on the board in its language's /usr/src folder and leaves that the current folder.</summary>
    private BiosMachine Build(Language language, string name)
    {
        var m = UsrBoard();
        string folder = Folder(language);
        m.Command("cd /usr/src/" + folder);
        if (language == Language.Hopper) return m;          // built by the IDE (UsrBoard)
        string command = language switch { Language.C => $"cc {name}", Language.Asm => $"asm {name}.asm {name}", _ => $"vasm {name}" };
        string text = m.Command(command, 20_000_000_000).Replace("\r", "");
        if (language == Language.C)
            text += m.FollowChain().Replace("\r", "");     // cc2 and the asm it chains to
        log.WriteLine($"$ {command}\n{text}");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == $"/usr/src/{folder}/{name}"), text);
        return m;
    }

    [Theory]
    [InlineData(Language.Asm, Recorded.SieveAsm)]
    [InlineData(Language.C, Recorded.SieveC)]
    [InlineData(Language.Vm, Recorded.SieveVm)]
    [InlineData(Language.Hopper, Recorded.SieveHvm)]
    public void Sieve(Language language, long recorded)
    {
        string text = Run(language, "sieve", recorded);
        Assert.Equal("10 iterations\n\n1899 primes\n", text);
    }

    /// <summary>Sieve.vma with its strike loop as inline 6502 code (NATIVE ... RESUME): the same output.</summary>
    [Fact]
    public void SieveWithANativeLoop()
    {
        string text = Run(Language.Vm, "sievenat", Recorded.SieveNatVm);
        Assert.Equal("10 iterations\n\n1899 primes\n", text);
    }

    /// <summary>Sieve.vma with each pass (fill, scan, strike) as inline 6502 code in a function: the same output.</summary>
    [Fact]
    public void SieveWithANativePass()
    {
        string text = Run(Language.Vm, "sievepass", Recorded.SievePassVm);
        Assert.Equal("10 iterations\n\n1899 primes\n", text);
    }

    [Theory]
    [InlineData(Language.Asm, Recorded.FiboAsm)]
    [InlineData(Language.C, Recorded.FiboC)]
    [InlineData(Language.Vm, Recorded.FiboVm)]
    [InlineData(Language.Hopper, Recorded.FiboHvm)]
    public void Fibo(Language language, long recorded)
    {
        string text = Run(language, "fibo", recorded);
        Assert.Equal("Fibo (16) = 987\n", text);
    }

    [Theory]
    [InlineData(Language.Asm, "mandelbrot", Recorded.MandelbrotAsm)]
    [InlineData(Language.C, "mandel", Recorded.MandelbrotC)]
    [InlineData(Language.Vm, "mandel", Recorded.MandelbrotVm)]
    [InlineData(Language.Hopper, "mandel", Recorded.MandelbrotHvm)]
    public void Mandelbrot(Language language, string name, long recorded)
    {
        string text = Run(language, name, recorded);
        Assert.Equal(RegularBenchmarkTests.MandelbrotPicture(), text);
    }

    [Theory]
    [InlineData(Language.Asm, Recorded.CrunchAsm)]
    [InlineData(Language.C, Recorded.CrunchC)]
    [InlineData(Language.Vm, Recorded.CrunchVm)]
    [InlineData(Language.Hopper, Recorded.CrunchHvm)]
    public void InterfaceAge(Language language, long recorded)
    {
        string text = Run(language, "crunch", recorded);
        Assert.Equal("Starting:\n" + RegularBenchmarkTests.CruncherNumbers() + "\x07\nFinished.\n", text);
    }

    /// <summary>The line that runs "name": a Hopper program through hvm.</summary>
    private static string Typed(Language language, string name) => language == Language.Hopper ? "hvm " + name : name;

    /// <summary>Builds "name" on the board, runs it there and checks its cycles; returns its output without CRs.</summary>
    private string Run(Language language, string name, long recorded)
    {
        var m = Build(language, name);
        m.Mark();
        m.Type(Typed(language, name) + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
        long cycles = m.LastMatchCycle - start;
        log.WriteLine(text);
        log.WriteLine($"{name} ({language}): {m.Disk.Read($"usr/src/{Folder(language)}/{name}").Length} bytes, {cycles:N0} cycles, {cycles / Hz:F2} s at 14.7456 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"{name} ({language}): {cycles} cycles, recorded {recorded}");
        m.Disk.Check();
        return text;
    }

    [Theory]
    [InlineData(Language.Asm)]
    [InlineData(Language.C)]
    [InlineData(Language.Vm)]
    [InlineData(Language.Hopper)]
    public void BlinkTogglesPinZeroUntilAKey(Language language)
    {
        var m = Build(language, "blink");
        var port = m.Sbc.Via.A;
        var levels = new List<(int Level, long Cycle)>();
        port.Changed += () =>
        {
            int level = (port.Direction & 1) != 0 ? port.Output & 1 : -1;
            if (level >= 0 && (levels.Count == 0 || levels[^1].Level != level)) levels.Add((level, m.Cycles));
        };
        m.Mark();
        m.Type(Typed(language, "blink") + "\r");
        m.Run(HopperSbcV2.FastClockHz * 9 / 2); // 4.5 seconds: on, off, on, off, on
        Assert.Equal(new[] { 0, 1, 0, 1, 0 }, levels.Select(l => l.Level).Take(5).ToArray());
        // a second on and a second off, as near as the BIOS clock gives
        for (int i = 2; i < 5; i++)
        {
            double seconds = (levels[i].Cycle - levels[i - 1].Cycle) / Hz;
            log.WriteLine($"blink ({language}): {(levels[i].Level == 1 ? "off" : "on")} for {seconds:F3} s");
            Assert.InRange(seconds, 0.99, 1.02);
        }
        m.Type("x");
        string text = m.WaitFor("$ ", HopperSbcV2.FastClockHz * 3).Replace("\r", "");
        Assert.Contains("Stopped\n", text);
        m.Disk.Check();
    }

    /// <summary>The cycles in Benchmarks/README.md (14.7456 MHz, built on the board).</summary>
    internal static class Recorded
    {
        public const long SieveAsm = 10_658_700;
        public const long SieveC = 9_875_041;
        public const long FiboAsm = 192_541;
        public const long FiboC = 300_526;
        public const long FiboVm = 2_076_257;
        public const long FiboHvm = 2_591_883;
        public const long MandelbrotAsm = 43_248_398;
        public const long MandelbrotC = 36_187_964;
        public const long MandelbrotVm = 84_569_573;
        public const long MandelbrotHvm = 98_029_351;
        public const long SieveVm = 81_785_649;
        public const long SieveNatVm = 53_425_712;
        public const long SievePassVm = 13_844_705;
        public const long SieveHvm = 217_878_697;
        public const long CrunchAsm = 29_339_959;
        public const long CrunchC = 25_690_080;
        public const long CrunchVm = 93_849_416;
        public const long CrunchHvm = 90_226_102;
    }
}
