using System.Diagnostics;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

/// <summary>
/// A serial link to an emulated board, as a USB serial port is to a real one: what the IDE writes
/// is typed at the board, what the board sends comes back on a thread of its own.
/// </summary>
internal sealed class EmulatedBoardLink : ISerialLink
{
    private readonly EmulatorSession board;
    private readonly Thread reader;
    private volatile bool open = true;

    public EmulatedBoardLink(EmulatorSession board)
    {
        this.board = board;
        reader = new Thread(() =>
        {
            while (open)
            {
                var bytes = board.TakeOutput();
                if (bytes.Count > 0) Received?.Invoke(bytes.ToArray());
                Thread.Sleep(2);
            }
        }) { IsBackground = true };
        reader.Start();
    }

    public string PortName => "EMULATED";
    public event Action<byte[]>? Received;
    public bool IsOpen => open;
    public void Write(byte[] bytes) => board.Send(bytes);

    public void Dispose()
    {
        open = false;
        reader.Join();
    }
}

/// <summary>
/// A Hopper program sent to the board and run there, and debugged there, through the Real Board
/// Console: the board here is an emulated v2 board with the repository's BIOS and a blank card,
/// behind <see cref="EmulatedBoardLink"/>, so the IDE does exactly what it does over Web Serial.
/// </summary>
public class HopperBoardTests
{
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

    private static (MainView Window, EmulatorSession Board, EmulatedBoardLink Link) Open(string program)
    {
        SavedSettings.Detached = true;
        SavedSettings.Current = new AppSettings
        {
            Board = Hopper6502.Emu.BoardModel.V2,
            HopperMode = true,
            FullSpeed = true,
            CardPath = Path.Combine(TestPaths.TempFolder(), "CF.img"),
            FlashPath = Path.Combine(TestPaths.TempFolder(), "Flash.bin"),
        };
        var host = new MainWindow(new[] { program });
        host.Show();
        var window = host.View;

        // the "real" board: the BIOS on an emulated v2 board, a blank card formatted
        var bios = BuildService.Build(RomImage.FindDefaultBios()!, HostFiles.TryReadText);
        Assert.True(bios.Success);
        var board = new EmulatorSession(Hopper6502.Emu.BoardModel.V2, ownThread: true);
        string card = Path.Combine(TestPaths.TempFolder(), "Board.img");
        EmulatorSession.CreateCardImage(card, sectors: 4096);
        board.LoadRom(bios.Image, bios.Origin);
        board.LoadCard(card);
        board.FillCard(new List<BinProgram>());
        board.FullSpeed = true;
        var link = new EmulatedBoardLink(board);

        window.ShowRealBoard(true);
        window.RealBoardForTest.ConnectForTest(link);
        board.Reset();                                                          // only once the panel listens: the banner is not lost
        board.Run();
        Pump(window, () => window.RealBoardForTest.Terminal.Model.ScreenText().Contains("system ready"));
        link.Write(new byte[] { 0x0D });
        Pump(window, () => window.RealBoardForTest.Terminal.Model.AtPrompt());
        return (window, board, link);
    }

    private static void Pump(MainView window, Func<bool> done, int milliseconds = 120000)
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
        throw new TimeoutException($"The window did not get there (mode {window.Mode}). Board console:\n" +
            window.RealBoardForTest.Terminal.Model.ScreenText() + "\nStatus: " + window.RealBoardForTest.Status +
            "\nMessages:\n" + string.Join("\n", window.Messages.Select(m => m.Text)));
    }

    private static void Close(MainView window, EmulatorSession board, EmulatedBoardLink link)
    {
        window.StopSession();
        window.ShowRealBoard(false);
        window.Close();
        link.Dispose();
        board.Dispose();
    }

    [AvaloniaFact]
    public void CtrlF5SendsAHopperProgramToTheBoardAndRunsIt()
    {
        string path = HopperWindowTests.ProgramOnDisk("Debug", Squares);
        var (window, board, link) = Open(path);
        try
        {
            Assert.True(window.StartEnabled);                                   // Hopper mode: F5 and Ctrl+F5 work on the real board
            Assert.True(window.Start(debugging: false), string.Join("\n", window.Messages.Select(m => m.Text)));
            Pump(window, () => window.RealBoardForTest.Terminal.Model.ScreenText().Contains("done"));
            string screen = window.RealBoardForTest.Terminal.Model.ScreenText();
            Assert.Contains("hvm /debug", screen);
            Assert.Contains(screen.Split('\n'), l => l.Trim() == "9");
        }
        finally { Close(window, board, link); }
    }

    [AvaloniaFact]
    public void F5DebugsAHopperProgramOnTheBoard()
    {
        string path = HopperWindowTests.ProgramOnDisk("Debug", Squares);
        var (window, board, link) = Open(path);
        try
        {
            window.ToggleBreakpointForTest(path, 15);                           // uint b = Square(a);
            Assert.True(window.Start(debugging: true), string.Join("\n", window.Messages.Select(m => m.Text)));
            Pump(window, () => window.Mode == MainView.DebugMode.Paused);
            Assert.Equal(15, window.CurrentLine?.Line);
            Assert.Contains("Breakpoint: Debug.hs line 15 in Hopper.", window.StatusLine);
            Assert.Equal("Hopper  line 15", window.CallStackTexts.First());
            Pump(window, () => window.LocalsTexts.Count > 0 && window.MemoryTextForTest.Length > 0);
            Assert.Contains("a = 3 : uint", window.LocalsTexts);               // read from the board through hvmd
            Assert.Contains("PC", window.RegistersTextForTest);                 // the Hopper VM's registers
            Assert.StartsWith("0B00  ", window.MemoryTextForTest);              // the board's memory, through hvmd

            window.StepForTest(StepKind.Into);                                  // into Square, on the board
            Pump(window, () => window.Mode == MainView.DebugMode.Paused);
            Assert.Equal(8, window.CurrentLine?.Line);
            Assert.Equal(new[] { "Debug.Square  line 8", "Hopper  line 15" }, window.CallStackTexts);

            window.ContinueForTest();
            Pump(window, () => window.Mode == MainView.DebugMode.Design);         // the program ended: hvmd said so
            string screen = window.RealBoardForTest.Terminal.Model.ScreenText();
            Assert.Contains("hvmd /debug", screen);
            Assert.Contains("done", screen);
            Assert.DoesNotContain("stop", screen);                                // hvmd's frames are not shown
            Assert.Contains(window.Messages, m => m.Text.Contains("has ended on the board"));
        }
        finally { Close(window, board, link); }
    }

    [AvaloniaFact]
    public void ShiftF5EndsAProgramTheDebuggerHasOnTheBoard()
    {
        string path = HopperWindowTests.ProgramOnDisk("Debug", Squares);
        var (window, board, link) = Open(path);
        try
        {
            window.StepForTest(StepKind.Over);                                  // F10: stops at the first line
            Pump(window, () => window.Mode == MainView.DebugMode.Paused);
            Assert.Equal(14, window.CurrentLine?.Line);
            window.StopForTest();
            Assert.Equal(MainView.DebugMode.Design, window.Mode);
            Pump(window, () => window.RealBoardForTest.Terminal.Model.AtPrompt());   // hvmd ended it: the board's prompt
            Assert.DoesNotContain("9", window.RealBoardForTest.Terminal.Model.ScreenText().Split("hvmd /debug")[1]);
        }
        finally { Close(window, board, link); }
    }
}
