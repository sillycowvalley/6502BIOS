using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>The console on the video card (Applets/Screen): the BIOS finds the card and runs /bin/screen, and its driver draws what the board prints.</summary>
public class ScreenTests
{
    private const int Green = 0x7F7;

    private readonly ITestOutputHelper log;

    public ScreenTests(ITestOutputHelper log) { this.log = log; }

    private static (BiosMachine Machine, VideoCard Card) Machine(bool boot = true, long clockHz = HopperSbcV2.FastClockHz, params (string Name, string Source)[] programs)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, slots: new CardSlots()).WithCommands();
        var card = new VideoCard(m.Sbc);
        m.Sbc.Slots!.Cards.Add(card);
        m.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
        foreach (var (name, source) in programs) m.Disk.Write("bin/" + name, Builds.Applet(source).Image, true);
        if (boot) m.Boot();
        return (m, card);
    }

    /// <summary>Types cat of a file holding text, after the screen is cleared.</summary>
    private static (BiosMachine Machine, VideoCard Card) Show(string text)
    {
        var (m, card) = Machine(boot: false);
        m.Disk.Write("t", System.Text.Encoding.Latin1.GetBytes("\x1B[2J\x1B[H" + text), false);
        m.Boot();
        m.Command("cat t");
        Settle(m);
        Assert.Equal(0, card.Crowded);
        return (m, card);
    }

    /// <summary>A frame, so the card shows the top row it was given.</summary>
    private static void Settle(BiosMachine m) => m.Sbc.RunCycles(m.Sbc.ClockHz / 50);

    private static string[] Screen(VideoCard card) => Enumerable.Range(0, VideoCard.Rows).Select(card.RowText).ToArray();

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.BringUpClockHz)]
    public void TheConsoleIsOnTheCardFromReset(long clockHz)
    {
        var (m, card) = Machine(clockHz: clockHz);
        string text = m.Command("echo hello");
        Settle(m);
        Assert.Equal("hello\n", text);
        Assert.True(card.Enabled);
        Assert.Equal(new[] { "/ $ echo hello", "hello", "/ $" }, Screen(card).Take(3));
        Assert.All(Screen(card).Skip(3), r => Assert.Equal("", r));
        Assert.Equal((true, 2, 4), card.Cursor);
        Assert.Equal(((byte)'h', Green, 0), card.Cell(1, 0));
        Assert.Equal(0, card.Crowded);
        Assert.Equal(Fonts(), card.Font);
        Assert.Contains("memory 52990 bytes free", m.Command("mem"));          // 1,536 bytes less
    }

    private static byte[] Fonts()
    {
        var rows = File.ReadAllLines(TestPaths.Repo("src/Hopper6502.Ui/Fonts/VIDFONT_R16.txt")).Where(l => l.Length == 8 && l.All(c => c is 'X' or '.'));
        return rows.Select(l => Convert.ToByte(l.Replace('X', '1').Replace('.', '0'), 2)).ToArray();
    }

    [Fact]
    public void ScreenOffAndOn()
    {
        var (m, card) = Machine();
        Assert.Equal("", m.Command("screen off"));
        Assert.False(card.Enabled);
        long accesses = card.Accesses;
        Assert.Contains("memory 54526 bytes free", m.Command("mem"));
        Assert.Equal(accesses, card.Accesses);
        Assert.Equal("usage: screen [off]\n", m.Command("screen on"));
        Assert.Equal("usage: screen [off]\n", m.Command("screen off x"));
        Assert.Equal("", m.Command("screen"));
        m.Command("echo again");
        Settle(m);
        Assert.Equal(new[] { "/ $ echo again", "again", "/ $" }, Screen(card).Take(3));
        Assert.Equal("", m.Command("screen"));                                   // on already: afresh
        Settle(m);
        Assert.Equal(new[] { "/ $", "" }, Screen(card).Take(2));
    }

    /// <summary>With no card the BIOS runs nothing, and screen says so.</summary>
    [Fact]
    public void WithoutACardTheConsoleIsTheSerialPort()
    {
        foreach (var slots in new[] { null, new CardSlots() })
        {
            var m = new BiosMachine(boot: false, slots: slots).WithCommands();
            m.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
            m.Boot();
            Assert.Contains("memory 54526 bytes free", m.Command("mem"));
            Assert.Equal("screen: no video card\n", m.Command("screen"));
        }
    }

    [Fact]
    public void ItScrolls()
    {
        var (m, card) = Show(string.Concat(Enumerable.Range(1, 100).Select(i => $"line {i}\n")));
        Assert.Equal(Enumerable.Range(72, 29).Select(i => $"line {i}").Append("/ $"), Screen(card));
        Assert.Equal((true, 29, 4), card.Cursor);
    }

    [Fact]
    public void ControlsTabsAndWraps()
    {
        string wide = new string('a', 79) + "bc";
        var (_, card) = Show(wide + "\n" + new string('d', 80) + "\n" + "x\ty\tz\rX\nab\b\bAB\x7F\x07!\n");
        Assert.Equal(new[] { new string('a', 79) + "b", "c", new string('d', 80), "X       y       z", "AB!" }, Screen(card).Take(5));
    }

    [Fact]
    public void TheCursorMovesAndTheScreenErases()
    {
        var (_, card) = Show("one\ntwo three\nfour\nfive\n"
            + "\x1B[2;5H\x1B[K" + "T"                       // row 2, to the end of the line
            + "\x1B[4d\x1B[3G" + "X" + "\x1B[2AY\x1B[BZ"     // X over the v, up two, down one
            + "\x1B[2D\x1B[Cw"
            + "\x1B[s\x1B[10;10Hten\x1B[u!"
            + "\x1B[99;99H*\x1B[99A\x1B[99D0"
            + "\x1B[20;1Hgone\x1B[20;3H\x1B[J");
        Assert.Equal("0ne", card.RowText(0));
        Assert.Equal("twoYT", card.RowText(1)[..5].Replace(" ", "Y"));
        Assert.Equal("fiX", card.RowText(3)[..3]);
        Assert.Equal("         ten", card.RowText(9));
        Assert.Equal("go/ $", card.RowText(19));
        Assert.Equal("", card.RowText(29));
        log.WriteLine(string.Join("\n", Screen(card)));
    }

    [Fact]
    public void Colours()
    {
        var (_, card) = Show("a\x1B[31mb\x1B[1;33mc\x1B[22md\x1B[44me\x1B[7mf\x1B[27;39;49mg\x1B[1mh\x1B[0mi\x1B[1;30;47mj\x1B[mk");
        (int, int)[] expected = { (Green, 0), (0xA00, 0), (0xFF0, 0), (0xAA0, 0), (0xAA0, 0x00A), (0x00A, 0xAA0), (Green, 0), (0xAFA, 0), (Green, 0), (0, 0xAAA), (Green, 0) };
        Assert.Equal(expected, Enumerable.Range(0, expected.Length).Select(c => (card.Cell(0, c).Foreground, card.Cell(0, c).Background)));
        Assert.Equal("abcdefghijk/ $", card.RowText(0));
    }

    [Fact]
    public void TheCursorHides()
    {
        var (_, card) = Show("\x1B[?25l");
        Assert.False(card.Cursor.Shown);
        (_, card) = Show("\x1B[?25l\x1B[?25h\x1B[?82l");
        Assert.True(card.Cursor.Shown);
    }

    /// <summary>A board with the video card and another board's disk, /bin/screen added to it.</summary>
    private static (BiosMachine Machine, VideoCard Card) WithScreen(BiosMachine other)
    {
        var m = new BiosMachine(boot: false, slots: new CardSlots());
        var card = new VideoCard(m.Sbc);
        m.Sbc.Slots!.Cards.Add(card);
        other.Sbc.Card.Image.CopyTo(m.Sbc.Card.Image, 0);
        m.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
        m.Boot();
        return (m, card);
    }

    /// <summary>
    /// Runs the commands on both boards: the same output, the driver's code untouched, and the console's last lines on
    /// the card.
    /// </summary>
    private void SameWithTheScreen(BiosMachine plain, params string[] commands)
    {
        var (m, card) = WithScreen(plain);
        byte[] driver = Enumerable.Range(0xDA00, 0x300).Select(a => m.Sbc.PeekRam((ushort)a)).ToArray();
        string last = "";
        foreach (string command in commands)
        {
            long from = plain.Cycles, fromScreen = m.Cycles;
            string expected = plain.Command(command, 2_000_000_000);
            last = m.Command(command, 2_000_000_000);
            log.WriteLine($"$ {command}\n{last}{plain.Cycles - from:N0} cycles, {m.Cycles - fromScreen:N0} with the screen");
            Assert.Equal(expected, last);
        }
        Settle(m);
        Assert.Equal(driver, Enumerable.Range(0xDA00, 0x300).Select(a => m.Sbc.PeekRam((ushort)a)));
        Assert.Equal(0, card.Crowded);
        string[] shown = Screen(card).Where(r => r != "").SkipLast(1).ToArray();
        string[] lines = last.Replace("\r", "").TrimEnd('\n').Split('\n').Select(l => l.TrimEnd()).Where(l => l != "").ToArray();
        int count = Math.Min(20, lines.Length);
        Assert.Equal(lines[^count..], shown[^count..]);
    }

    [Fact]
    public void PasAndAsmWorkUnderTheScreen() =>
        SameWithTheScreen(PasTests.Board(("t.pas", "program t; var a: array[1..500] of integer; i: integer; s: string[80];\n"
            + "begin s := 'sum'; for i := 1 to 500 do a[i] := i; for i := 2 to 500 do a[i] := a[i] + a[i - 1] mod 7; writeln(s, a[500]); end.\n")),
            "pas t", "t");

    [Fact]
    public void CcWorksUnderTheScreen() =>
        SameWithTheScreen(CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c")), "cc /c/hello.c", "/c/hello");

    [Fact]
    public void MkuWorksUnderTheScreen() =>
        SameWithTheScreen(MkuTests.Card(false), "mku /usr/include/interface/zeropage.asm");

    [Fact]
    public void HopperAndIntWorkUnderTheScreen()
    {
        var built = HopperTests.Compile("program Probe { uses \"/Source/System/System\" uses \"/Source/System/IO\" Hopper() { uint a = 0; for (uint i = 1; i <= 100; i++) { a = a + i; } IO.WriteLn(a.ToString()); } }");
        var plain = new BiosMachine(boot: false);
        plain.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        plain.Disk.Write("bin/int", Builds.Applet("Int/int.asm").Image, true);
        plain.Disk.Write("t", built.Program!.ToBytes(), (byte)0x20);
        plain.Disk.Write("t.int", System.Text.Encoding.ASCII.GetBytes("10 DIM A(500)\n20 FOR I=1 TO 500: A(I)=I: NEXT I\n30 PRINT A(500)\n40 END\n"), false);
        plain.Boot();
        SameWithTheScreen(plain, "hvm t", "int t");
    }
}
