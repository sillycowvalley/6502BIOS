using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Emulated CPU cycles for real work, from the command's Enter to the next prompt.
/// The numbers are exact and repeatable; they are printed, and Docs/BIOS.md records them.
/// Each test also fails if the work gets more than 10% slower than the recorded figure.
/// </summary>
public class BenchmarkTests
{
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

    // cycles from the end of typing the line (Enter) to the next prompt
    private long Measure(BiosMachine m, string line)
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
        log.WriteLine($"{what,-36} {cycles,13:N0} cycles  {cycles / 8000.0,9:F1} ms at 8 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"{what}: {cycles} cycles, recorded {recorded}");
    }

    [Fact]
    public void Benchmarks()
    {
        var m = Machine();
        Report("DIR (9 files)", Measure(m, "DIR"), Recorded.Dir);
        Report("Load CC.COM (24.9 KB), no arguments", Measure(m, "CC"), Recorded.LoadCc);
        Report("SYSTEST FILL (save 32 sectors)", Measure(m, "SYSTEST FILL W.DAT 32"), Recorded.Save32);
        Report("CC HELLO (compile hello.c)", Measure(m, "CC HELLO"), Recorded.CcHello);
        Report("HELLO (compiled hello.c)", Measure(m, "HELLO"), Recorded.RunHello);
        Report("VASM HELLO", Measure(m, "VASM HELLO"), Recorded.Vasm);
        Report("HELLO.BIN through VM.COM", Measure(m, "HELLO.BIN"), Recorded.Vm);
        Report("SYSTEST MATH (Long maths)", Measure(m, "SYSTEST MATH"), Recorded.Math);
        Report("SYSTEST HEAP (heap stress)", Measure(m, "SYSTEST HEAP"), Recorded.Heap);

        // EDIT: open a 1.6 KB file, then ^K D saves it and exits
        m.Mark();
        m.Type("EDIT TEXT.TXT\r");
        m.WaitFor("\n");
        long start = m.LastMatchCycle;
        m.WaitFor("line 20", 2_000_000_000);
        long open = m.LastMatchCycle - start;
        m.Run(2_000_000);
        m.Type("\x0B" + "D");
        start = m.Cycles;
        m.WaitFor("> ", 2_000_000_000);
        Report("EDIT: open TEXT.TXT (1.6 KB)", open, Recorded.EditOpen);
        Report("EDIT: ^K D (save and exit)", m.LastMatchCycle - start, Recorded.EditSave);
    }

    [Fact]
    public void HexUpload()
    {
        var m = new BiosMachine();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        m.Mark();
        m.Type("HEX SYSTEST\r");
        m.WaitFor("HEX SYSTEST\n");
        long start = m.LastMatchCycle;
        m.Type(hex);
        m.WaitFor("> ", 2_000_000_000);
        long cycles = m.LastMatchCycle - start;
        long line = (long)hex.Length * m.Sbc.Acia.CyclesPerByte;
        log.WriteLine($"HEX upload of SYSTEST ({hex.Length} characters): {cycles:N0} cycles; the characters alone take {line:N0} at 57600 baud");
        Report("HEX SYSTEST", cycles, Recorded.Hex);
    }

    /// <summary>The figures in Docs/BIOS.md.</summary>
    private static class Recorded
    {
        public const long Dir = 345_417;
        public const long LoadCc = 7_814_206;
        public const long Save32 = 7_794_409;
        public const long CcHello = 9_135_339;
        public const long RunHello = 296_972;
        public const long Vasm = 3_483_477;
        public const long Vm = 1_622_467;
        public const long Math = 1_831_544;
        public const long Heap = 98_056_453;
        public const long EditOpen = 6_731_561;
        public const long EditSave = 2_898_161;
        public const long Hex = 17_968_928;
    }
}
