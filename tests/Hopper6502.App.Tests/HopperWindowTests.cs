using System.Diagnostics;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

/// <summary>Hopper programs (.hs) in the real window, headless: F7 builds them, Ctrl+F5 runs them on hvm.</summary>
public class HopperWindowTests
{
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

    /// <summary>Opens the window with fresh settings on the v2 board and a small blank card.</summary>
    private static MainView Open(params string[] files)
    {
        SavedSettings.Detached = true;
        string card = Path.Combine(TestPaths.TempFolder(), "CF.img");
        EmulatorSession.CreateCardImage(card, sectors: 4096);
        SavedSettings.Current = new AppSettings
        {
            RunMode = RunMode.BiosApplet,
            Board = Hopper6502.Emu.BoardModel.V2,
            HopperMode = true,
            FullSpeed = true,
            SaveHex = false,
            CardPath = card,
            FlashPath = Path.Combine(TestPaths.TempFolder(), "Flash.bin"),
            BiosPath = null,
        };
        var host = new MainWindow(files);
        host.Show();
        var window = host.View;
        Pump(window, () => true);
        return window;
    }

    internal static void Pump(MainView window, Func<bool> done, int milliseconds = 60000)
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
        var hd = window.HopperDebug;
        throw new TimeoutException($"The window did not get there (mode {window.Mode}, running {window.Session?.Running}, stops {window.Session?.StopCount} {window.Session?.LastStop}, pc 0x{window.Session?.Snapshot().PC:X4}, hopper line {hd?.CurrentLine?.Line} active {hd?.Active} stopped {hd?.Stopped} ended {hd?.Ended}). Console:\n" + window.Console.ScreenText() +
            "\nMessages:\n" + string.Join("\n", window.Messages.Select(m => m.Text)));
    }

    private static void Screenshot(MainView window, string name)
    {
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        window.CaptureRenderedFrame()?.Save(Path.Combine(ScreenshotFolder, name + ".png"));
    }

    /// <summary>A Hopper program in a folder of its own; its uses are found in the repository's Applets/Hopper.</summary>
    internal static string ProgramOnDisk(string name, string text)
    {
        string path = Path.Combine(TestPaths.TempFolder(), name + ".hs");
        File.WriteAllText(path, text);
        return path;
    }

    private const string Hello = """
        program Hello
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"

            Hopper()
            {
                uint total = 0;
                for (uint i = 1; i <= 10; i++)
                {
                    total = total + i;
                }
                IO.WriteLn("Hello from Hopper! " + total.ToString());
            }
        }
        """;

    [AvaloniaFact]
    public void F7BuildsAHopperProgramAndNamesItsErrors()
    {
        string good = ProgramOnDisk("Hello", Hello);
        var window = Open(good);
        Assert.Null(window.Build());                             // not an assembly: the Hopper build is apart
        Assert.NotNull(window.LastHopperBuild);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Built Hello.hs: a Hopper program, ", StringComparison.Ordinal));
        window.Close();

        string bad = ProgramOnDisk("Bad", Hello.Replace("total = total + i;", "total = total + \"x\";"));
        window = Open(bad);
        window.Build();
        Assert.Null(window.LastHopperBuild);
        var error = window.Messages.First(m => m.Level == MessageLevel.Error);
        Assert.Equal(bad, error.Path);
        Assert.Equal(11, error.Line);
        Assert.Contains(window.Messages, m => m.Text.StartsWith("Build failed: 1 error(s).", StringComparison.Ordinal));
        window.Close();
    }

    [AvaloniaFact]
    public void CtrlF5RunsAHopperProgramOnHvm()
    {
        var window = Open(ProgramOnDisk("Hello", Hello));
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Console.ScreenText().Contains("Hello from Hopper! 55") && window.Console.AtPrompt());
        Assert.Contains("hvm hello", window.Console.ScreenText());
        Assert.Contains(window.Messages, m => m.Text == "Started hvm hello.");
        Assert.DoesNotContain(window.Messages, m => m.Level == MessageLevel.Error);
        Screenshot(window, "hopper-run");
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void AFloatProgramGoesOnToHvmf()
    {
        var window = Open(ProgramOnDisk("Circle", """
            program Circle
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"

                Hopper()
                {
                    float r = 2;
                    IO.WriteLn("area " + (Float.Pi * r * r).ToString(2));
                }
            }
            """));
        Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Console.ScreenText().Contains("area 12.57") && window.Console.AtPrompt());
        Assert.Contains(window.Messages, m => m.Text.Contains("it goes on to hvmf", StringComparison.Ordinal));
        window.StopSession();
        window.Close();
    }

    private const string Squares = """
        program Debug
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"

            uint Square(uint n)
            {
                uint result = n * n;
                return result;
            }

            Hopper()
            {
                uint a = 3;
                uint b = Square(a);
                IO.WriteLn(b.ToString());
                IO.WriteLn("done");
            }
        }
        """;

    [AvaloniaFact]
    public void F5StopsAtABreakpointInHopperSourceAndSteps()
    {
        string path = ProgramOnDisk("Debug", Squares);
        var window = Open(path);
        window.ToggleBreakpointForTest(path, 15);                // uint b = Square(a);
        Assert.True(window.Start(debugging: true), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(15, window.CurrentLine?.Line);
        Assert.Equal(Path.GetFullPath(path), window.CurrentLine?.Path);
        Assert.Contains("Breakpoint: Debug.hs line 15 in Hopper.", window.StatusLine);
        Assert.Equal("Hopper  line 15", window.CallStackTexts.First());
        Screenshot(window, "hopper-breakpoint");

        window.StepForTest(StepKind.Into);                       // into Square
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(8, window.CurrentLine?.Line);
        Assert.Equal(new[] { "Debug.Square  line 8", "Hopper  line 15" }, window.CallStackTexts);
        Screenshot(window, "hopper-step-into");

        window.StepForTest(StepKind.Out);                        // out of Square: the caller's next line
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(16, window.CurrentLine?.Line);
        Assert.Single(window.CallStackTexts);

        window.StepForTest(StepKind.Over);                       // over IO.WriteLn: it prints 9
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(17, window.CurrentLine?.Line);
        Pump(window, () => window.Console.ScreenText().Split('\n').Any(l => l.Trim() == "9"));

        window.ContinueForTest();
        Pump(window, () => window.Console.ScreenText().Contains("done") && window.Console.AtPrompt());
        window.StopSession();
        window.Close();
    }

    internal const string Variables = """
        program Locals
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"

            record Point { int x; int y; }

            uint[4] totals;
            string title = "Squares";

            uint Square(uint n, string label)
            {
                uint result = n * n;
                IO.WriteLn(label);
                return result;
            }

            Hopper()
            {
                uint a = 3;
                string name = "Hopper";
                long big = 100000;
                int minus = -7;
                Point p;
                p.x = 2;
                p.y = -1;
                <string> words;
                words.Append("one");
                words.Append("two");
                <string,long> ages;
                ages["ann"] = 70000;
                variant any = minus;
                type kind = typeof(name);
                totals[1] = 9;
                bool done = false;
                char c = 'H';
                uint b = Square(a, name);
                IO.WriteLn(b.ToString());
            }
        }
        """;

    /// <summary>
    /// The Locals pane at a breakpoint in Square: its parameters and live locals by name, value and
    /// Hopper type, then the globals; Hopper()'s frame, chosen in Call Stack, shows its own (a string,
    /// a long, a negative int, a record, a list, a char, a bool); a watch shows an array's elements.
    /// The Registers pane shows the Hopper VM's.
    /// </summary>
    [AvaloniaFact]
    public void LocalsShowTheFramesVariablesAsHopperWritesThem()
    {
        string path = ProgramOnDisk("Locals", Variables);
        var window = Open(path);
        window.ToggleBreakpointForTest(path, 15);                // IO.WriteLn(label); in Square
        Assert.True(window.Start(debugging: true), string.Join("\n", window.Messages.Select(m => m.Text)));
        Pump(window, () => window.Mode == MainView.DebugMode.Paused && window.LocalsTexts.Count > 0);
        Assert.Equal(15, window.CurrentLine?.Line);
        var locals = window.LocalsTexts;
        Assert.Equal("n = 3 : uint", locals[0]);
        Assert.Equal("label = \"Hopper\" : string", locals[1]);
        Assert.Equal("result = 9 : uint", locals[2]);
        Assert.Contains("Locals.title = \"Squares\" : string", locals);
        Assert.Contains("Locals.totals = [0, 9, 0, 0] : uint[4]", locals);
        Assert.Contains("PC", window.RegistersTextForTest);
        Assert.Contains("BP", window.RegistersTextForTest);
        Screenshot(window, "hopper-locals");

        window.SelectFrame(1);                                   // Hopper(), at the call
        Pump(window, () => window.LocalsTexts.Any(l => l.StartsWith("name = ")));
        locals = window.LocalsTexts;
        Assert.Contains("a = 3 : uint", locals);
        Assert.Contains("name = \"Hopper\" : string", locals);
        Assert.Contains("big = 100000 : long", locals);
        Assert.Contains("minus = -7 : int", locals);
        Assert.Contains("p = {x = 2, y = -1} : Locals.Point", locals);
        Assert.Contains("words = <\"one\", \"two\"> : <string>", locals);
        Assert.Contains("ages = <<\"ann\", 70000>> : <string,long>", locals);
        Assert.Contains("any = -7 (int) : variant", locals);
        Assert.Contains("kind = string : type", locals);
        Assert.Contains("done = false : bool", locals);
        Assert.Contains("c = 'H' : char", locals);
        Assert.Contains("b = 0 : uint", locals);                      // live from its declaration's line (Reggie's rule): not stored yet

        window.AddWatch("totals[1]");
        Pump(window, () => window.LocalsTexts.Any(l => l.StartsWith("totals[1] = ")));
        Assert.Equal("totals[1] = [9, 0, 0] : uint[4]", window.LocalsTexts[0]);
        Screenshot(window, "hopper-locals-caller");
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void F10FromDesignStopsAtTheProgramsFirstLine()
    {
        string path = ProgramOnDisk("Debug", Squares);
        var window = Open(path);
        window.StepForTest(StepKind.Over);
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.InRange(window.CurrentLine?.Line ?? 0, 12, 14);
        window.StepForTest(StepKind.Over);
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.InRange(window.CurrentLine?.Line ?? 0, 14, 15);
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void CtrlF10RunsToTheCaretsLineInHopperSource()
    {
        string path = ProgramOnDisk("Debug", Squares);
        var window = Open(path);
        window.RunToCursorForTest(8);                            // from design: starts, stops inside Square
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(8, window.CurrentLine?.Line);
        Assert.Contains("Run to cursor: Debug.hs line 8 in Debug.Square.", window.StatusLine);
        window.RunToCursorForTest(17);                           // while paused: on to the last line
        Pump(window, () => window.Mode == MainView.DebugMode.Paused);
        Assert.Equal(17, window.CurrentLine?.Line);
        Assert.Contains(window.Console.ScreenText().Split('\n'), l => l.Trim() == "9");
        window.StopSession();
        window.Close();
    }

    [AvaloniaFact]
    public void CtrlF5IgnoresHopperBreakpoints()
    {
        string path = ProgramOnDisk("Debug", Squares);
        var window = Open(path);
        window.ToggleBreakpointForTest(path, 15);
        Assert.True(window.Start(debugging: false));
        Pump(window, () => window.Console.ScreenText().Contains("done") && window.Console.AtPrompt());
        Assert.Equal(MainView.DebugMode.RunningFree, window.Mode);
        window.StopSession();
        window.Close();
    }
}
