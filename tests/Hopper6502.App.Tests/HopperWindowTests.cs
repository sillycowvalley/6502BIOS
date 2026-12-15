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
        throw new TimeoutException("The window did not get there. Console:\n" + window.Console.ScreenText() +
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
}
