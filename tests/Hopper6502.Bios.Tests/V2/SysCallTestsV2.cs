using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>
/// SYSTEST (Applets/SysCallTest/SysTest.asm) on the v2 board. Where the output is exact, it must be
/// the same as on the v1 board (whose results the v1 tests check against .NET).
/// </summary>
public class SysCallTestsV2
{
    private readonly ITestOutputHelper log;

    public SysCallTestsV2(ITestOutputHelper log) { this.log = log; }

    private static byte[] SysTest => Builds.Applet("SysCallTest/SysTest.asm").Image;

    private static BiosMachineV2 V2(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("SYSTEST.COM", SysTest, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private static BiosMachine V1(Action<BiosDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("SYSTEST.COM", SysTest, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line, long maxCycles = 2_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"> {line}\n{(text.Length > 400 ? text[..400] + "..." : text)}");
        return text;
    }

    [Theory]
    [InlineData("SYSTEST")]
    [InlineData("  systest   arg1 b.c d  ")]
    [InlineData("SYSTEST MATH")]
    [InlineData("SYSTEST PRINT")]
    public void OutputIsTheSameAsOnV1(string line)
    {
        Assert.Equal(Run(V1(), line), Run(V2(), line));
    }

    [Fact]
    public void FloatsAreTheSameAsOnV1()
    {
        var data = new List<byte>();
        foreach (var (a, b) in FloatTests.Cases())
        {
            data.AddRange(BitConverter.GetBytes(a));
            data.AddRange(BitConverter.GetBytes(b));
        }
        byte[] floats = data.ToArray();
        string v1 = Run(V1(d => d.Write("FLOATS.DAT", floats, false)), "SYSTEST FLOAT", 4_000_000_000);
        string v2 = Run(V2(d => d.Write("FLOATS.DAT", floats, false)), "SYSTEST FLOAT", 4_000_000_000);
        Assert.Equal(FloatTests.Cases().Count, v2.Split('\n', StringSplitOptions.RemoveEmptyEntries).Length);
        Assert.Equal(v1, v2);
    }

    [Theory]
    [InlineData("SYSTEST HEAP", "^H \\d+ \\d+ OK\\n$")]
    [InlineData("SYSTEST MONO", "^M OK\\n$")]
    [InlineData("SYSTEST GPIO", "^G OK\\n$")]
    [InlineData("SYSTEST INVALID", "^I OK\\n$")]
    [InlineData("SYSTEST REGS", "R OK\\n$")]
    [InlineData("SYSTEST CFILE", "^C OK\\n$")]
    [InlineData("SYSTEST STREAM", "^F OK\\n$")]
    public void ChecksPass(string line, string pattern)
    {
        var m = V2();
        Assert.Matches(pattern, Run(m, line, 4_000_000_000));
        m.Disk.Check();
    }

    [Fact]
    public void GpioLeavesTheRomSwitchAndCardDetectAlone()
    {
        var m = V2();
        Run(m, "SYSTEST GPIO");
        Assert.False(m.Sbc.RomEnabled);
        Assert.Equal(0x80, m.Sbc.Via.B.Direction & 0xC0);          // PB7 output, PB6 input
        Assert.Contains("BYTES FREE", Run(m, "DIR"));
    }

    [Fact]
    public void CFileWritesTheSameFilesAsOnV1()
    {
        var m = V2();
        Assert.Equal("C OK\n", Run(m, "SYSTEST CFILE"));
        var files = m.Disk.Files();
        Assert.Equal(1026, files.Single(f => f.Name == "TEST.TXT").Length);
        Assert.True(files.Single(f => f.Name == "CPROG.COM").Executable);
        byte[] data = m.Disk.Read("TEST.TXT");
        Assert.Equal("ABCDEFGHIJKLMNOPQRSTUVWXYZ", Encoding.ASCII.GetString(data, 0, 26));
        for (int i = 0; i < 1000; i++) Assert.Equal((byte)(i % 250), data[26 + i]);
    }

    [Fact]
    public void StreamCallsZeroByteFileAndFilesPast32K()
    {
        var m = V2();
        Assert.Equal("F OK\n", Run(m, "SYSTEST STREAM", 4_000_000_000));
        var files = m.Disk.Files();
        Assert.DoesNotContain(files, f => f.Name == "EMPTY.DAT");
        Assert.Equal(40000, files.Single(f => f.Name == "BIG.DAT").Length);
        m.Disk.Check();
    }

    [Fact]
    public void FileLoadAndFileSize()
    {
        byte[] data = Enumerable.Range(0, 40_000).Select(i => (byte)(i * 7 + (i >> 8))).ToArray();
        var m = V2(d => d.Write("DATA.BIN", data, false));
        int sum = data.Sum(b => b) & 0xFFFF;
        Assert.Equal($"{data.Length:X8} {data.Length:X4} {sum:X4} L OK\n", Run(m, "SYSTEST LOAD DATA.BIN"));
        byte[] sys = SysTest;
        Assert.Equal($"{sys.Length:X8} {sys.Length:X4} {sys.Sum(b => b) & 0xFFFF:X4} L OK\n", Run(m, "SYSTEST LOAD SYSTEST.COM"));
    }

    [Fact]
    public void FileLoadAndFileSizeAreInvalidOnV1()
    {
        var m = V1();
        Assert.StartsWith(" BAD 6E", Run(m, "SYSTEST LOAD SYSTEST.COM"));
    }

    [Fact]
    public void DelayOfOneSecondTakesFourteenMillionCycles()
    {
        var m = V2();
        long start = 0, end = 0;
        m.Sbc.Transmitted += b =>
        {
            if (b == '[') start = m.Cycles;
            if (b == ']') end = m.Cycles;
        };
        string text = Run(m, "SYSTEST TIME");
        long cycles = end - start;
        log.WriteLine($"Delay(1000) took {cycles} cycles");
        Assert.InRange(cycles, 13_986_000, 14_028_000);            // 1000 ms +1/-1 ms at 14 MHz
        Assert.Matches(@"^\[\] 100[01] \d+\n$", text);
    }

    [Fact]
    public void BreakFromCtrlCAndNmi()
    {
        var m = V2();
        m.Mark();
        m.Type("SYSTEST BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Type("\x03");
        Assert.Equal("!0\n> ", m.WaitFor("> "));
        m.Mark();
        m.Type("SYSTEST BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Sbc.PressNmi();
        Assert.Equal("!0\n> ", m.WaitFor("> "));
    }

    [Fact]
    public void FileFormatCall()
    {
        var m = V2();
        Assert.Equal("1\n", Run(m, "SYSTEST ERASE", 4_000_000_000));
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }
}
