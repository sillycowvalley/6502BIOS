using System.Diagnostics;

namespace Hopper6502.IdeTests;

public class EmulatorSessionTests
{
    [Fact]
    public void TheBiosBootsToItsPrompt()
    {
        using var board = new Board();
        board.BootToPrompt();
        Assert.Equal("HOPPER BIOS", board.Terminal.RowText(0));
        Assert.StartsWith("MEMORY:", board.Terminal.RowText(1));
        Assert.Equal(">", board.Terminal.RowText(3));
    }

    [Fact]
    public void TypedCommandsAreAnswered()
    {
        using var board = new Board();
        board.BootToPrompt();
        board.Session.Send("MEM\r");
        board.RunUntil(() => board.Terminal.ScreenText().Split('\n').Count(l => l.StartsWith('>')) == 2);
        Assert.Equal("> MEM", board.Terminal.RowText(3));
        Assert.StartsWith("MEMORY:", board.Terminal.RowText(4));
    }

    [Fact]
    public void AnAppletIsUploadedToTheBlankEepromAndRun()
    {
        using var board = new Board();
        board.StartHello();
        board.RunUntil(() => board.Terminal.ScreenText().Contains("Hello from the IDE!"));
        Assert.Equal(UploadStage.Running, board.Uploader!.Stage);
        Assert.True(board.Uploader.FormatFirst);
        Assert.Contains("HEX:", board.Output.ToString());

        // the EEPROM keeps the file: save it, boot a new board with it, and list it
        string image = Path.Combine(TestPaths.TempFolder(), "EEPROM.bin");
        board.Session.SaveEeprom(image);
        using var again = new Board();
        again.Session.LoadEeprom(image);
        again.Session.Reset();
        again.BootToPrompt();
        again.Session.Send("DIR\r");
        again.RunUntil(() => again.Terminal.ScreenText().Contains("FILES,"));
        Assert.Contains("IDEHELLO.COM", again.Terminal.ScreenText());
    }

    [Fact]
    public void RunsAtTheBoardsSpeedOnItsOwnThreadAndBreaks()
    {
        using var board = new Board();
        long before = board.Session.Snapshot().Cycles;
        var clock = Stopwatch.StartNew();
        board.Session.Run();
        Thread.Sleep(400);
        Assert.True(board.Session.Running);
        board.Session.BreakAll();
        var wait = Stopwatch.StartNew();
        while (board.Session.Running && wait.ElapsedMilliseconds < 2000) Thread.Sleep(5);
        double seconds = clock.Elapsed.TotalSeconds;
        Assert.False(board.Session.Running);
        Assert.Equal(StopReason.BreakAll, board.Session.LastStop);
        long cycles = board.Session.Snapshot().Cycles - before;
        Assert.InRange(cycles, 50_000, (long)(seconds * 8_000_000 * 1.1) + 100_000); // throttled to 8 MHz
        board.Pump();
        Assert.Equal("HOPPER BIOS", board.Terminal.RowText(0));
    }

    [Fact]
    public void FullSpeedIsNotHeldTo8MHz()
    {
        using var board = new Board();
        // how fast this host runs the board flat out; too slow a host can't show the difference
        var host = Stopwatch.StartNew();
        board.Session.RunForCycles(16_000_000);
        double hostMHz = 16.0 / host.Elapsed.TotalSeconds;
        if (hostMHz < 16) return;

        board.Session.FullSpeed = true;
        long before = board.Session.Snapshot().Cycles;
        var clock = Stopwatch.StartNew();
        board.Session.Run();
        long cycles = 0;
        while (clock.ElapsedMilliseconds < 3000)
        {
            Thread.Sleep(100);
            cycles = board.Session.Snapshot().Cycles - before;
            if (cycles > clock.Elapsed.TotalSeconds * 8_000_000 * 1.5) break;
        }
        board.Session.Pause();
        Assert.True(cycles > clock.Elapsed.TotalSeconds * 8_000_000 * 1.5,
            $"{cycles:N0} cycles in {clock.Elapsed.TotalSeconds:0.00} s at full speed (the host does {hostMHz:0} MHz)");
    }

    [Fact]
    public void BreakpointsStopABackgroundRun()
    {
        using var board = new Board();
        var bios = TestPaths.BuildBios();
        ushort prompt = (ushort)bios.Symbols["BIOS.printPrompt"];
        board.Session.SetBreakpoints(new[] { prompt });
        board.Session.Run();
        var wait = Stopwatch.StartNew();
        while (board.Session.Running && wait.ElapsedMilliseconds < 5000) Thread.Sleep(5);
        Assert.Equal(StopReason.Breakpoint, board.Session.LastStop);
        Assert.Equal(prompt, board.Session.Snapshot().PC);

        // Run To stops at an address once, then the address is not a breakpoint
        board.Session.SetBreakpoints(Array.Empty<ushort>());
        ushort readLine = (ushort)bios.Symbols["BIOS.readLine"];
        board.Session.RunTo(readLine);
        wait.Restart();
        while (board.Session.Running && wait.ElapsedMilliseconds < 5000) Thread.Sleep(5);
        Assert.Equal(StopReason.RunToCursor, board.Session.LastStop);
        Assert.Equal(readLine, board.Session.Snapshot().PC);
    }

    [Fact]
    public void MemoryIsReadWithoutSideEffects()
    {
        using var board = new Board();
        board.BootToPrompt();
        var bios = TestPaths.BuildBios();
        Assert.Equal(bios.Memory[0xFFFC], board.Session.Peek(0xFFFC));
        Assert.Equal(bios.Memory[0xC000..0xC010], board.Session.ReadMemory(0xC000, 16));
        board.Session.Poke(0x2000, 0x5A);
        Assert.Equal(0x5A, board.Session.Peek(0x2000));
    }
}
