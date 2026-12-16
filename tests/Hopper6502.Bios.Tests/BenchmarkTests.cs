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
    private const double V2Hz = HopperSbcV2.FastClockHz;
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

    /// <summary>Hopper's VM on a card of its own, so the old VM's card (and its figures) stay as they were.</summary>
    private static BiosMachine HopperMachine()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hasm", Builds.Applet("Hopper/VM/hasm.asm").Image, true);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("hhello.hsa", Sample("Hopper/VM/Samples/Hello.hsa"), false);
        m.Disk.Write("hsieve.hsa", Sample("Hopper/VM/Samples/Sieve.hsa"), false);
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
        m.FollowChain();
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
        Report("Load /bin/cc (9.2 KB), no arguments", Measure(m, "cc"), Recorded.LoadCc);
        Report("systest FILL (save 32 x 256 bytes)", Measure(m, "systest FILL W.DAT 32"), Recorded.Save32);
        // cc on a card of its own (CcTests.Card: cc, asm, the C runtime and hello.c in /c), so the
        // others keep the card they were recorded on (ls and loads walk the whole directory)
        var c = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "hello.c")));
        Report("cc hello (cc, cc2, then asm)", MeasureChained(c, "cc hello"), Recorded.CcHello);
        var ci = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "hello.c")), null, true);
        Report("cc hello, pre-built units", MeasureChained(ci, "cc hello"), Recorded.CcHelloImages);
        Report("hello (compiled hello.c)", Measure(c, "hello"), Recorded.RunHello);
        Report("vasm vhello", Measure(m, "vasm vhello"), Recorded.Vasm);
        Report("vasm vsieve (Sieve.vma, 148 lines)", Measure(m, "vasm vsieve"), Recorded.VasmSieve);
        Report("vhello (a VM program) through vm", Measure(m, "vhello"), Recorded.Vm);
        var h = HopperMachine();
        Report("hasm hhello", Measure(h, "hasm hhello"), Recorded.Hasm);
        Report("hasm hsieve (Sieve.hsa, 109 lines)", Measure(h, "hasm hsieve"), Recorded.HasmSieve);
        Report("hvm hhello (a Hopper program)", Measure(h, "hvm hhello"), Recorded.Hvm);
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

    /// <summary>
    /// `cc NAME` for a C sample, from the Enter to the prompt after asm (cc, cc2 and asm chained),
    /// on a card as Install /bin and Install /usr leave it (the C runtime's pre-built units in
    /// /usr/lib). Applets/C/Docs/CC.md has the figures; CompileProfileTests shows where the time goes.
    /// </summary>
    [Theory]
    [InlineData("hello.c", Recorded.CcHelloCompile)]
    [InlineData("sieve.c", Recorded.CcSieve)]
    [InlineData("mandel.c", Recorded.CcMandel)]
    [InlineData("fmandel.c", Recorded.CcFmandel)]
    [InlineData("snake.c", Recorded.CcSnake)]
    public void Cc(string sample, long recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var c = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)), null, true);
        long cycles = MeasureChained(c, "cc " + name);
        Assert.Contains(name + ": ", c.Output);
        Report($"cc {name}, pre-built units", cycles, recorded);
    }

    /// <summary>Names for a folder of count entries, in no order: capitals, small letters and digits, every seventh a folder.</summary>
    internal static void Fill(CfDisk disk, string folder, int count)
    {
        disk.MakeFolder(folder);
        for (int i = 0; i < count; i++)
        {
            int k = (i * 37 + 11) % count;
            string name = (k % 3 == 0 ? "File" : "file") + k + (k % 5 == 0 ? ".txt" : ".c");
            if (i % 7 == 3) { disk.MakeFolder($"{folder}/{name}"); }
            else { disk.Write($"{folder}/{name}", new byte[k], false); }
        }
    }

    [Fact]
    public void LsColumns()
    {
        var m = new BiosMachine(boot: false);
        var ls = Builds.Applet("Commands/ls.asm");
        log.WriteLine($"ls: {ls.Image.Length} bytes");
        m.Disk.Write("bin/ls", ls.Image, true);
        Fill(m.Disk, "f20", 20);
        Fill(m.Disk, "f100", 100);
        m.Boot();
        Report("ls f20 (20 entries)", Measure(m, "ls f20"), Recorded.Ls20);
        Report("ls f100 (100 entries)", Measure(m, "ls f100"), Recorded.Ls100);
        Report("ls -l f100 (100 entries)", Measure(m, "ls -l f100"), Recorded.LsLong100);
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

    /// <summary>The v2 figures in Docs/BIOS.md (14.7456 MHz).</summary>
    internal static class Recorded
    {
        public const long Ls = 236_876;
        public const long Ls20 = 465_061;
        public const long Ls100 = 2_171_215;
        public const long LsLong100 = 3_112_795;
        public const long LoadCc = 217_587;
        public const long Save32 = 900_491;
        public const long CcHello = 3_065_899;
        public const long CcHelloImages = 3_148_249;
        public const long RunHello = 66_715;
        public const long Vasm = 310_121;
        public const long VasmSieve = 876_494;
        public const long Vm = 158_822;
        public const long Hasm = 330_509;
        public const long HasmSieve = 787_776;
        public const long Hvm = 312_763;
        public const long Math = 1_495_642;
        public const long Heap = 42_386_101;
        public const long EditOpen = 1_343_315;
        public const long EditSave = 4_331_891;
        public const long CFile = 503_675;
        public const long Hex = 25_136_670;
        public const long LoadVasm = 611_348;
        public const long AsmSieveC = 5_338_196;
        public const long AsmSnakeC = 31_462_906;
        public const long AsmFmandelC = 39_185_141;
        public const long AsmSieveCImages = 5_465_734;
        public const long AsmSnakeCImages = 24_923_856;
        public const long AsmFmandelCImages = 30_935_436;
        public const long CcHelloCompile = 100_000_000;
        public const long CcSieve = 100_000_000;
        public const long CcMandel = 100_000_000;
        public const long CcFmandel = 100_000_000;
        public const long CcSnake = 100_000_000;
    }
}
