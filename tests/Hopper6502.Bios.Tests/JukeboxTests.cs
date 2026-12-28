using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>jukebox (Applets/Jukebox) on the v3 board with its sound, video and keyboard and mouse cards.</summary>
public class JukeboxTests
{
    private const string Up = "\x1B[A", Down = "\x1B[B", Left = "\x1B[D", Escape = "\x1B";
    private const int TimeRow = 28, HelpRow = 29, FirstRow = 4;

    private readonly ITestOutputHelper log;

    public JukeboxTests(ITestOutputHelper log) { this.log = log; }

    private static byte[] Words(params int[] words) => words.SelectMany(w => new[] { (byte)w, (byte)(w >> 8) }).ToArray();

    private static byte[] Tune(string title, params int[] music) => Words(new[] { 0xE001 }.Concat(title.Select(c => (int)c)).Append(0).Concat(music).ToArray());

    /// <summary>A tune of a number of seconds: every tenth of one, voice A's period and level, then B's, then C's and the noise.</summary>
    private static int[] Music(int seconds) =>
        Enumerable.Range(0, seconds * 10).SelectMany(i => new[] { i % 256, 0x0101, 0x0738, 0x0800 | 1 + i % 15, 0x0200 | (i * 7) % 256, 0x0302, 0x090C, 0x0600 | i % 32, 0xF00A }).ToArray();

    private static readonly int[] Quiet = { 0x0800, 0x0900, 0x0A00, 0x07FF };

    /// <summary>The board with its cards and files; a name that ends in "/" is a folder.</summary>
    private sealed class Juke
    {
        private int x = 40, y = 15;                             // the mouse starts in the middle

        public Juke(long clockHz = HopperSbcV2.FastClockHz, bool input = true, params (string Name, byte[] Data)[] files)
        {
            Machine = new BiosMachine(boot: false, clockHz: clockHz, slots: new CardSlots()).WithCommands();
            Sound = new SoundCard(Machine.Sbc);
            Screen = new VideoCard(Machine.Sbc);
            Input = new InputCard(Machine.Sbc);
            Machine.Sbc.Slots!.Cards.Add(Sound);
            Machine.Sbc.Slots!.Cards.Add(Screen);
            if (input) Machine.Sbc.Slots!.Cards.Add(Input);
            Machine.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
            Machine.Disk.Write("bin/jukebox", Builds.Applet("Jukebox/jukebox.asm").Image, true);
            foreach (var (name, data) in files)
            {
                if (name.EndsWith('/')) Machine.Disk.MakeFolder(name.TrimEnd('/'));
                else Machine.Disk.Write(name, data, false);
            }
            Machine.Boot();
            Run(50);
        }

        public BiosMachine Machine { get; }
        public SoundCard Sound { get; }
        public VideoCard Screen { get; }
        public InputCard Input { get; }

        public void Run(int milliseconds) => Machine.Sbc.RunCycles(Machine.Sbc.ClockHz / 1000 * milliseconds);

        public void Start(string command = "jukebox")
        {
            Machine.Mark();
            Sound.Writes.Clear();
            Machine.Type(command + "\r");
            Until(() => Screen.Page == 1 && Screen.RowText(HelpRow).Contains("Esc"));
        }

        public void Until(Func<bool> done, int milliseconds = 20_000)
        {
            for (int i = 0; i < milliseconds && !done(); i += 10) Run(10);
            Assert.True(done(), string.Join("\n", Enumerable.Range(0, 30).Select(Screen.RowText)));
        }

        public void Key(string keys)
        {
            Machine.Type(keys);
            Run(250);
        }

        public void To(int column, int row)
        {
            Input.MouseMove((column - x) * 8, (row - y) * 16);
            (x, y) = (column, row);
        }

        public void Settle()
        {
            while (Input.Pending > 0) Run(1);
            Run(250);
        }

        public void Click(int column, int row)
        {
            To(column, row);
            Input.MouseButton(0, true);
            Input.MouseButton(0, false);
            Settle();
        }

        public void PlayingTune() => Until(() => Screen.RowText(HelpRow).Contains("pause"));

        public void Listing() => Until(() => Screen.RowText(HelpRow).Contains("choose"));

        /// <summary>The names listed, down the screen.</summary>
        public string[] List => Enumerable.Range(FirstRow, 23).Select(r => Screen.RowText(r).PadRight(80)[5..21].Trim()).TakeWhile(n => n != "").ToArray();

        /// <summary>The entry chosen: the row with the arrow.</summary>
        public string Chosen => Enumerable.Range(FirstRow, 23).Where(r => Screen.Cell(r, 3).Character != ' ').Select(r => Screen.RowText(r)[5..21].Trim()).SingleOrDefault() ?? "";

