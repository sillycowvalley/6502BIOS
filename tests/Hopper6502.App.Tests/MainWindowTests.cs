using System.Diagnostics;
using Avalonia;
using Avalonia.Headless;
using Avalonia.Input;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

/// <summary>The real window, headless: building, running and debugging through it, with screenshots.</summary>
public class MainWindowTests
{
    /// <summary>Where screenshots go (HOPPER6502_SCREENSHOTS, else beside the tests).</summary>
    private static string ScreenshotFolder
    {
        get
        {
            string folder = Environment.GetEnvironmentVariable("HOPPER6502_SCREENSHOTS")
                ?? Path.Combine(AppContext.BaseDirectory, "screenshots");
            Directory.CreateDirectory(folder);
            return folder;
        }
    }

    /// <summary>Opens the window with fresh settings.</summary>
    private static MainView Open(RunMode mode, params string[] files)
    {
        SavedSettings.Detached = true;
        SavedSettings.Current = new AppSettings
        {
            RunMode = mode,
            FullSpeed = true,
            SaveHex = false,
            CardPath = Path.Combine(TestPaths.TempFolder(), "CF.img"),
            BiosPath = null,   // the IDE's default: the repository's BIOS (BIOS/BIOS.asm)
        };
        var host = new MainWindow(files);
        host.Show();
        var window = host.View;
        Pump(window, () => true);
        return window;
    }

    /// <summary>Runs the window's timer and the dispatcher until a condition holds.</summary>
    private static void Pump(MainView window, Func<bool> done, int milliseconds = 30000)
    {
        var clock = Stopwatch.StartNew();
        do
        {
            Dispatcher.UIThread.RunJobs();
            window.Tick();
            Dispatcher.UIThread.RunJobs();
            if (done()) return;
            Thread.Sleep(10);
        }
        while (clock.ElapsedMilliseconds < milliseconds);
        throw new TimeoutException("The window did not get there. Console:\n" + window.Console.ScreenText() +
            "\nMessages:\n" + string.Join("\n", window.Messages.Select(m => m.Text)));
    }

    private static void Screenshot(MainView window, string name)
    {
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        var frame = window.CaptureRenderedFrame();
        frame?.Save(Path.Combine(ScreenshotFolder, name + ".png"));
    }

    /// <summary>
    /// The hello applet in a folder of its own, with copies of the System units and the Interface
    /// files they use (as the repository lays them out), so the IDE can open and save it.
    /// </summary>
    private static string HelloOnDisk()
    {
        string root = TestPaths.TempFolder();
        void Copy(string from, string to)
        {
            Directory.CreateDirectory(to);
            foreach (string f in Directory.GetFiles(from, "*.asm")) File.Copy(f, Path.Combine(to, Path.GetFileName(f)));
        }
        Copy(Path.Combine(TestPaths.Root, "Applets", "System"), Path.Combine(root, "Applets", "System"));
        Copy(Path.Combine(TestPaths.Root, "Interface"), Path.Combine(root, "Interface"));
        string path = Path.Combine(root, "Applets", "IdeHello.asm");
        File.WriteAllText(path, TestPaths.HelloSource);
        return path;
    }

