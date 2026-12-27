using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>paint (Applets/Paint), driven with the mouse and keys of the keyboard and mouse card, on the video card's screen.</summary>
public class PaintTests
{
    private const int Across = 80, Down = 56;
    private const int White = 0xFFF, Black = 0x000, Red = 0xD00;
    private const int LeftButton = 0, RightButton = 1;

    private readonly ITestOutputHelper log;

    public PaintTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The board with its cards, and paint's mouse, which is moved to squares (8 dots) rather than by dots.</summary>
    private sealed class Easel
    {
        private int x = 40, y = 30;                             // paint starts it in the middle

        public Easel(long clockHz = HopperSbcV2.FastClockHz, bool open = true, params (string Name, byte[] Data)[] files)
        {
            Machine = new BiosMachine(boot: false, clockHz: clockHz, slots: new CardSlots()).WithCommands();
            Screen = new VideoCard(Machine.Sbc);
            Input = new InputCard(Machine.Sbc);
            Machine.Sbc.Slots!.Cards.Add(Screen);
            Machine.Sbc.Slots!.Cards.Add(Input);
            Machine.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
            Machine.Disk.Write("bin/paint", Builds.Applet("Paint/paint.asm").Image, true);
            foreach (var (name, data) in files) Machine.Disk.Write(name, data, false);
            Machine.Boot();
            if (open) Open();
        }

        public BiosMachine Machine { get; }
        public VideoCard Screen { get; }
        public InputCard Input { get; }

        public void Open()
        {
            Machine.Mark();
            Run(20);                                            // a frame: the console's page is shown
            Machine.Type("paint a.pic\r");
            for (int i = 0; i < 300 && Screen.Page == 0; i++) Run(10);
            Assert.Equal(1, Screen.Page);
            (x, y) = (40, 30);
        }

        public void Run(int milliseconds) => Machine.Sbc.RunCycles(Machine.Sbc.ClockHz / 1000 * milliseconds);

        /// <summary>Until the reports are sent, and then for paint to do what they ask.</summary>
        public void Settle(int milliseconds = 250)
        {
            while (Input.Pending > 0) Run(1);
            Run(milliseconds);
        }

        public void To(int column, int row)
        {
            Input.MouseMove((column - x) * 8, (row - y) * 8);
            (x, y) = (column, row);
        }

        public void Click(int column, int row, int button = LeftButton)
        {
            To(column, row);
            Input.MouseButton(button, true);
            Input.MouseButton(button, false);
            Settle();
        }

        public void Drag(int column, int row, int toColumn, int toRow, int button = LeftButton)
        {
            To(column, row);
            Input.MouseButton(button, true);
            To(toColumn, toRow);
            Input.MouseButton(button, false);
            Settle();
        }

        public void Key(string text)
        {
            Input.Type(text);
            Settle();
        }

        /// <summary>The picture's colours as the screen shows them, with the pointer moved off it.</summary>
        public int[,] Picture()
        {
            To(79, 59);
            Settle();
            var picture = new int[Across, Down];
            for (int row = 0; row < Down / 2; row++)
                for (int column = 0; column < Across; column++)
                {
                    var (character, upper, lower) = Screen.Cell(row, column);
                    Assert.Equal(0xDF, character);
                    (picture[column, 2 * row], picture[column, 2 * row + 1]) = (upper, lower);
                }
            return picture;
        }

        /// <summary>The squares of a colour.</summary>
        public HashSet<(int, int)> Squares(int colour)
        {
            var picture = Picture();
            return All().Where(p => picture[p.X, p.Y] == colour).Select(p => (p.X, p.Y)).ToHashSet();
        }

        public string Bar => Screen.RowText(29);

        public void NothingLost()
        {
            Assert.Equal(0, Screen.Crowded);
            Assert.Equal(0, Input.Uart.OverrunCount);
        }
    }

    private static IEnumerable<(int X, int Y)> All() => from y in Enumerable.Range(0, Down) from x in Enumerable.Range(0, Across) select (x, y);

    private static HashSet<(int, int)> Of(IEnumerable<(int, int)> squares) => squares.ToHashSet();

