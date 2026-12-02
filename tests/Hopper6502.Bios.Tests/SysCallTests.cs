using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>Runs tests/TestData/Applets/SysCallTest/SysTest.asm, which calls every system call.</summary>
public class SysCallTests
{
    private readonly ITestOutputHelper log;

    public SysCallTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine WithSysTest()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("Applets/SysCallTest/SysTest.asm").Image, true);
        m.Boot();
        return m;
    }

    private string Run(BiosMachine m, string line, long maxCycles = 400_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine(text);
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
    public void HeapEdgeCasesAndStress()
    {
        var m = WithSysTest();
        string text = Run(m, "SYSTEST HEAP", 2_000_000_000);
        Assert.Matches(@"^H \d+ \d+ OK\n$", text);
    }

    [Fact]
    public void HeapIsResetWhenAProgramEnds()
    {
        var m = WithSysTest();
        Run(m, "SYSTEST HEAP", 2_000_000_000);
        Assert.Equal("MEMORY 54526 BYTES FREE\nEEPROM " + m.Disk.FreeBytes + " BYTES FREE\n", m.Command("MEM"));
    }

    [Fact]
    public void DelayOfOneSecondTakesEightMillionCycles()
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
        Assert.InRange(cycles, 7_992_000, 8_016_000);              // 1000 ms +1/-1 ms at 8 MHz
        Assert.Matches(@"^\[\] 100[01] \d+\n$", text);
    }

    [Fact]
    public void SecondsCountsFromReset()
    {
        var m = WithSysTest();
        m.Run(24_000_000);                                          // 3 s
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
    public void CFileCalls()
    {
        var m = WithSysTest();
        Assert.Equal("C OK\n", Run(m, "SYSTEST CFILE", 2_000_000_000));
        var files = m.Disk.Files();
        var text = files.Single(f => f.Name == "TEST.TXT");
        Assert.Equal(1026, text.Length);
        Assert.False(text.Executable);
        Assert.True(files.Single(f => f.Name == "CPROG.COM").Executable);
        byte[] data = m.Disk.Read("TEST.TXT");
        Assert.Equal("ABCDEFGHIJKLMNOPQRSTUVWXYZ", Encoding.ASCII.GetString(data, 0, 26));
        for (int i = 0; i < 1000; i++) Assert.Equal((byte)(i % 250), data[26 + i]);
        m.Disk.Check();
    }

    [Fact]
    public void StreamCallsZeroByteFileAnd32KLimit()
    {
        var m = WithSysTest();
        Assert.Equal("F OK\n", Run(m, "SYSTEST STREAM", 4_000_000_000));
        var files = m.Disk.Files();
        Assert.DoesNotContain(files, f => f.Name == "EMPTY.DAT");     // saved, loaded, then deleted
        Assert.Equal(32767, files.Single(f => f.Name == "BIG.DAT").Length);
        m.Disk.Check();
        int sysTest = (Builds.Applet("Applets/SysCallTest/SysTest.asm").Size + 255) / 256;
        Assert.Equal(64768 - (sysTest + 128) * 256, m.Disk.FreeBytes);
    }

    [Fact]
    public void BreakFromCtrlC()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("SYSTEST BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Type("\x03");
        Assert.Equal("!0\n> ", m.WaitFor("> "));
    }

    [Fact]
    public void BreakFromNmi()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("SYSTEST BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Sbc.PressNmi();
        Assert.Equal("!0\n> ", m.WaitFor("> "));
    }

    [Fact]
    public void WaitForCharReturnsCtrlCOnceForABreak()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("SYSTEST KEYS\r");
        m.WaitFor("\n");
        m.Run(4_000_000);                                           // the program is loaded and waiting
        m.Type("a\x03" + "b");
        m.Run(2_000_000);
        m.Sbc.PressNmi();
        m.Run(2_000_000);
        m.Type("Q");
        Assert.Equal("61 03 62 03 51 \n> ", m.WaitFor("> "));
    }

    [Fact]
    public void InvalidCallIds()
    {
        var m = WithSysTest();
        Assert.Equal("I OK\n", Run(m, "SYSTEST INVALID"));
    }

    [Fact]
    public void FileFormatCall()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "SYSTEST ERASE"));
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }

    [Fact]
    public void EveryCallPreservesY()
    {
        var m = WithSysTest();
        string text = Run(m, "SYSTEST REGS", 1_000_000_000);
        Assert.EndsWith("R OK\n", text);
    }
}