        public string Elapsed => Screen.RowText(TimeRow).PadRight(80)[4..10].Trim();

        /// <summary>Back at the prompt in a folder, with the console's screen and the font as they were.</summary>
        public void Ended(IReadOnlyList<byte> font, string prompt = "/ $ ")
        {
            Machine.WaitFor(prompt, 100_000_000);
            Run(50);
            Assert.Equal(0, Screen.Page);
            Assert.True(Screen.Cursor.Shown);
            Assert.Equal(font, Screen.Font);
            Assert.Equal(new byte[] { 0, 0, 0 }, Sound.Registers.Skip(8).Take(3));
            Assert.Equal(0xFF, Sound.Registers[7]);
            NothingLost();
        }

        public void NothingLost()
        {
            Assert.Equal(0, Screen.Crowded);
            Assert.Equal(0, Sound.Crowded);
            Assert.Equal(0, Sound.Strays);
            Assert.Equal(0, Input.Uart.OverrunCount);
        }
    }

    /// <summary>What a tune writes and when, in ms from its first write.</summary>
    private static List<(int Word, int Ms)> Due(int[] music)
    {
        var due = new List<(int, int)>();
        int ms = 0;
        foreach (int word in music)
        {
            if (word >= 0xF000) ms += (word & 0xFFF) * 10;
            else if (word < 0x1000) due.Add((word, ms));
        }
        return due;
    }

