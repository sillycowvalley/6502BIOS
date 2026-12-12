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
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Disk.Write("CC.COM", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("VASM.COM", Builds.Applet("VM/vasm.asm").Image, true);
        m.Disk.Write("VM.COM", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("EDIT.COM", Builds.Applet("Editor/edit.asm").Image, true);
        m.Disk.Write("HELLO.C", Sample("C/Samples/hello.c"), false);
        m.Disk.Write("HELLO.VMA", Sample("VM/Samples/Hello.vma"), false);
        m.Disk.Write("TEXT.TXT", Encoding.ASCII.GetBytes(string.Concat(Enumerable.Range(0, 200).Select(i => $"line {i}\n"))), false);
        m.Boot();
        return m;
    }

    private static long Measure(BoardConsole m, string line)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("> ", 20_000_000_000);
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
        Report("DIR (9 files)", Measure(m, "DIR"), Recorded.Dir);
        Report("Load CC.COM (24.9 KB), no arguments", Measure(m, "CC"), Recorded.LoadCc);
        Report("SYSTEST FILL (save 32 x 256 bytes)", Measure(m, "SYSTEST FILL W.DAT 32"), Recorded.Save32);
        Report("CC HELLO (compile hello.c)", Measure(m, "CC HELLO"), Recorded.CcHello);
        Report("HELLO (compiled hello.c)", Measure(m, "HELLO"), Recorded.RunHello);
        Report("VASM HELLO", Measure(m, "VASM HELLO"), Recorded.Vasm);
        Report("HELLO.BIN through VM.COM", Measure(m, "HELLO.BIN"), Recorded.Vm);
        Report("SYSTEST MATH (Long maths)", Measure(m, "SYSTEST MATH"), Recorded.Math);
        Report("SYSTEST HEAP (heap stress)", Measure(m, "SYSTEST HEAP"), Recorded.Heap);

        m.Mark();
        m.Type("EDIT TEXT.TXT\r");
        m.WaitFor("\n");
        long start = m.LastMatchCycle;
        m.WaitFor("line 20", 2_000_000_000);
        long open = m.LastMatchCycle - start;
        m.Run(3_500_000);
        m.Type("\x0B" + "D");
        start = m.Cycles;
        m.WaitFor("> ", 2_000_000_000);
        Report("EDIT: open TEXT.TXT (1.6 KB)", open, Recorded.EditOpen);
        Report("EDIT: ^K D (save and exit)", m.LastMatchCycle - start, Recorded.EditSave);
        m.Disk.Check();
    }

    [Fact]
    public void HexUpload()
    {
        var m = new BiosMachine();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        m.Mark();
        m.Type("HEX SYSTEST\r");
        m.WaitFor("SEND HEX:\n");
        long start = m.LastMatchCycle;
        m.Type(hex);
        m.WaitFor("> ", 2_000_000_000);
        long cycles = m.LastMatchCycle - start;
        long line = hex.Length * m.Sbc.Uart.CyclesPerCharacter;
        log.WriteLine($"HEX upload of SYSTEST ({hex.Length} characters): the characters alone take {line:N0} cycles at 115200 baud");
        Report("HEX SYSTEST", cycles, Recorded.Hex);
    }

    [Fact]
    public void FileLoadOfVasmIntoTheHeap()
    {
        // the shell loads programs with FileLoad; SYSTEST LOAD does the same into the heap
        var m = Machine();
        long load = Measure(m, "SYSTEST LOAD VASM.COM");
        log.WriteLine($"SYSTEST LOAD VASM.COM (start SYSTEST, FileSize, a refused and a full FileLoad, sum): {load:N0} cycles, {load / V2Hz * 1000:F1} ms");
        Assert.True(load <= Recorded.LoadVasm * 11 / 10, $"{load} cycles, recorded {Recorded.LoadVasm}");
    }

    /// <summary>The v2 figures in Docs/BIOS.md (14 MHz).</summary>
    internal static class Recorded
    {
        public const long Dir = 457_498;
        public const long LoadCc = 580_854;
        public const long Save32 = 1_754_225;
        public const long CcHello = 1_313_006;
        public const long RunHello = 46_819;
        public const long Vasm = 1_031_504;
        public const long Vm = 185_005;
        public const long Math = 1_414_561;
        public const long Heap = 94_798_802;
        public const long EditOpen = 9_202_284;
        public const long EditSave = 5_199_864;
        public const long Hex = 15_998_540;
        public const long LoadVasm = 827_748;
    }
}
