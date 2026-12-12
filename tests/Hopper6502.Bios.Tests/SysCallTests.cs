using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>SYSTEST (Applets/SysCallTest/SysTest.asm), which calls every system call.</summary>
public class SysCallTests
{
    private readonly ITestOutputHelper log;

    public SysCallTests(ITestOutputHelper log) { this.log = log; }

    private static byte[] SysTest => Builds.Applet("SysCallTest/SysTest.asm").Image;

    private static BiosMachine WithSysTest(Action<CfDisk>? setup = null)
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

    [Fact]
    public void ArgumentsAreSplitOnSpaces()
    {
        var m = WithSysTest();
        Assert.Equal("01 [SYSTEST]0\n", Run(m, "SYSTEST"));
        Assert.Equal("04 [SYSTEST] [ARG1] [B.C] [D]0\n", Run(m, "  systest   arg1 b.c d  "));
    }

    private static readonly (int Next, int Top)[] pairs =
    {
        (0, 0), (5, 3), (-5, 3), (5, -3), (-5, -3), (int.MaxValue, 1), (int.MinValue, 1), (int.MinValue, -1),
        (int.MaxValue, int.MinValue), (int.MinValue, int.MaxValue), (123456789, 1000), (-123456789, 1000),
        (0x12345678, unchecked((int)0x9ABCDEF0)), (1, 1), (-1, -1), (100, 7), (0xFFFF, 0x10001),
        (1000000, -1000000), (0, 1), (int.MinValue + 1, -1),
    };

    private static string Hex(int v) => unchecked((uint)v).ToString("X8");

    [Fact]
    public void LongMathsMatchesCSharp()
    {
        var m = WithSysTest();
        string[] lines = Run(m, "SYSTEST MATH").Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(pairs.Length, lines.Length);
        for (int i = 0; i < pairs.Length; i++)
        {
            var (a, b) = pairs[i];
            string div, mod;
            if (b == 0) div = mod = "DZ------";
            else if (a == int.MinValue && b == -1) { div = Hex(int.MinValue); mod = Hex(0); }
            else { div = Hex(a / b); mod = Hex(a % b); }
            string flags = string.Concat(new[] { a < b, a > b, a == b, a != b, a <= b, a >= b }.Select(f => f ? '1' : '0'));
            string expected = $"{Hex(unchecked(a + b))} {Hex(unchecked(a - b))} {Hex(unchecked(a * b))} {div} {mod} {flags}";
            Assert.True(expected == lines[i], $"pair {i} ({a}, {b}): expected {expected}, got {lines[i]}");
        }
    }

    [Fact]
    public void LongPrintEdgeValues()
    {
        var m = WithSysTest();
        Assert.Equal("0 -1 2147483647 -2147483648 1000000 10 -10 9 \n", Run(m, "SYSTEST PRINT"));
    }

    [Fact]
    public void HeapIsResetWhenAProgramEnds()
    {
        var m = WithSysTest();
        Run(m, "SYSTEST HEAP", 2_000_000_000);
        Assert.Equal("MEMORY 54526 BYTES FREE\nDISK " + m.Disk.FreeBytes + " BYTES FREE\n", m.Command("MEM"));
    }

    [Fact]
    public void SecondsCountsFromReset()
    {
        var m = WithSysTest();
        m.Run(42_000_000);                                          // 3 s
        string text = Run(m, "SYSTEST TIME");
        int seconds = int.Parse(text.TrimEnd().Split(' ').Last());
        Assert.InRange(seconds, 4, 5);
    }

    [Fact]
    public void DelayAcrossTheCounterWrap()
    {
        var m = WithSysTest();
        // 200 ms before the 32-bit millisecond counter wraps
        m.Sbc.Poke(0x24, 0x38); m.Sbc.Poke(0x25, 0xFF); m.Sbc.Poke(0x26, 0xFF); m.Sbc.Poke(0x27, 0xFF);
        string text = Run(m, "SYSTEST TIME");
        Assert.Matches(@"^\[\] 100[01] \d+\n$", text);
    }

    [Fact]
    public void MillisNeverGoesBackwards()
    {
        var m = WithSysTest();
        m.Sbc.Poke(0x24, 0x00); m.Sbc.Poke(0x25, 0xFF); m.Sbc.Poke(0x26, 0xFF); m.Sbc.Poke(0x27, 0x00);
        Assert.Equal("M OK\n", Run(m, "SYSTEST MONO", 2_000_000_000));
    }

    [Fact]
    public void GpioPinsAndRangeChecks()
    {
        var m = WithSysTest();
        Assert.Equal("G OK\n", Run(m, "SYSTEST GPIO"));
        Assert.Equal(0x01, m.Sbc.Via.A.Pins & 0x03);                // pin 0 high, pin 1 low
    }

    [Fact]
    public void WaitForCharReturnsCtrlCOnceForABreak()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("SYSTEST KEYS\r");
        m.WaitFor("\n");
        m.Run(7_000_000);                                           // the program is loaded and waiting
        m.Type("a\x03" + "b");
        m.Run(3_500_000);
        m.Sbc.PressNmi();
        m.Run(3_500_000);
        m.Type("Q");
        Assert.Equal("61 03 62 03 51 \n> ", m.WaitFor("> "));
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
        var m = WithSysTest();
        Assert.Matches(pattern, Run(m, line, 4_000_000_000));
        m.Disk.Check();
    }

    [Fact]
    public void GpioLeavesTheRomSwitchAlone()
    {
        var m = WithSysTest();
        Run(m, "SYSTEST GPIO");
        Assert.False(m.Sbc.RomEnabled);
        Assert.Equal(0x80, m.Sbc.Via.B.Direction & 0x80);          // PB7 still an output
        Assert.Contains("BYTES FREE", Run(m, "DIR"));
    }

    [Fact]
    public void CFileCalls()
    {
        var m = WithSysTest();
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
        var m = WithSysTest();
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
        var m = WithSysTest(d => d.Write("DATA.BIN", data, false));
        int sum = data.Sum(b => b) & 0xFFFF;
        Assert.Equal($"{data.Length:X8} {data.Length:X4} {sum:X4} L OK\n", Run(m, "SYSTEST LOAD DATA.BIN"));
        byte[] sys = SysTest;
        Assert.Equal($"{sys.Length:X8} {sys.Length:X4} {sys.Sum(b => b) & 0xFFFF:X4} L OK\n", Run(m, "SYSTEST LOAD SYSTEST.COM"));
    }

    [Fact]
    public void DelayOfOneSecondTakesFourteenMillionCycles()
    {
        var m = WithSysTest();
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
        var m = WithSysTest();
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
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "SYSTEST ERASE", 4_000_000_000));
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }
}