    /// <summary>The whole tune is on the card in time, with the screen drawn between its writes, and the title and times are printed at the end.</summary>
    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.BringUpClockHz)]
    public void ATuneNamedKeepsItsTimeToTheEnd(long clockHz)
    {
        int[] music = Music(4);
        var j = new Juke(clockHz, files: new[] { ("music/", Array.Empty<byte>()), ("music/a", Tune("The Tune", music)) });
        byte[] font = j.Screen.Font.ToArray();
        j.Start("jukebox music/a");
        j.Run(500);
        Assert.Contains("The Tune", j.Screen.RowText(2));
        Assert.EndsWith("0:04", j.Screen.RowText(TimeRow).TrimEnd());
        Assert.False(j.Screen.Cursor.Shown);
        j.Ended(font);
        Assert.EndsWith("The Tune\n0:04 of 0:04\n/ $ ", j.Machine.Output);
        var due = Due(music);
        var writes = j.Sound.Writes.ToList();
        int first = 4;                                          // after the silence
        Assert.Equal(Quiet.Concat(due.Select(d => d.Word)).Concat(Quiet), writes.Take(due.Count + 8).Select(w => w.Register << 8 | w.Value));
        double late = due.Select((d, i) => (writes[first + i].Cycles - writes[first].Cycles) * 1000.0 / clockHz - d.Ms).Max();
        log.WriteLine($"{late:F2} ms late at most; jukebox is {Builds.Applet("Jukebox/jukebox.asm").Image.Length} bytes");
        Assert.InRange(late, 0, 5);
    }

    [Fact]
    public void ItListsFoldersThenTunesInOrder()
    {
        var j = new Juke(files: new[] { ("pop/", Array.Empty<byte>()), ("zebra", Tune("Z", Music(1))), ("games/", Array.Empty<byte>()), ("notes", new byte[500]), ("ant.snd", Tune("Ants", Music(1))),
            ("empty", Array.Empty<byte>()), ("pop/one", Tune("Number One", Music(1))), ("title", Tune("Only a title")) });
        byte[] font = j.Screen.Font.ToArray();
        j.Start();
        Assert.Equal(new[] { "bin/", "games/", "pop/", "ant.snd", "title", "zebra" }, j.List);
        Assert.Contains("3 tunes", j.Screen.RowText(2));
        Assert.Contains("Ants", j.Screen.RowText(FirstRow + 3));
        Assert.Equal("bin/", j.Chosen);
        j.Key(Up);                                              // already at the top
        Assert.Equal("bin/", j.Chosen);
        j.Key(Down + Down);
        Assert.Equal("pop/", j.Chosen);
        j.Key("\r");
        j.Until(() => j.List.Contains("../"));
        Assert.Equal(new[] { "../", "one" }, j.List);
        Assert.Contains("/pop", j.Screen.RowText(2));
        Assert.Contains("1 tune", j.Screen.RowText(2));
        Assert.Equal("one", j.Chosen);
        j.Key(Left);                                            // up, the folder left chosen
        j.Until(() => !j.List.Contains("../"));
        Assert.Equal("pop/", j.Chosen);
        j.Key("\r");
        j.Until(() => j.List.Contains("../"));
        j.Key(Escape);                                          // up as well, then out
        j.Until(() => !j.List.Contains("../"));
        j.Key(Escape);
        j.Ended(font);
    }

    [Fact]
    public void TheNextTuneIsChosenAfterOneThatEnds()
    {
        var j = new Juke(files: new[] { ("m/", Array.Empty<byte>()), ("m/a", Tune("First", Music(1))), ("m/b", Tune("Second", Music(20))), ("m/c", Tune("Only a title")) });
        byte[] font = j.Screen.Font.ToArray();
        j.Machine.Command("cd m");
        j.Start();
        Assert.Equal("a", j.Chosen);
        j.Key("\r");
        j.PlayingTune();
        Assert.Contains("First", j.Screen.RowText(2));
        j.Listing();
        Assert.Equal("b", j.Chosen);
        j.Key("\r");
        j.PlayingTune();
        Assert.Contains("Second", j.Screen.RowText(2));
        j.Key(Escape);                                          // stopped: still chosen
        j.Listing();
        Assert.Equal("b", j.Chosen);
        j.Key(Down + "\r");                                     // no music in it
        j.PlayingTune();
        j.Listing();
        Assert.Equal("c", j.Chosen);
        j.Key("\r");
        j.PlayingTune();
        j.Key("\x03");                                          // out from anywhere
        j.Ended(font, "/m $ ");
    }

    [Fact]
    public void APauseHoldsTheTune()
    {
        int[] music = Music(4);
        var j = new Juke(files: ("a", Tune("The Tune", music)));
        j.Start("jukebox a");
        j.Run(1000);
        j.Key(" ");
        Assert.Contains("PAUSED", j.Screen.RowText(HelpRow));
        int written = j.Sound.Writes.Count;
        string at = j.Elapsed;
        j.Run(1500);
        Assert.Equal(written, j.Sound.Writes.Count);
        Assert.Equal(at, j.Elapsed);
        Assert.Equal(0, j.Sound.Registers[8]);
        long before = j.Machine.Sbc.Cycles;
        j.Key("p");
        Assert.DoesNotContain("PAUSED", j.Screen.RowText(HelpRow));
        j.Machine.WaitFor("/ $ ", 100_000_000);
        Assert.Contains("0:04 of 0:04", j.Machine.Output);
        Assert.InRange((j.Machine.Sbc.Cycles - before) / (double)HopperSbcV2.FastClockHz, 3, 4.5);  // what was left, and a second
    }

    /// <summary>The mouse's whole way round: a folder, a tune, a point on the line, a drag, the play button, back and quit.</summary>
    [Fact]
    public void TheMouseWorksEverything()
    {
        int[] music = Music(60);
        var j = new Juke(files: new[] { ("m/", Array.Empty<byte>()), ("m/a", Tune("First", music)), ("m/b", Tune("Second", music)) });
        byte[] font = j.Screen.Font.ToArray();
        j.Start();
        j.Click(8, FirstRow + 1);
        Assert.Equal("m/", j.Chosen);
        j.Click(8, FirstRow + 1);                               // the one chosen: opened
        j.Until(() => j.List.Contains("../"));
        j.Input.MouseMove(0, 0, -1);                            // the wheel, towards you: down
        j.Settle();
        Assert.Equal("b", j.Chosen);
        j.Click(30, FirstRow + 2);
        j.PlayingTune();
        Assert.Contains("Second", j.Screen.RowText(2));

        // the line's 60 cells are the tune's 60 seconds; the chip has what it had there
        j.Sound.Writes.Clear();
        j.Click(10 + 30, TimeRow);
        Assert.StartsWith("0:30", j.Elapsed);
        var had = new int[16];
        foreach (int word in music.Take(300 * 9).Where(w => w < 0x1000)) had[word >> 8] = word & 0xFF;
        var written = j.Sound.Writes.Select(w => (w.Register, (int)w.Value)).ToList();
        int restored = Enumerable.Range(0, written.Count - 13).First(i => Enumerable.Range(0, 14).All(k => written[i + k].Register == 13 - k));
        Assert.All(Enumerable.Range(0, 14), k => Assert.Equal(13 - k == 7 ? had[7] | 0xC0 : had[13 - k], written[restored + k].Item2));
        Assert.Equal(music.Skip(300 * 9).Take(9).Where(w => w < 0x1000), written.Skip(restored + 14).Take(8).Select(w => w.Register << 8 | w.Item2));

        j.To(10 + 45, TimeRow);
        j.Input.MouseButton(0, true);
        j.To(10 + 5, 20);                                       // held, it follows from anywhere
        j.Settle();
        Assert.StartsWith("0:05", j.Elapsed);
        j.Input.MouseButton(0, false);
        j.To(10 + 50, TimeRow);                                 // and let go, it does not
        j.Settle();
        Assert.StartsWith("0:05", j.Elapsed);

        j.Click(2, TimeRow);
        Assert.Contains("PAUSED", j.Screen.RowText(HelpRow));
        j.Click(5, HelpRow);
        Assert.DoesNotContain("PAUSED", j.Screen.RowText(HelpRow));
        j.Click(3, 0);                                          // Back
        j.Listing();
        Assert.Equal("b", j.Chosen);
        j.Click(3, 0);
        j.Until(() => !j.List.Contains("../"));
        Assert.Equal("m/", j.Chosen);
        Assert.Contains("Quit", j.Screen.RowText(0));
        j.Click(3, 0);
        j.Ended(font);
        j.Input.Type("echo hi\r");                              // the keyboard is the console's again
        j.Settle();
        Assert.Contains("hi", Enumerable.Range(0, 30).Select(j.Screen.RowText));
    }

    [Fact]
    public void ALongListScrollsAndStopsAt64()
    {
        var files = Enumerable.Range(0, 70).Select(i => ($"m/t{i:D2}", Tune($"Tune {i}", Music(1)))).Prepend(("m/", Array.Empty<byte>())).ToArray();
        var j = new Juke(files: files);
        j.Machine.Command("cd m");
        j.Start();
        Assert.Contains("63 tunes", j.Screen.RowText(2));       // and the way up
        Assert.Equal(23, j.List.Length);
        j.Machine.Type(string.Concat(Enumerable.Repeat(Down, 70)));
        j.Until(() => j.Chosen == "t62");
        j.Run(100);
        Assert.Equal("t62", j.Chosen);
        Assert.Equal("t62", j.List[^1]);
        Assert.Equal(23, j.List.Length);
        j.Machine.Type(string.Concat(Enumerable.Repeat(Up, 70)));
        j.Until(() => j.Chosen == "../");
        j.NothingLost();
    }

    [Fact]
    public void KeysAloneAreEnough()
    {
        var j = new Juke(input: false, files: ("a", Tune("The Tune", Music(3))));
        byte[] font = j.Screen.Font.ToArray();
        j.Start();
        j.Key(Down + "\r");
        j.PlayingTune();
        j.Key(Escape);
        j.Listing();
        j.Key("\x03");
        j.Ended(font);
    }

    /// <summary>The demo (Applets/Sound/mountain.snd), its writes as the file has them.</summary>
    [Fact]
    public void TheMountainKingPlays()
    {
        byte[] file = File.ReadAllBytes(TestPaths.Repo("Applets/Sound/mountain.snd"));
        int[] words = Enumerable.Range(0, file.Length / 2).Select(i => file[2 * i] | file[2 * i + 1] << 8).ToArray();
        int[] writes = words.Skip(Array.IndexOf(words, 0) + 1).Where(w => w < 0x1000).ToArray();
        var j = new Juke(files: ("mountain.snd", file));
        byte[] font = j.Screen.Font.ToArray();
        j.Start("jukebox /mountain.snd");
        j.Run(3000);
        int[] heard = j.Sound.Writes.Skip(4).Select(w => w.Register << 8 | w.Value).ToArray();
        Assert.True(heard.Length > 25, $"{heard.Length} writes");
        Assert.Equal(writes.Take(heard.Length), heard);
        Assert.Contains("In the Hall of the Mountain King - Grieg", j.Screen.RowText(2));
        Assert.Contains("Hz", j.Screen.RowText(19));
        j.Key(Escape);
        j.Ended(font);
    }

    [Fact]
    public void ItSaysWhatIsWrong()
    {
        var j = new Juke(files: new[] { ("notes", new byte[100]), ("a", Tune("The Tune", Music(1))), ("m/", Array.Empty<byte>()), ("m/none/", Array.Empty<byte>()), ("m/x/", Array.Empty<byte>()), ("m/x/notes", new byte[9]) });
        Assert.Equal("usage: jukebox [file]\n", j.Machine.Command("jukebox a b"));
        Assert.Equal("jukebox: not a sound file\n", j.Machine.Command("jukebox notes"));
        Assert.Equal("file not found\n", j.Machine.Command("jukebox nowhere"));
        j.Machine.Command("cd m/x");
        Assert.Equal("jukebox: no sound files here\n", j.Machine.Command("jukebox"));
        j.Machine.Command("cd /");
        j.Machine.Command("screen off");
        Assert.Equal("jukebox: no video card\n", j.Machine.Command("jukebox a"));
        Assert.Equal("jukebox: no video card\n", j.Machine.Command("jukebox"));
        Assert.Empty(j.Sound.Writes);
    }
}