    [AvaloniaFact]
    public void RunsARomProgramOnTheV2Board()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        var window = Open(RunMode.RomProgram, TestPaths.TestData("BoardV2/CfTest.asm"));
        Assert.Equal("Hopper 6502 SBC v2, 14.7456 MHz", window.BoardModelDescription);
        Assert.Contains("(SBC v2)", window.Title);
        window.UseCardImage(card);
        Assert.Equal(32L * 1024 * 1024, new FileInfo(card).Length);
        Assert.Equal("Hopper 6502 SBC v2, 14.7456 MHz", window.BoardModelDescription);
        Assert.Equal("Console (the board's serial port, 115200 baud)", window.ConsoleHeading);
        Assert.Contains("(SBC v2)", window.Title);

        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Console.ScreenText().Contains("write and read: OK"));
        Assert.Equal("Hopper 6502 SBC v2", window.Console.RowText(0));
        Assert.Equal("Sector 0: 00 00 00 00", window.Console.RowText(2));
        Assert.Equal("64K RAM, ROM 0xE000-0xFFFF, CF card", window.BoardDescription);
        Assert.Equal(HopperSbcV2.FastClockHz, window.Session!.ClockHz);
        Assert.True(window.Session.WaitCycles > 0);
        Screenshot(window, "board-v2");
        window.StopSession();
        byte[] image = File.ReadAllBytes(card);                      // the card kept what the program wrote
        Assert.Equal(0xA5, image[512]);

        // at the bring-up clock, the program finds the card as it left it
        window.ChooseClock(8);
        Assert.Equal("Hopper 6502 SBC v2, 8 MHz, FAST fitted", window.BoardModelDescription);
        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Console.ScreenText().Contains("write and read: OK"));
        Assert.Equal(8_000_000, window.Session!.ClockHz);
        Assert.True(window.Session.FastJumper);
        window.StopSession();

        // and with the FAST jumper open (the 8 MHz wait counts)
        window.ChooseFastJumper(false);
        Assert.Equal("Hopper 6502 SBC v2, 8 MHz, FAST open", window.BoardModelDescription);
        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Console.ScreenText().Contains("write and read: OK"));
        Assert.False(window.Session!.FastJumper);
        window.StopSession();
        window.ChooseClock(10);                                      // 10 MHz always has the jumper too
        Assert.Equal("Hopper 6502 SBC v2, 10 MHz, FAST fitted", window.BoardModelDescription);
        window.ChooseClock(16);
        Assert.Equal("Hopper 6502 SBC v2, 16 MHz", window.BoardModelDescription);
        window.ChooseClock(14);                                      // 14 MHz always has the jumper
        Assert.Equal("Hopper 6502 SBC v2, 14.7456 MHz", window.BoardModelDescription);
        window.ChooseFastJumper(true);

        window.Close();
    }

    /// <summary>paint in the Screen window, drawn on with the PC's mouse.</summary>
    [AvaloniaFact]
    public void PaintDrawsWithTheMouseInTheScreenWindow()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        Hopper6502.EmulatorSession.CreateCardImage(card, sectors: 4096);
        var window = Open(RunMode.BiosApplet, Path.Combine(TestPaths.Root, "Applets", "Commands", "date.asm"));
        window.UseCardImage(card);
        window.ChooseBoard(v3: true);
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        string today = DateTime.Now.ToString("ddd MMM ", System.Globalization.CultureInfo.InvariantCulture);
        Pump(window, () => window.Console.ScreenText().Contains(today) && window.Console.AtPrompt(), 120000);
        window.Session!.FullSpeed = false;                          // the mouse is a thing of real time
        int driver = window.Session.MouseProgram;
        var screen = window.OpenScreen();
        screen.Refresh();
        var host = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(screen)!;
        window.Session.Send("paint a.pic\r");
        Pump(window, () => window.Session.MouseProgram != driver, 60000);

        // the picture is 640 x 480 dots in the middle of the window
        Avalonia.Point At(int column, int row) => screen.TranslatePoint(
            new Avalonia.Point(Math.Floor((screen.Bounds.Width - 640) / 2) + column * 8 + 4, Math.Floor((screen.Bounds.Height - 480) / 2) + row * 8 + 4), host)!.Value;
        void Sent() => Pump(window, () => { screen.Refresh(); return window.Session.Keyboard!.Pending == 0; }, 60000);
        void Drag(int column, int row, int toColumn, int toRow)
        {
            host.MouseMove(At(column, row), RawInputModifiers.None);
            host.MouseDown(At(column, row), MouseButton.Left, RawInputModifiers.None);
            host.MouseMove(At(toColumn, toRow), RawInputModifiers.LeftMouseButton);
            host.MouseUp(At(toColumn, toRow), MouseButton.Left, RawInputModifiers.None);
            Sent();
        }
        int[] dots = new int[VideoCard.Width * VideoCard.Height];
        int Colour(int column, int row)
        {
            window.Session.RenderScreen(dots);
            return dots[(row * 8 + 4) * 640 + column * 8 + 4] & 0xFFFFFF;
        }
        Pump(window, () => Colour(0, 0) == 0xFFFFFF, 60000);
        Drag(5, 5, 20, 5);
        Drag(29, 58, 29, 58);                                       // Fill
        Drag(14, 57, 14, 57);                                       // the fourth colour, red
        Drag(40, 40, 40, 40);
        host.MouseMove(At(70, 59), RawInputModifiers.None);
        Sent();
        Pump(window, () => Colour(79, 55) == 0xDD0000, 60000);
        Assert.Equal(new[] { 0xDD0000, 0, 0, 0xDD0000 }, new[] { Colour(4, 5), Colour(5, 5), Colour(20, 5), Colour(21, 5) });
        screen.Refresh();
        host.CaptureRenderedFrame()!.Save(Path.Combine(ScreenshotFolder, "paint.png"));
        screen.Close();
        window.StopSession();
        window.Close();
    }

    /// <summary>A music folder's tunes on the card, and jukebox in the Screen window, played with the PC's mouse.</summary>
    [AvaloniaFact]
    public void JukeboxPlaysTheMusicFolderInTheScreenWindow()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        Hopper6502.EmulatorSession.CreateCardImage(card, sectors: 4096);
        string music = TestPaths.TempFolder();
        byte[] tune = File.ReadAllBytes(Path.Combine(TestPaths.Root, "Applets", "Sound", "mountain.snd"));
        Directory.CreateDirectory(Path.Combine(music, "Classical"));
        string file = Path.Combine(music, "Classical", "Mountain.r16");
        File.WriteAllBytes(file, tune);
        var window = Open(RunMode.BiosApplet, Path.Combine(TestPaths.Root, "Applets", "Commands", "date.asm"));
        window.UseCardImage(card);
        window.ChooseBoard(v3: true);
        window.UseMusicFolder(TestPaths.TempFolder());
        Assert.Contains(window.Messages, m => m.Text.StartsWith("There are no sound files in", StringComparison.Ordinal));
        window.UseMusicFolder(music);
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        Assert.Contains(window.Messages, m => m.Text == $"The emulated card has the 1 tune of {music} in /usr/lib/music: 1 put there now.");
        string today = DateTime.Now.ToString("ddd MMM ", System.Globalization.CultureInfo.InvariantCulture);
        Pump(window, () => window.Console.ScreenText().Contains(today) && window.Console.AtPrompt(), 120000);
        window.Session!.Send("cd /usr/lib/music\r");
        Pump(window, () => window.Console.ScreenText().Contains("/usr/lib/music $"), 60000);
        window.Session.FullSpeed = false;                           // the mouse is a thing of real time
        int driver = window.Session.MouseProgram;
        var screen = window.OpenScreen();
        screen.Refresh();
        var host = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(screen)!;
        window.Session.Send("jukebox\r");
        Pump(window, () => window.Session.MouseProgram != driver, 60000);
        int[] dots = new int[VideoCard.Width * VideoCard.Height];
        int Colour(int x, int y)
        {
            window.Session.RenderScreen(dots);
            return dots[y * 640 + x] & 0xFFFFFF;
        }
        void Click(int column, int row)
        {
            var at = screen.TranslatePoint(new Avalonia.Point(Math.Floor((screen.Bounds.Width - 640) / 2) + column * 8 + 4, Math.Floor((screen.Bounds.Height - 480) / 2) + row * 16 + 8), host)!.Value;
            host.MouseMove(at, RawInputModifiers.None);
            host.MouseDown(at, MouseButton.Left, RawInputModifiers.None);
            host.MouseUp(at, MouseButton.Left, RawInputModifiers.None);
            Pump(window, () => { screen.Refresh(); return window.Session.Keyboard!.Pending == 0; }, 60000);
        }
        int bar = 0;
        Pump(window, () => (bar = Colour(600, 5 * 16 + 1)) != 0, 60000);    // the way up, then the folder chosen: its bar
        Click(6, 5);
        Pump(window, () => Colour(600, 5 * 16 + 1) == bar && Colour(5 * 8 + 3, 5 * 16 + 7) != 0, 60000);
        Thread.Sleep(500);
        Click(30, 5);                                               // the tune, chosen as the folder opened
        Pump(window, () => Colour(3 * 8 + 2, 19 * 16 + 8) != 0 && Colour(30 * 8, 26 * 16 + 4) != 0, 60000);   // its meters and keyboard
        Thread.Sleep(3000);
        screen.Refresh();
        host.CaptureRenderedFrame()!.Save(Path.Combine(ScreenshotFolder, "jukebox.png"));
        screen.Close();
        window.StopSession();
        window.Close();
        Assert.Equal(tune, new BoardFileSystem(File.ReadAllBytes(card)).Read("usr/lib/music/classical/mountain"));
        Assert.Equal(tune, File.ReadAllBytes(file));                // as it was
        Assert.Single(Directory.GetFiles(music, "*", SearchOption.AllDirectories));
    }

    /// <summary>The BIOS started as a ROM program has the music folder's tunes too.</summary>
    [AvaloniaFact]
    public void TheBiosAsARomProgramHasTheMusicFolder()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        Hopper6502.EmulatorSession.CreateCardImage(card, sectors: 4096);
        string music = MusicFolderTests.Folder();
        var window = Open(RunMode.RomProgram, TestPaths.Bios);
        window.UseCardImage(card);
        window.UseMusicFolder(music);
        string Started()
        {
            Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
            string said = string.Join("\n", window.Messages.Select(m => m.Text));
            window.StopSession();
            return said;
        }
        Assert.Contains("which has no file system: type format", Started());
        byte[] image = File.ReadAllBytes(card);
        new CardWriter(image).Format();
        File.WriteAllBytes(card, image);
        Assert.Contains($"The emulated card has the 4 tunes of {music} in /usr/lib/music: 4 put there now.", Started());
        var fs = new BoardFileSystem(File.ReadAllBytes(card));
        Assert.All(MusicFolder.Find(music, new()), t => Assert.Equal(t.Data, fs.Read(t.Path[1..])));
        Assert.Contains($"The emulated card has the 4 tunes of {music} in /usr/lib/music: all were there already.", Started());
        window.Close();
    }

    [AvaloniaFact]
    public void RunsDateOnTheV3BoardWithTheClockCard()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        Hopper6502.EmulatorSession.CreateCardImage(card, sectors: 4096);         // blank: the IDE fills /bin
        var window = Open(RunMode.BiosApplet, Path.Combine(TestPaths.Root, "Applets", "Commands", "date.asm"));
        window.UseCardImage(card);
        window.ChooseBoard(v3: true);
        string today = DateTime.Now.ToString("ddd MMM ", System.Globalization.CultureInfo.InvariantCulture);
        Assert.Equal("Hopper 6502 SBC v3, 14.7456 MHz", window.BoardModelDescription);
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Console.ScreenText().Contains(today) && window.Console.AtPrompt(), 120000);
        Assert.Equal("64K RAM, ROM 0xE000-0xFFFF, CF card, clock, sound, video, keyboard and GPIO cards", window.BoardDescription);
        Screenshot(window, "board-v3");

        // View -> Screen: the console on the video card, which the BIOS found
        var screen = window.OpenScreen();
        screen.Refresh();
        var screenHost = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(screen)!;
        foreach (var key in new[] { PhysicalKey.V, PhysicalKey.E, PhysicalKey.R, PhysicalKey.F7, PhysicalKey.Enter })     // its keys are the keyboard card's, F7 too
        {
            screenHost.KeyPressQwerty(key, RawInputModifiers.None);
            screenHost.KeyReleaseQwerty(key, RawInputModifiers.None);
        }
        Pump(window, () => window.Console.ScreenText().Contains("BIOS 1.16"), 60000);
        screen.Refresh();
        var frame = screenHost.CaptureRenderedFrame()!;
        frame.Save(Path.Combine(ScreenshotFolder, "screen-v3.png"));
        screen.Close();

        // View -> Pins: a lamp for an output, a switch to click for an input
        var pins = window.OpenPins();
        var pinsHost = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(pins)!;
        pinsHost.CaptureRenderedFrame();                    // laid out
        void Click(int line)
        {
            pinsHost.MouseDown(pins.CentreOf(line), MouseButton.Left);
            pinsHost.MouseUp(pins.CentreOf(line), MouseButton.Left);
        }
        Click(13);
        Assert.Equal(new PinsState(0x2000, 0), window.Session!.Pins);
        window.Session.Send("chase\r");
        Pump(window, () => window.Session.Pins!.Value.Direction == 0xFFFF && window.Session.Pins!.Value.Lines > 0x0010, 60000);
        pins.Refresh();
        Click(13);                                          // an output: a click does nothing
        pinsHost.CaptureRenderedFrame()!.Save(Path.Combine(ScreenshotFolder, "pins-v3-outputs.png"));
        window.Session.Send(" ");
        Pump(window, () => window.Session.Pins!.Value.Direction == 0, 60000);
        pins.Refresh();
        Assert.Equal(0x2000, window.Session.Pins!.Value.Lines);
        pinsHost.CaptureRenderedFrame()!.Save(Path.Combine(ScreenshotFolder, "pins-v3-inputs.png"));
        pins.Close();
        window.ChooseBoard(v3: false);
        Assert.Contains(window.Messages, m => m.Text == "The board takes effect the next time the program starts.");
        Assert.Equal("Hopper 6502 SBC v3, 14.7456 MHz", window.BoardModelDescription);   // what runs now
        window.StopSession();
        Assert.Equal("Hopper 6502 SBC v2, 14.7456 MHz", window.BoardModelDescription);
        window.Close();
    }

    [AvaloniaFact]
    public void RunsAnAppletOnTheV2BoardAndCopiesFilesToItsCard()
    {
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        Hopper6502.EmulatorSession.CreateCardImage(card, sectors: 4096);    // a small, blank card: quick to format
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        window.UseCardImage(card);
        Assert.DoesNotContain(window.Messages, m => m.Level != MessageLevel.Info);

        // the BIOS built for v2 boots on the blank card, which the IDE gave a file system with /bin
        // filled; the applet is uploaded with hex and runs
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Console.ScreenText().Contains("Hello from the IDE!") && window.Console.AtPrompt(), 120000);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("The emulated CompactFlash card was blank: it now has a file system, with cat, chase, cmp, cp, date, df, diskerr, du, echo, gpiotest, grep, head, join, ls", StringComparison.Ordinal));
        Assert.False(window.Uploader!.FormatFirst);
        Assert.Equal(UploadStage.Running, window.Uploader?.Stage);
        Assert.Equal("64K RAM, ROM 0xE000-0xFFFF, CF card", window.BoardDescription);
        Assert.Equal(HopperSbcV2.FastClockHz, window.Session!.ClockHz);
        Screenshot(window, "applet-v2");

        // Tools -> Copy File to Board puts a file on the card; Board Files lists it and reads it back
        string source = Path.Combine(TestPaths.TempFolder(), "hello.c");
        File.WriteAllText(source, "void main() { putc('A'); }\n");
        Assert.True(window.CopyFileToBoard(source));
        Pump(window, () => window.Messages.Any(m => m.Text.StartsWith("Copied hello.c", StringComparison.Ordinal)), 60000);
        var files = window.OpenBoardFiles();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains(files.Lines, l => l.StartsWith("hello.c", StringComparison.Ordinal) && l.Contains("27 bytes"));
        Assert.Contains(files.Lines, l => l.StartsWith("idehello", StringComparison.Ordinal) && l.EndsWith("program", StringComparison.Ordinal));
        Assert.Contains(files.Lines, l => l.StartsWith("bin/ls ", StringComparison.Ordinal) && l.EndsWith("program", StringComparison.Ordinal));
        Assert.Contains("bytes free", files.Summary);
        Assert.Equal(File.ReadAllBytes(source), files.ReadFile("hello.c"));
        files.Close();

        // Tools -> Install /bin puts every program there again (receive with hex, the rest packed through it), replacing the copies
        Pump(window, () => window.Console.AtPrompt());
        Assert.True(window.InstallBin());
        Pump(window, () => window.Messages.Any(m => m.Text.StartsWith("Installed 56 files in /bin", StringComparison.Ordinal)
            || m.Level == MessageLevel.Error), 150000);
        Assert.DoesNotContain(window.Messages, m => m.Level == MessageLevel.Error);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Installing 50 programs in /bin: receive with the BIOS hex command", StringComparison.Ordinal));
        Assert.Contains("saved /bin/edit", window.Console.ScreenText());
        Pump(window, () => window.Console.AtPrompt());
        window.Session!.Send("ls /bin\r");
        Pump(window, () => window.Console.ScreenText().Contains("rmdir") && window.Console.AtPrompt());

        // Tools -> Install /usr puts the samples in /usr/src/c and /usr/src/vasm with mkdir and the packed files through receive
        var samples = UsrFiles.Find();
        Assert.Contains(samples, f => f.Path == "/usr/src/c/hello.c");
        Assert.Contains(samples, f => f.Path == "/usr/src/vasm/blink.vma");
        Assert.Contains(samples, f => f.Path == "/usr/src/asm/sieve.asm");
        Assert.Contains(samples, f => f.Path == "/usr/include/system/definitions.asm");
        Assert.Contains(samples, f => f.Path == "/usr/include/interface/biosinterface");
        Assert.All(samples, f => Assert.True(f.Data.Length <= UsrFiles.MaxFileSize, f.Path));
        Assert.Contains(samples, f => f.Path == "/usr/include/system/screenbuffer");
        Assert.True(window.InstallUsr());
        Assert.DoesNotContain(window.Messages, m => m.Text.StartsWith("Left out of /usr", StringComparison.Ordinal));
        Pump(window, () => window.Messages.Any(m => m.Text.StartsWith("Installed " + samples.Count + " files in /usr", StringComparison.Ordinal)
            || m.Level == MessageLevel.Error), 240000);              // the sources and their pre-built images
        Assert.DoesNotContain(window.Messages, m => m.Level == MessageLevel.Error);
        Pump(window, () => window.Console.AtPrompt());
        window.Session!.Send("cat /usr/src/c/hello.c\r");
        string helloSource = File.ReadAllText(Path.Combine(TestPaths.Root, "Applets", "C", "Samples", "hello.c")).Replace("\r", "");
        string firstLine = helloSource.Split('\n')[0];
        Pump(window, () => window.Console.ScreenText().Contains(firstLine) && window.Console.AtPrompt());

        // asm on the board assembles a benchmark from /usr/src/asm with the units in /usr/include
        window.Session!.Send("asm /usr/src/asm/fibo.asm\r");
        Pump(window, () => window.Console.ScreenText().Contains("/usr/src/asm/fibo:") && window.Console.AtPrompt(), 120000);
        window.Session!.Send("/usr/src/asm/fibo\r");
        Pump(window, () => window.Console.ScreenText().Contains("Fibo (16) = 987") && window.Console.AtPrompt(), 120000);

        // stopped, Board Files reads the card image file
        window.StopSession();
        files = window.OpenBoardFiles();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains(files.Lines, l => l.StartsWith("hello.c", StringComparison.Ordinal));
        Assert.Equal(File.ReadAllBytes(source), files.ReadFile("hello.c"));
        files.Close();

        // a ROM program must sit in the 8K ROM at 0xE000
        string folder = TestPaths.TempFolder();
        string rom = Path.Combine(folder, "Low.asm");
        File.WriteAllText(rom, "program Low\n{\n    #define CPU_65C02\n    Hopper()\n    {\n        NOP\n    }\n}\n");
        var low = Open(RunMode.RomProgram, rom);
        Assert.False(low.Start(debugging: false));
        Assert.Contains(low.Messages, m => m.Level == MessageLevel.Error && m.Text.Contains("build it with #define ROM_8K"));
        low.Close();
        window.Close();
    }

    [AvaloniaFact]
    public void TheRealBoardConsoleOpens()
    {
        var panel = new RealBoardPanel();
        var window = new Avalonia.Controls.Window { Content = panel };
        window.Show();
        panel.Open();
        Assert.False(panel.Connected);
        panel.Shut();
        window.Close();
    }

    [AvaloniaFact]
    public void CommandKeysWorkWhereverTheFocusIs()
    {
        string edit = Path.Combine(TestPaths.Root, "Applets", "Editor", "edit.asm");
        var window = Open(RunMode.BiosApplet, edit);
        var host = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(window)!;
        Assert.Null(window.LastBuild);

        // nothing in the main window has the focus (a click on a tab's header or a panel): F7 builds
        host.FocusManager!.ClearFocus();
        host.KeyPressQwerty(PhysicalKey.F7, RawInputModifiers.None);
        Pump(window, () => window.LastBuild != null, 60000);
        var first = window.LastBuild;

        // the focus in another of the IDE's windows: F7 still builds the active tab
        var reference = window.OpenQuickReference("")!;
        Dispatcher.UIThread.RunJobs();
        var other = (Avalonia.Controls.Window)Avalonia.Controls.TopLevel.GetTopLevel(reference)!;
        Assert.NotSame(host, other);
        other.Activate();
        Dispatcher.UIThread.RunJobs();
        other.KeyPressQwerty(PhysicalKey.F7, RawInputModifiers.None);
        Pump(window, () => window.LastBuild != null && !ReferenceEquals(window.LastBuild, first), 60000);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Built edit.asm", StringComparison.Ordinal));
        window.Close();
    }

    [AvaloniaFact]
    public void OpensAndBuildsAnApplet()
    {
        string edit = Path.Combine(TestPaths.Root, "Applets", "Editor", "edit.asm");
        var window = Open(RunMode.BiosApplet, edit);
        Assert.Equal(edit, Assert.Single(window.OpenPaths));
        Assert.Contains("edit.asm", window.Title);
        var result = window.Build();
        Assert.NotNull(result);
        Assert.True(result!.IsApplet);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Built edit.asm: BIOS applet", StringComparison.Ordinal));
        Screenshot(window, "editor");
        window.Close();
    }

    [AvaloniaFact]
    public void BuildErrorsAreListedWithTheirPlace()
    {
        string folder = TestPaths.TempFolder();
        string path = Path.Combine(folder, "Broken.asm");
        File.WriteAllText(path, "program Broken\n{\n    #define ROM_8K\n    Hopper()\n    {\n        LDA #1\n        FOO\n    }\n}\n");
        var window = Open(RunMode.RomProgram, path);
        Assert.Null(window.Build());
        Dispatcher.UIThread.RunJobs();
        var error = window.Messages.First(m => m.Level == MessageLevel.Error && m.Path != null);
        Assert.Equal(path, error.Path);
        Assert.Equal(7, error.Line);
        Assert.Equal(7, window.ActiveEditor!.TextArea.Caret.Line);
        window.Close();
    }

    [AvaloniaFact]
    public void RunsTheBiosAsARomProgram()
    {
        var window = Open(RunMode.RomProgram, TestPaths.Bios);
        Assert.True(window.Start(debugging: false));
        Assert.Equal(MainView.DebugMode.RunningFree, window.Mode);
        Pump(window, () => window.Console.ScreenText().EndsWith("$", StringComparison.Ordinal));
        Assert.Equal("system ready 1.16", window.Console.RowText(0));
        Assert.Equal("64K RAM, ROM 0xE000-0xFFFF, CF card", window.BoardDescription);
        int free = int.Parse(System.Text.RegularExpressions.Regex.Match(window.Console.RowText(1), @"\d+").Value);
        Assert.True(free > 40000, window.Console.RowText(1));

        // type at the console
        window.Session!.Send("mem\r");
        Pump(window, () => window.Console.ScreenText().Split('\n').Count(l => l.Contains(" $")) == 2);
        Screenshot(window, "bios-rom");

        // Tools -> Copy File to Board, at the BIOS prompt (and refused with a command half typed)
        string source = Path.Combine(TestPaths.TempFolder(), "hello.c");
        File.WriteAllText(source, "void main() { putc('A'); }\n");
        window.Session!.Send("me");
        Pump(window, () => window.Console.ScreenText().EndsWith("$ me", StringComparison.Ordinal));
        Assert.False(window.CopyFileToBoard(source));
        Assert.Contains(window.Messages, m => m.Text.StartsWith("The board is not at the BIOS prompt", StringComparison.Ordinal));
        window.Session!.Send("\b\b");
        Pump(window, () => window.Console.AtPrompt());
        Assert.True(window.CopyFileToBoard(source));
        Pump(window, () => window.Messages.Any(m => m.Text.StartsWith("Copied hello.c", StringComparison.Ordinal)), 60000);
        Pump(window, () => window.Console.AtPrompt());
        Assert.Contains(new BoardFileSystem(window.Session!.CardSnapshot()).Files, f => f.Name == "hello.c");

        // a program's .hex is installed with the BIOS hex command, even when its HEX text is
        // bigger than a file can be (CC2.hex is about 50,000 bytes; cc2 about 18,000)
        var cc = Hopper6502.Asm.Assembler.Assemble(Path.Combine(TestPaths.Root, "Applets", "C", "CC2.asm"));
        Assert.True(cc.Success);
        string ccHex = Path.Combine(TestPaths.TempFolder(), "CC2.hex");
        File.WriteAllText(ccHex, cc.ToIntelHex());
        Assert.True(new FileInfo(ccHex).Length > 0x7FFF);
        Assert.True(window.CopyFileToBoard(ccHex));
        Pump(window, () => window.Messages.Any(m => m.Text.StartsWith("Copied CC2.hex", StringComparison.Ordinal)
            || m.Text.Contains("failed", StringComparison.Ordinal)), 120000);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Copied CC2.hex to the board as the program cc2", StringComparison.Ordinal));
        Pump(window, () => window.Console.AtPrompt());
        Assert.Contains(new BoardFileSystem(window.Session!.CardSnapshot()).Files, f => f.Name == "cc2" && f.IsExecutable);
        window.StopSession();
        Assert.Equal(MainView.DebugMode.Design, window.Mode);
        window.Close();
    }

    [AvaloniaFact]
    public void DebugsAnAppletOnTheBios()
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        window.ToggleBreakpointForTest(hello, TestPaths.HelloCallLine);
        Assert.Equal("Messages", window.BottomTab);
        Assert.True(window.Start(debugging: true), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(TestPaths.HelloCallLine, window.CurrentLine?.Line);
        Assert.Equal("Machine", window.BottomTab);          // the debugger stopped: its panes come forward
        Assert.Equal(UploadStage.Running, window.Uploader?.Stage);
        // the default BIOS is the repository's
        Assert.Equal(TestPaths.Bios, RomImage.FindDefaultBios());
        Assert.Equal("64K RAM, ROM 0xE000-0xFFFF, CF card", window.BoardDescription);
        Assert.Contains("system ready 1.16", window.Console.ScreenText());
        Screenshot(window, "debugging");

        window.StepForTest(StepKind.Over);
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(TestPaths.HelloLdxLine, window.CurrentLine?.Line);
        // paused, the v2 UART has not finished sending the last character (it paces output at 115200 baud)
        Pump(window, () => window.Console.ScreenText().Contains("Hello from the IDE"));

        window.ContinueForTest();
        Pump(window, () => window.Console.AtPrompt()
            && window.Console.ScreenText().Contains("Hello from the IDE!") && window.Mode == MainView.DebugMode.Debugging);
        window.StopSession();
        Assert.Equal("Machine", window.BottomTab);
        Assert.NotNull(window.Build());                       // a build brings Messages back
        Assert.Equal("Messages", window.BottomTab);
        window.Close();
    }

    [AvaloniaFact]
    public void BreakpointsFollowEditsAndFilesSavedElsewhereReload()
    {
        string folder = TestPaths.TempFolder();
        string path = Path.Combine(folder, "Tiny.asm");
        string text = "program Tiny\n{\n    #define ROM_8K\n    Hopper()\n    {\n        LDA #1\n        STA 0x10\n    }\n}\n";
        File.WriteAllText(path, text);
        var window = Open(RunMode.RomProgram, path);
        window.ToggleBreakpointForTest(path, 7);
        Assert.Equal(new[] { 7 }, SavedSettings.Current.Breakpoints[path]);

        // two lines typed above it: it moves down with its line
        window.ActiveEditor!.Document.Insert(0, "// one\n// two\n");
        Assert.Equal(new[] { 9 }, SavedSettings.Current.Breakpoints[path]);
        window.ActiveEditor.Undo();
        Assert.Equal(new[] { 7 }, SavedSettings.Current.Breakpoints[path]);

        // another editor saves the file: the IDE takes the new text, and the breakpoint keeps its line
        string changed = text.Replace("LDA #1", "LDA #2");
        File.WriteAllText(path, changed);
        Pump(window, () => window.ActiveEditor.Text == changed, 10000);
        Assert.Equal(new[] { 7 }, SavedSettings.Current.Breakpoints[path]);
        Assert.Contains(window.Messages, m => m.Text.Contains("reloaded"));
        window.Close();
    }

    [AvaloniaFact]
    public void TheListingLinksToTheSource()
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        window.ListingForTest();
        Dispatcher.UIThread.RunJobs();
        string listing = window.ListingText!;
        Assert.Contains("IdeHello.Hopper()", listing);
        var lines = listing.Split('\n');
        int store = Array.FindIndex(lines, l => l.Contains("STA ZP.STRH", StringComparison.Ordinal)) + 1;
        Assert.True(store > 0, listing);
        window.GoToListingSource(store);
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(17, window.ActiveEditor!.TextArea.Caret.Line);   // STA ZP.STRH in IdeHello.asm
        Assert.Equal(hello, window.OpenPaths.Single(p => p != null));
        window.Close();
    }

    [AvaloniaTheory]
    [InlineData(false)]
    [InlineData(true)]
    public void TheListingTabComesBackAfterADoubleClickToTheSource(bool unit)
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        try
        {
            window.ListingForTest();
            Pump(window, () => true);
            var editor = window.ActiveEditor!;
            var lines = window.ListingText!.Split('\n');
            int store = Array.FindIndex(lines, l => l.Contains("STA ZP.STRH", StringComparison.Ordinal));
            if (unit) store = Array.FindIndex(lines, l => l.Contains("SysCall.PrintString", StringComparison.Ordinal));
            editor.ScrollToLine(store + 1);
            Pump(window, () => true);
            var view = editor.TextArea.TextView;
            window.UpdateLayout();
            view.EnsureVisualLines();
            var visual = view.GetVisualLine(store + 1)!;
            double y = visual.VisualTop - view.VerticalOffset + 5;
            Point at = view.TranslatePoint(new Point(40, y), window)!.Value;
            window.HostWindow().MouseDown(at, MouseButton.Left);
            window.HostWindow().MouseUp(at, MouseButton.Left);
            window.HostWindow().MouseDown(at, MouseButton.Left);
            window.HostWindow().MouseUp(at, MouseButton.Left);
            Pump(window, () => true);
            if (!unit) Assert.Equal(17, window.ActiveEditor!.TextArea.Caret.Line);   // went to the source
            else Assert.NotEqual(hello, window.ActiveDocument!.Path);              // went to the unit
            Assert.True(editor.TextArea.Selection.IsEmpty);                         // hidden, it holds no selection
            var tab = window.ListingTabForTest!;
            Point header = tab.TranslatePoint(new Point(20, tab.Bounds.Height / 2), window)!.Value;
            window.HostWindow().MouseMove(header);
            window.HostWindow().MouseDown(header, MouseButton.Left);
            window.HostWindow().MouseUp(header, MouseButton.Left);
            Pump(window, () => true);
            window.HostWindow().MouseMove(at);
            window.HostWindow().MouseDown(at, MouseButton.Left);
            window.HostWindow().MouseMove(new Point(at.X + 30, at.Y + 20));
            window.HostWindow().MouseUp(new Point(at.X + 30, at.Y + 20), MouseButton.Left);
            Pump(window, () => true);
            Screenshot(window, "listing-again");
            Assert.Same(editor, window.ActiveEditor);

            // its close cross closes it; View → Listing brings it back
            var cross = ((Avalonia.Controls.StackPanel)tab.Header!).Children.OfType<Avalonia.Controls.Button>().Single();
            Point x = cross.TranslatePoint(new Point(cross.Bounds.Width / 2, cross.Bounds.Height / 2), window)!.Value;
            window.HostWindow().MouseDown(x, MouseButton.Left);
            window.HostWindow().MouseUp(x, MouseButton.Left);
            Pump(window, () => true);
            Assert.Null(window.ListingTabForTest);
            window.ListingForTest();
            Pump(window, () => true);
            Assert.NotNull(window.ListingTabForTest);
            Assert.Contains("IdeHello.Hopper()", window.ListingText);
        }
        finally
        {
            window.Close();
        }
    }

    [AvaloniaFact]
    public void ProfilesTheNrlBenchmark()
    {
        var window = Open(RunMode.BiosApplet, Path.Combine(TestPaths.Root, "Benchmarks", "NRL.asm"));
        window.SetProfiling(true);
        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Console.ScreenText().Contains("500500"), 120000);
        var profile = window.ProfileWindowForTest!;
        profile.Refresh();
        Dispatcher.UIThread.RunJobs();
        var rows = profile.Shown;
        Assert.Contains(rows, r => r.Method.StartsWith("NRLBenchmark.", StringComparison.Ordinal));
        Assert.Contains(rows, r => r.Method.StartsWith("BIOS.", StringComparison.Ordinal) || r.Method.StartsWith("Long.", StringComparison.Ordinal));
        Assert.True(rows[0].Cycles >= rows[^1].Cycles);
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        profile.CaptureRenderedFrame()?.Save(Path.Combine(ScreenshotFolder, "profile-nrl.png"));
        window.SetProfiling(false);
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void NewAppletAndNewRomProgramRunWithF5()
    {
        var window = Open(RunMode.RomProgram);
        string folder = TestPaths.TempFolder();
        string? applet = window.CreateProgram(folder, "Greeter", applet: true);
        Assert.NotNull(applet);
        Assert.Equal(RunMode.BiosApplet, SavedSettings.Current.RunMode);
        Assert.Contains(applet, window.OpenPaths);
        Assert.True(window.Start(debugging: true));
        Pump(window, () => window.Console.ScreenText().Contains("Hello from Greeter!"), 60000);
        window.StopSession();

        string? rom = window.CreateProgram(folder, "HelloRom", applet: false);
        Assert.Equal(RunMode.RomProgram, SavedSettings.Current.RunMode);
        Assert.True(window.Start(debugging: true));
        Pump(window, () => window.Console.ScreenText().Contains("Hello from HelloRom!") && window.Mode == MainView.DebugMode.Paused);
        Assert.Contains(window.Messages, m => m.Text.Contains("STP"));
        Assert.Null(window.CreateProgram(folder, "HelloRom", applet: false));   // there already
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void TheIconIsOnTheWindowsAndTheSplash()
    {
        var splash = new HostWindow(new SplashView { IsAbout = true });
        splash.Show();
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        Assert.NotNull(splash.Icon);
        splash.CaptureRenderedFrame()?.Save(Path.Combine(ScreenshotFolder, "about.png"));
        splash.Close();
        var window = Open(RunMode.BiosApplet);
        Assert.NotNull(window.HostWindow().Icon);
        window.Close();
    }

    [AvaloniaFact]
    public void F1OpensTheQuickReferenceAtTheWord()
    {
        var window = Open(RunMode.BiosApplet);
        var reference = window.OpenQuickReference("PrintString");
        Assert.NotNull(reference);
        Assert.True(reference!.ShownBlock >= 0);
        reference.Close();
        window.Close();
    }

    [AvaloniaFact]
    public void CtrlWheelOverTheEditorChangesTheFontSize()
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        try
        {
            var editor = window.ActiveDocument!.Editor;
            Assert.Equal(13, editor.FontSize);
            Point middle = editor.TranslatePoint(new Point(editor.Bounds.Width / 2, editor.Bounds.Height / 2), window)!.Value;
            window.HostWindow().MouseWheel(middle, new Vector(0, 1), RawInputModifiers.Control);
            window.HostWindow().MouseWheel(middle, new Vector(0, 1), RawInputModifiers.Control);
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(15, editor.FontSize);
            Assert.Equal(15, SavedSettings.Current.EditorFontSize);
            window.HostWindow().MouseWheel(middle, new Vector(0, -1), RawInputModifiers.Control);
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(14, editor.FontSize);
            window.HostWindow().MouseWheel(middle, new Vector(0, -1), RawInputModifiers.None);     // no Ctrl: scrolls, size stays
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(14, editor.FontSize);
            window.SetEditorFontSize(100);
            Assert.Equal(AppSettings.MaxEditorFontSize, editor.FontSize);
        }
        finally
        {
            window.Close();
        }
    }

    [AvaloniaFact]
    public void TheRealBoardConsoleTakesTheConsoleAreaAndTheEmulatorWaits()
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        try
        {
            window.ShowRealBoard(true);
            Assert.StartsWith("Real board", window.ConsoleHeading);
            Assert.False(window.MemoryPaneEnabled);                   // the emulator's panes are greyed
            Assert.False(window.StartEnabled);                        // and Debug's run commands are off
            Screenshot(window, "real-board");
            Assert.False(window.Start(debugging: false));             // F5 is refused too
            window.ShowRealBoard(false);
            Assert.StartsWith("Console", window.ConsoleHeading);
            Assert.True(window.MemoryPaneEnabled);
            Assert.True(window.StartEnabled);
            Assert.True(window.Start(debugging: false));
            window.ShowRealBoard(true);                               // refused while emulating
            Assert.StartsWith("Console", window.ConsoleHeading);
        }
        finally
        {
            window.StopSession();
            window.Close();
        }
    }

    [AvaloniaFact]
    public void DarkMode()
    {
        string hello = HelloOnDisk();
        var window = Open(RunMode.BiosApplet, hello);
        try
        {
            window.SetDarkMode(true);
            window.ToggleBreakpointForTest(hello, TestPaths.HelloDexLine);
            Assert.True(window.Start(debugging: true));
            Pump(window, () => window.Mode == MainView.DebugMode.Paused);
            Assert.Equal(TestPaths.HelloDexLine, window.CurrentLine?.Line);
            Screenshot(window, "dark");
        }
        finally
        {
            window.SetDarkMode(false);
            window.StopSession();
            window.Close();
        }
    }

    [AvaloniaFact]
    public void TheEditAppletDrawsInTheConsole()
    {
        var window = Open(RunMode.BiosApplet, Path.Combine(TestPaths.Root, "Applets", "Editor", "edit.asm"));
        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Uploader?.Stage == UploadStage.Running, 60000);
        var clock = Stopwatch.StartNew();
        Pump(window, () => clock.ElapsedMilliseconds > 1500);
        string screen = window.Console.ScreenText();
        Assert.DoesNotContain("not found", screen, StringComparison.OrdinalIgnoreCase);
        Screenshot(window, "edit-applet");
        window.StopSession();
        window.Close();
    }
}