    private static IEnumerable<(int, int)> Box(int x0, int y0, int x1, int y1, bool solid) =>
        from y in Enumerable.Range(y0, y1 - y0 + 1) from x in Enumerable.Range(x0, x1 - x0 + 1)
        where solid || x == x0 || x == x1 || y == y0 || y == y1 select (x, y);

    /// <summary>Each square on the oval that fits the corners, by Zingl's method in plain integers; solid, those between too.</summary>
    private static HashSet<(int, int)> Oval(int left, int top, int right, int bottom, bool solid)
    {
        int a = right - left, b = bottom - top, odd = b & 1;
        int dx = 4 * (1 - a) * b * b, dy = 4 * (odd + 1) * a * a, err = dx + dy + odd * a * a;
        int x0 = left, x1 = right, y0 = top + (b + 1) / 2, y1 = y0 - odd;
        var squares = new HashSet<(int, int)>();
        void Pair()
        {
            foreach (int y in new[] { y0, y1 })
                for (int x = x0; x <= x1; x++)
                    if (solid || x == x0 || x == x1) squares.Add((x, y));
        }
        do
        {
            Pair();
            int twice = 2 * err;
            bool across = twice >= dx;
            if (twice <= dy) { y0++; y1--; err += dy += 8 * a * a; }
            if (across || 2 * err > dy) { x0++; x1--; err += dx += 8 * b * b; }
        }
        while (x0 <= x1);
        for (x0--, x1++; y0 - y1 <= b; y0++, y1--) Pair();
        return squares;
    }

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.BringUpClockHz)]
    public void ThePenDraws(long clockHz)
    {
        var e = new Easel(clockHz);
        Assert.Equal(" Pen    Line   Box    Oval   Fill   Solid  Undo   Clear  Save   Quit", e.Bar);
        Assert.False(e.Screen.Cursor.Shown);
        var pointer = e.Screen.Cell(15, 40);                    // in the middle: the upper of its two squares
        Assert.Equal((0xDF, White ^ 0x888, White), ((int)pointer.Character, pointer.Foreground, pointer.Background));
        e.Click(3, 2);
        e.Drag(10, 10, 20, 10);
        e.Drag(30, 5, 33, 8, RightButton);                      // white on white
        Assert.Equal(Of(Box(10, 10, 20, 10, true).Append((3, 2))), e.Squares(Black));
        Assert.Equal(Across * Down - 12, e.Squares(White).Count);
        e.NothingLost();
        log.WriteLine($"paint is {Builds.Applet("Paint/paint.asm").Image.Length} bytes");
    }

    [Fact]
    public void TheMouseStopsAtTheEdges()
    {
        var e = new Easel();
        e.Input.MouseMove(-2000, -2000);
        e.Input.MouseButton(LeftButton, true);
        e.Input.MouseMove(2000, 0);
        e.Input.MouseMove(0, 440);
        e.Input.MouseMove(-2000, 0);
        e.Input.MouseButton(LeftButton, false);
        e.Input.MouseMove(320, -200);                           // back to the middle, as the easel has it
        e.Settle();
        e.Input.MouseMove(2000, 2000);
        e.Input.MouseMove(-39 * 8, -29 * 8);
        Assert.Equal(Of(Box(0, 0, 79, 55, false).Where(p => p.Item1 > 0 || p.Item2 is 0 or 55)), e.Squares(Black));
    }

    /// <summary>Lines each way, boxes and ovals of odd and even sizes, thin ones too, drawn from any corner; and the same filled.</summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void Shapes(bool solid)
    {
        var e = new Easel();
        if (solid) e.Key("d");
        var random = new Random(1);
        (int, int, int, int)[] corners = { (0, 0, 79, 55), (5, 5, 5, 5), (10, 3, 11, 40), (60, 50, 20, 49), (1, 54, 78, 1), (30, 20, 37, 13), (12, 12, 52, 12), (70, 2, 70, 53) };
        foreach (var (x0, y0, x1, y1) in corners.Concat(Enumerable.Range(0, 6).Select(_ => (random.Next(80), random.Next(56), random.Next(80), random.Next(56)))))
        {
            var (left, right, top, bottom) = (Math.Min(x0, x1), Math.Max(x0, x1), Math.Min(y0, y1), Math.Max(y0, y1));
            e.Key("b");
            e.Drag(x0, y0, x1, y1);
            Assert.Equal(Of(Box(left, top, right, bottom, solid)), e.Squares(Black));
            e.Key("c");
            e.Key("o");
            e.Drag(x0, y0, x1, y1);
            Assert.Equal(Oval(left, top, right, bottom, solid), e.Squares(Black));
            e.Key("c");
            if (solid) continue;
            e.Key("l");
            e.Drag(x0, y0, x1, y1);
            var line = e.Squares(Black);
            Assert.Contains((x0, y0), line);
            Assert.Contains((x1, y1), line);
            Assert.Equal(Math.Max(right - left, bottom - top) + 1, line.Count);
            Assert.All(line, p => Assert.True(Math.Abs((p.Item1 - x0) * (y1 - y0) - (p.Item2 - y0) * (x1 - x0)) <= Math.Max(right - left, bottom - top), $"{p} on {x0},{y0} {x1},{y1}"));
            e.Key("c");
        }
        e.NothingLost();
    }

    /// <summary>A shape follows the mouse over what is there, and leaves nothing of itself behind.</summary>
    [Fact]
    public void AShapeIsStretchedOverThePicture()
    {
        var e = new Easel();
        e.Drag(0, 20, 79, 20);
        e.Key("ob");
        e.To(40, 30);
        e.Input.MouseButton(LeftButton, true);
        foreach (var (x, y) in new[] { (70, 50), (10, 10), (45, 35), (30, 12), (60, 59), (50, 25) })
        {
            e.To(x, y);
            e.Settle(60);
        }
        e.Input.MouseButton(LeftButton, false);
        e.Settle();
        Assert.Equal(Of(Box(0, 20, 79, 20, true).Concat(Box(40, 25, 50, 30, false))), e.Squares(Black));
        e.Key("u");
        Assert.Equal(Of(Box(0, 20, 79, 20, true)), e.Squares(Black));
        e.Key("u");                                             // and back
        Assert.Contains((50, 25), e.Squares(Black));
    }

    [Fact]
    public void FillStopsAtTheLines()
    {
        var e = new Easel();
        e.Key("b");
        e.Drag(10, 10, 30, 30);
        e.Click(3 * 4 + 1, 56);                                 // the fourth colour
        e.Click(4 * 7 + 2, 58);                                 // Fill
        e.Click(20, 20);
        Assert.Equal(Of(Box(11, 11, 29, 29, true)), e.Squares(Red));
        e.Click(0, 0);
        e.Settle(400);
        Assert.Equal(Of(Box(10, 10, 30, 30, false)), e.Squares(Black));
        Assert.Equal(Across * Down - 80, e.Squares(Red).Count);
        e.Click(20, 20);                                        // its own colour: nothing
        e.Key("c");
        e.Click(40, 30);                                        // every square
        e.Settle(400);
        Assert.Equal(Across * Down, e.Squares(Red).Count);
        e.NothingLost();
    }

    [Fact]
    public void TheMixerChangesAColourEverywhere()
    {
        var e = new Easel();
        e.Drag(10, 10, 20, 10);
        Assert.Equal("R0 G0 B0", e.Screen.RowText(28)[70..]);
        e.Click(71, 57);
        e.Click(71, 57);
        e.Click(74, 57);
        e.Click(74, 57, RightButton);
        e.Click(74, 57, RightButton);                           // not below 0
        e.To(77, 57);
        for (int i = 0; i < 20; i++) e.Input.MouseMove(0, 0, 1);    // nor past 15
        e.Settle();
        Assert.Equal("R2 G0 BF", e.Screen.RowText(28)[70..]);
        Assert.Equal(Of(Box(10, 10, 20, 10, true)), e.Squares(0x20F));
        e.To(40, 30);
        e.Input.MouseMove(0, 0, -1);                            // elsewhere the wheel changes the left button's colour
        e.Input.MouseMove(0, 0, -1);
        e.Settle();
        Assert.Equal("RC GC BC", e.Screen.RowText(28)[70..]);
    }

    [Fact]
    public void APictureIsSavedAndOpened()
    {
        var e = new Easel();
        e.Click(71, 57);
        e.Drag(0, 0, 79, 55);
        e.Click(5 * 4, 57, RightButton);
        e.Drag(3, 40, 60, 40, RightButton);
        var picture = e.Picture();
        e.Click(8 * 7 + 3, 58);
        Assert.EndsWith("Saved", e.Bar);
        e.Click(9 * 7 + 3, 58);                                 // nothing to lose: it ends
        e.Machine.WaitFor("/ $ ", 50_000_000);
        e.Run(50);
        Assert.Equal(0, e.Screen.Page);
        Assert.True(e.Screen.Cursor.Shown);
        Assert.Contains("/ $ paint a.pic", Enumerable.Range(0, 30).Select(e.Screen.RowText));
        byte[] file = e.Machine.Disk.Read("a.pic")!;
        Assert.Equal(4 + 32 + Across * Down / 2, file.Length);
        Assert.Equal("PIC1", System.Text.Encoding.ASCII.GetString(file, 0, 4));
        e.Input.Type("echo hi\r");                              // the keyboard is the console's again
        e.Settle();
        Assert.Contains("hi", Enumerable.Range(0, 30).Select(e.Screen.RowText));
        e.Open();
        Assert.Equal(picture, e.Picture());
        e.NothingLost();
    }

    /// <summary>The sample (Applets/Paint/mountain.pic) as its file has it.</summary>
    [Fact]
    public void TheMountainOpens()
    {
        byte[] file = File.ReadAllBytes(TestPaths.Repo("Applets/Paint/mountain.pic"));
        var e = new Easel(files: ("a.pic", file));
        var picture = e.Picture();
        Assert.All(All(), p =>
        {
            int two = file[36 + p.Y * 40 + p.X / 2], colour = p.X % 2 == 0 ? two >> 4 : two & 15;
            Assert.Equal(file[4 + 2 * colour] << 8 | file[5 + 2 * colour], picture[p.X, p.Y]);
        });
        e.Key("q");                                             // nothing drawn: nothing asked
        e.Machine.WaitFor("/ $ ", 50_000_000);
    }

    [Fact]
    public void QuitAsksBeforeAPictureIsLost()
    {
        var e = new Easel();
        e.Click(3, 3);
        e.Key("q");
        Assert.EndsWith("Save? y/n", e.Bar);
        e.Key("p");                                             // anything else: go on
        Assert.DoesNotContain("Save?", e.Bar);
        e.Key("q");
        e.Click(4, 4);
        Assert.DoesNotContain("Save?", e.Bar);
        e.Input.Press(0x06, InputCard.LeftControl);             // Ctrl-C asks too
        e.Settle();
        Assert.EndsWith("Save? y/n", e.Bar);
        e.Key("y");
        e.Machine.WaitFor("/ $ ", 50_000_000);
        Assert.NotNull(e.Machine.Disk.Read("a.pic"));
        byte[] first = e.Machine.Disk.Read("a.pic")!;
        e.Open();
        e.Click(30, 30);
        e.Machine.Type("qn");                                   // the serial port's keys work too
        e.Machine.WaitFor("/ $ ", 50_000_000);
        Assert.Equal(first, e.Machine.Disk.Read("a.pic"));
    }

    [Fact]
    public void ItSaysWhatIsWrong()
    {
        var e = new Easel(open: false, files: new[] { ("short", new byte[100]), ("long", new byte[5000]), ("other", new byte[2276]) });
        Assert.Equal("usage: paint file\n", e.Machine.Command("paint"));
        foreach (string name in new[] { "short", "long", "other" })
            Assert.Equal("paint: not a picture\n", e.Machine.Command("paint " + name));
        e.Machine.Command("screen off");
        Assert.Equal("paint: no video card with a mouse and keyboard card\n", e.Machine.Command("paint a.pic"));
    }
}
