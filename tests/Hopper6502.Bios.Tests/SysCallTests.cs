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
        m.Disk.Write("systest", SysTest, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line, long maxCycles = 2_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"$ {line}\n{(text.Length > 400 ? text[..400] + "..." : text)}");
        return text;
    }

    [Fact]
    public void ArgumentsAreSplitOnSpaces()
    {
        var m = WithSysTest();
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));
        Assert.Equal("04 [systest] [arg1] [b.c] [d]0\n", Run(m, "  systest   arg1 b.c d  "));
    }

    private static readonly (int Next, int Top)[] pairs =
    {
        (0, 0), (5, 3), (-5, 3), (5, -3), (-5, -3), (int.MaxValue, 1), (int.MinValue, 1), (int.MinValue, -1),
        (int.MaxValue, int.MinValue), (int.MinValue, int.MaxValue), (123456789, 1000), (-123456789, 1000),
        (0x12345678, unchecked((int)0x9ABCDEF0)), (1, 1), (-1, -1), (100, 7), (0xFFFF, 0x10001),
        (1000000, -1000000), (0, 1), (int.MinValue + 1, -1),
    };

    private static string Hex(int v) => unchecked((uint)v).ToString("X8");

    // the line MATH and NUMBERS print for a pair
    private static string Expected(int a, int b)
    {
        string div, mod;
        if (b == 0) div = mod = "DZ------";
        else if (a == int.MinValue && b == -1) { div = Hex(int.MinValue); mod = Hex(0); }
        else { div = Hex(a / b); mod = Hex(a % b); }
        string flags = string.Concat(new[] { a < b, a > b, a == b, a != b, a <= b, a >= b }.Select(f => f ? '1' : '0'));
        return $"{Hex(unchecked(a + b))} {Hex(unchecked(a - b))} {Hex(unchecked(a * b))} {div} {mod} {flags}";
    }

    [Fact]
    public void LongMathsMatchesCSharp()
    {
        var m = WithSysTest();
        string[] lines = Run(m, "systest MATH").Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(pairs.Length, lines.Length);
        for (int i = 0; i < pairs.Length; i++)
        {
            var (a, b) = pairs[i];
            string expected = Expected(a, b);
            Assert.True(expected == lines[i], $"pair {i} ({a}, {b}): expected {expected}, got {lines[i]}");
        }
    }

    /// <summary>
    /// Applets/System/Long.asm against C# over random pairs of every size (each of Long's paths:
    /// 8 x 16 and 16 x 16 multiplies, a byte divisor, wide divisors and dividends, signs).
    /// </summary>
    [Fact]
    public void LongMathsMatchesCSharpForRandomPairs()
    {
        var random = new Random(65021);
        int Value()
        {
            int bits = random.Next(0, 33);                          // 0..32 significant bits
            long v = bits == 0 ? 0 : random.NextInt64(1L << (bits - 1), 1L << bits);
            if (random.Next(3) == 0) v = -v;
            return unchecked((int)v);
        }
        var cases = new List<(int A, int B)>();
        for (int i = 0; i < 400; i++) cases.Add((Value(), Value()));
        foreach (int a in new[] { 0, 1, -1, 255, 256, -256, 65535, 65536, -65536, 0x1000000, int.MaxValue, int.MinValue })
            foreach (int b in new[] { 1, -1, 10, 255, 256, 1000, 65535, 65536, 0x1000000, -0x1000000, int.MaxValue, int.MinValue })
                cases.Add((a, b));
        var data = new List<byte>();
        foreach (var (a, b) in cases) { data.AddRange(BitConverter.GetBytes(a)); data.AddRange(BitConverter.GetBytes(b)); }
        var m = WithSysTest(disk => disk.Write("LONGS.DAT", data.ToArray(), false));
        string[] lines = m.Command("systest NUMBERS", 4_000_000_000).Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(cases.Count, lines.Length);
        for (int i = 0; i < cases.Count; i++)
        {
            var (a, b) = cases[i];
            string expected = Expected(a, b);
            Assert.True(expected == lines[i], $"pair {i} ({a}, {b}): expected {expected}, got {lines[i]}");
        }
    }

    [Fact]
    public void LongPrintEdgeValues()
    {
        var m = WithSysTest();
        Assert.Equal("0 -1 2147483647 -2147483648 1000000 10 -10 9 \n", Run(m, "systest PRINT"));
    }

    [Fact]
    public void HeapIsResetWhenAProgramEnds()
    {
        var m = WithSysTest();
        Run(m, "systest HEAP", 2_000_000_000);
        Assert.Equal("memory 54526 bytes free\ndisk " + m.Disk.FreeBytes + " bytes free\n", m.Command("mem"));
    }

    [Fact]
    public void SecondsCountsFromReset()
    {
        var m = WithSysTest();
        m.Run(HopperSbcV2.FastClockHz * 3);                         // 3 s
        string text = Run(m, "systest TIME");
        int seconds = int.Parse(text.TrimEnd().Split(' ').Last());
        Assert.InRange(seconds, 4, 5);
    }

    [Fact]
    public void DelayAcrossTheCounterWrap()
    {
        var m = WithSysTest();
        // 200 ms before the 32-bit millisecond counter wraps
        m.Sbc.Poke(0x24, 0x38); m.Sbc.Poke(0x25, 0xFF); m.Sbc.Poke(0x26, 0xFF); m.Sbc.Poke(0x27, 0xFF);
        string text = Run(m, "systest TIME");
        Assert.Matches(@"^\[\] 100[01] \d+\n$", text);
    }

    [Fact]
    public void MillisNeverGoesBackwards()
    {
        var m = WithSysTest();
        m.Sbc.Poke(0x24, 0x00); m.Sbc.Poke(0x25, 0xFF); m.Sbc.Poke(0x26, 0xFF); m.Sbc.Poke(0x27, 0x00);
        Assert.Equal("M OK\n", Run(m, "systest MONO", 2_000_000_000));
    }

    [Fact]
    public void GpioPinsAndRangeChecks()
    {
        var m = WithSysTest();
        Assert.Equal("G OK\n", Run(m, "systest GPIO"));
        Assert.Equal(0x01, m.Sbc.Via.A.Pins & 0x03);                // pin 0 high, pin 1 low
    }

    [Fact]
    public void WaitForCharReturnsCtrlCOnceForABreak()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("systest KEYS\r");
        m.WaitFor("\n");
        m.Run(7_000_000);                                           // the program is loaded and waiting
        m.Type("a\x03" + "b");
        m.Run(3_500_000);
        m.Sbc.PressNmi();
        m.Run(3_500_000);
        m.Type("Q");
        Assert.Equal("61 03 62 03 51 \n/ $ ", m.WaitFor("$ "));
    }

    [Theory]
    [InlineData("systest HEAP", "^H \\d+ \\d+ OK\\n$")]
    [InlineData("systest MONO", "^M OK\\n$")]
    [InlineData("systest GPIO", "^G OK\\n$")]
    [InlineData("systest INVALID", "^I OK\\n$")]
    [InlineData("systest UNUSED", "^U OK\\n$")]
    [InlineData("systest REGS", "R OK\\n$")]
    [InlineData("systest CFILE", "^C OK\\n$")]
    [InlineData("systest STREAM", "^F OK\\n$")]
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
        Run(m, "systest GPIO");
        Assert.False(m.Sbc.RomEnabled);
        Assert.Equal(0x80, m.Sbc.Via.B.Direction & 0x80);          // PB7 still an output
        Assert.Contains("bytes free", Run(m, "mem"));               // the card still answers
    }

    [Fact]
    public void CFileCalls()
    {
        var m = WithSysTest();
        Assert.Equal("C OK\n", Run(m, "systest CFILE"));
        var files = m.Disk.Files();
        Assert.Equal(1026, files.Single(f => f.Name == "test.txt").Length);
        Assert.True(files.Single(f => f.Name == "cprog").Executable);
        byte[] data = m.Disk.Read("test.txt");
        Assert.Equal("ABCDEFGHIJKLMNOPQRSTUVWXYZ", Encoding.ASCII.GetString(data, 0, 26));
        for (int i = 0; i < 1000; i++) Assert.Equal((byte)(i % 250), data[26 + i]);
    }

    [Fact]
    public void StreamCallsZeroByteFileAndFilesPast32K()
    {
        var m = WithSysTest();
        Assert.Equal("F OK\n", Run(m, "systest STREAM", 4_000_000_000));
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
        Assert.Equal($"{data.Length:X8} {data.Length:X4} {sum:X4} L OK\n", Run(m, "systest LOAD DATA.BIN"));
        byte[] sys = SysTest;
        Assert.Equal($"{sys.Length:X8} {sys.Length:X4} {sys.Sum(b => b) & 0xFFFF:X4} L OK\n", Run(m, "systest LOAD systest"));
    }

    /// <summary>FileReadAt: bytes from the middle of a file, across a half and a sector, clamped at the end, none
    /// past it, and FileNotFound for a missing file.</summary>
    [Fact]
    public void FileReadAtReadsFromTheMiddleOfAFile()
    {
        byte[] data = Enumerable.Range(0, 40_000).Select(i => (byte)(i * 7 + (i >> 8))).ToArray();
        var m = WithSysTest(d => d.Write("DATA.BIN", data, false));
        var expected = new System.Text.StringBuilder();
        foreach (var (offset, most) in new[] { (0, 10), (500, 30), (255, 2), (1024, 600), (12345, 0), (39990, 100), (40000, 5), (50000, 5), (65536, 5) })
        {
            int count = Math.Max(0, Math.Min(most, data.Length - offset));
            int sum = data.Skip(offset).Take(count).Sum(b => b) & 0xFFFF;
            expected.Append($"{count:X4} {sum:X4} ");
        }
        Assert.Equal(expected + "A OK\n", Run(m, "systest AT DATA.BIN"));
        m.Disk.Check();
    }

    /// <summary>FileReadAt keeps the last file it found: a read gives the file as it is now after a
    /// save of it, another file's save, a rename, a delete, a folder change and a format.</summary>
    [Fact]
    public void FileReadAtForgetsItsFileOnEveryChange()
    {
        var m = WithSysTest();
        Assert.Equal("aabb-b-xxy-\n", Run(m, "systest AC", 4_000_000_000));
        m.Disk.Check();
    }

    [Fact]
    public void DelayOfOneSecondTakesASecondOfTheBoardsClock()
    {
        var m = WithSysTest();
        long start = 0, end = 0;
        m.Sbc.Transmitted += b =>
        {
            if (b == '[') start = m.Cycles;
            if (b == ']') end = m.Cycles;
        };
        string text = Run(m, "systest TIME");
        long cycles = end - start;
        log.WriteLine($"Delay(1000) took {cycles} cycles");
        Assert.InRange(cycles, 14_730_854, 14_775_091);            // 1000 ms +1/-1 ms at 14.7456 MHz (the tick 14746 cycles)
        Assert.Matches(@"^\[\] 100[01] \d+\n$", text);
    }

    [Fact]
    public void BreakFromCtrlCAndNmi()
    {
        var m = WithSysTest();
        m.Mark();
        m.Type("systest BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Type("\x03");
        Assert.Equal("!0\n/ $ ", m.WaitFor("$ "));
        m.Mark();
        m.Type("systest BREAK\r");
        m.WaitFor("?");
        m.Run(100_000);
        m.Sbc.PressNmi();
        Assert.Equal("!0\n/ $ ", m.WaitFor("$ "));
    }

    [Fact]
    public void FileFormatCall()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "systest ERASE", 4_000_000_000));
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }
}
