using System.Text;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Emulated CPU cycles for real work on the v2 board at 14 MHz, from the command's Enter to the
/// next prompt, wait states included. The numbers are exact and repeatable; they are printed, and
/// Docs/BIOS.md records them. Each test fails if the work gets more than 10% slower than the
/// recorded figure.
/// </summary>
public class BenchmarkTests
{
    private const double V2Hz = 14_000_000;
    private readonly ITestOutputHelper log;

    public BenchmarkTests(ITestOutputHelper log) { this.log = log; }

    private static byte[] Sample(string relative) => File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", relative)));

    private static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("bin/vasm", Builds.Applet("VM/vasm.asm").Image, true);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
        m.Disk.Write("bin/ls", Builds.Applet("Commands/ls.asm").Image, true);
        m.Disk.Write("hello.c", Sample("C/Samples/hello.c"), false);
        m.Disk.Write("vhello.vma", Sample("VM/Samples/Hello.vma"), false);
        m.Disk.Write("vsieve.vma", Sample("VM/Samples/Sieve.vma"), false);
        m.Disk.Write("text.txt", Encoding.ASCII.GetBytes(string.Concat(Enumerable.Range(0, 200).Select(i => $"line {i}\n"))), false);
        m.Boot();
        return m;
    }

    private static long Measure(BoardConsole m, string line)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("$ ", 20_000_000_000);
        return m.LastMatchCycle - start;
    }

    /// <summary>As Measure, to the prompt after the line the command chained to (cc chains to asm).</summary>
    private static long MeasureChained(BoardConsole m, string line)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("$ ", 20_000_000_000);
        m.WaitFor("$ ", 20_000_000_000);
        return m.LastMatchCycle - start;
    }

    private void Report(string what, long cycles, long recorded)
    {
        double ms = cycles / V2Hz * 1000;
        log.WriteLine($"{what,-36} {cycles,13:N0} cycles {ms,9:F1} ms");
        Assert.True(cycles <= recorded * 11 / 10, $"{what}: {cycles} cycles, recorded {recorded}");
    }

    [Fact]
    public void Benchmarks()
    {
        var m = Machine();
        Report("ls -l /bin (6 files)", Measure(m, "ls -l /bin"), Recorded.Ls);
        Report("Load /bin/cc (24.2 KB), no arguments", Measure(m, "cc"), Recorded.LoadCc);
        Report("systest FILL (save 32 x 256 bytes)", Measure(m, "systest FILL W.DAT 32"), Recorded.Save32);
        // cc on a card of its own (CcTests.Card: cc, asm, the C runtime and hello.c in /c), so the
        // others keep the card they were recorded on (ls and loads walk the whole directory)
        var c = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "hello.c")));
        Report("cc hello (compile hello.c, then asm)", MeasureChained(c, "cc hello"), Recorded.CcHello);
        var ci = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "hello.c")), null, true);
        Report("cc hello, pre-built units", MeasureChained(ci, "cc hello"), Recorded.CcHelloImages);
        Report("hello (compiled hello.c)", Measure(c, "hello"), Recorded.RunHello);
        Report("vasm vhello", Measure(m, "vasm vhello"), Recorded.Vasm);
        Report("vasm vsieve (Sieve.vma, 172 lines)", Measure(m, "vasm vsieve"), Recorded.VasmSieve);
        Report("vhello (a VM program) through vm", Measure(m, "vhello"), Recorded.Vm);
        Report("SYSTEST MATH (Long maths)", Measure(m, "systest MATH"), Recorded.Math);
        Report("SYSTEST HEAP (heap stress)", Measure(m, "systest HEAP"), Recorded.Heap);
        Report("systest CFILE (fputc, fwrite, fgetc, fread)", Measure(m, "systest CFILE"), Recorded.CFile);

        m.Mark();
        m.Type("edit text.txt\r");
        m.WaitFor("\n");
        long start = m.LastMatchCycle;
        m.WaitFor("line 20", 2_000_000_000);
        long open = m.LastMatchCycle - start;
        m.Run(3_500_000);
        m.Type("\x0B" + "D");
        start = m.Cycles;
        m.WaitFor("$ ", 2_000_000_000);
        Report("edit: open text.txt (1.6 KB)", open, Recorded.EditOpen);
        Report("edit: ^K D (save and exit)", m.LastMatchCycle - start, Recorded.EditSave);
        m.Disk.Check();
    }

    /// <summary>
    /// asm (Applets/Asm) on the .asm cc writes for a C sample: cc compiles it (and chains to asm)
    /// on a card of its own (CcTests.Card, with or without the units' pre-built images), then
    /// "asm NAME.asm" alone is timed. Docs/Asm.md and Docs/AsmUnits.md have the figures.
    /// </summary>
    [Theory]
    [InlineData("sieve.c", false, Recorded.AsmSieveC)]
    [InlineData("sieve.c", true, Recorded.AsmSieveCImages)]
    [InlineData("snake.c", false, Recorded.AsmSnakeC)]
    [InlineData("snake.c", true, Recorded.AsmSnakeCImages)]
    [InlineData("fmandel.c", false, Recorded.AsmFmandelC)]
    [InlineData("fmandel.c", true, Recorded.AsmFmandelCImages)]
    public void Asm(string sample, bool images, long recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var c = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)), null, images);
        Assert.Contains(name + ": ", CcTests.Compile(c, name));
        int size = c.Disk.Read("c/" + name + ".asm").Length;
        Report($"asm {name}.asm ({size / 1024.0:F1} KB){(images ? ", pre-built units" : "")}", Measure(c, "asm " + name + ".asm"), recorded);
    }

    [Fact]
    public void HexUpload()
    {
        var m = new BiosMachine();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        m.Mark();
        m.Type("hex systest\r");
        m.WaitFor("send hex:\n");
        long start = m.LastMatchCycle;
        m.Type(hex);
        m.WaitFor("$ ", 2_000_000_000);
        long cycles = m.LastMatchCycle - start;
        long line = hex.Length * m.Sbc.Uart.CyclesPerCharacter;
        log.WriteLine($"hex upload of SYSTEST ({hex.Length} characters): the characters alone take {line:N0} cycles at 115200 baud");
        Report("hex systest", cycles, Recorded.Hex);
    }

    [Fact]
    public void FileLoadOfVasmIntoTheHeap()
    {
        // the shell loads programs with FileLoad; SYSTEST LOAD does the same into the heap
        var m = Machine();
        long load = Measure(m, "systest LOAD /bin/vasm");
        log.WriteLine($"systest LOAD /bin/vasm (start SYSTEST, FileSize, a refused and a full FileLoad, sum): {load:N0} cycles, {load / V2Hz * 1000:F1} ms");
        Assert.True(load <= Recorded.LoadVasm * 11 / 10, $"{load} cycles, recorded {Recorded.LoadVasm}");
    }

    /// <summary>The v2 figures in Docs/BIOS.md (14 MHz).</summary>
    internal static class Recorded
    {
        public const long Ls = 209_784;
        public const long LoadCc = 498_598;
        public const long Save32 = 900_914;
        public const long CcHello = 2_833_313;
        public const long CcHelloImages = 3_035_075;
        public const long RunHello = 54_409;
        public const long Vasm = 320_615;
        public const long VasmSieve = 1_019_933;
        public const long Vm = 155_937;
        public const long Math = 1_427_237;
        public const long Heap = 42_352_862;
        public const long EditOpen = 1_301_215;
        public const long EditSave = 3_910_051;
        public const long CFile = 501_872;
        public const long Hex = 19_310_527;
        public const long LoadVasm = 619_703;
        public const long AsmSieveC = 5_219_497;
        public const long AsmSnakeC = 26_673_587;
        public const long AsmFmandelC = 25_308_901;
        public const long AsmSieveCImages = 5_194_897;
        public const long AsmSnakeCImages = 21_866_044;
        public const long AsmFmandelCImages = 18_241_531;
    }
}
