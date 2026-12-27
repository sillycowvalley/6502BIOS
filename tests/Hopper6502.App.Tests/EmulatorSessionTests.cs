using System.Diagnostics;

namespace Hopper6502.IdeTests;

public class EmulatorSessionTests
{
    [Fact]
    public void TheBiosBootsToItsPrompt()
    {
        using var board = new Board();
        board.BootToPrompt();
        Assert.Equal("system ready 1.16", board.Terminal.RowText(0));
        Assert.StartsWith("memory ", board.Terminal.RowText(1));
        Assert.Equal("disk not formatted", board.Terminal.RowText(2));
        Assert.Equal(" $", board.Terminal.RowText(3));                  // no folder: the disk is not formatted
        Assert.True(board.Terminal.AtPrompt());
    }

    [Fact]
    public void TypedCommandsAreAnswered()
    {
        using var board = new Board();
        board.BootToPrompt();
        board.Session.Send("mem\r");
        board.RunUntil(() => board.Terminal.ScreenText().Split('\n').Count(l => l.StartsWith(" $")) == 2);
        Assert.Equal(" $ mem", board.Terminal.RowText(3));
        Assert.StartsWith("memory ", board.Terminal.RowText(4));
    }

    [Fact]
    public void AnAppletIsUploadedToTheBlankCardAndRun()
    {
        using var board = new Board();
        board.StartHello();
        board.RunUntil(() => board.Terminal.ScreenText().Contains("Hello from the IDE!"));
        Assert.Equal(UploadStage.Running, board.Uploader!.Stage);
        Assert.True(board.Uploader.FormatFirst);
        Assert.Contains("hex idehello", board.Output.ToString());

        // the card keeps the file: save it, boot a new board with it, and run it again
        string image = Path.Combine(TestPaths.TempFolder(), "CF.img");
        board.Session.SaveCard(image);
        using var again = new Board();
        again.Session.LoadCard(image);
        again.Session.Reset();
        again.BootToPrompt();
        Assert.Equal("/ $", again.Terminal.RowText(3));
        again.Session.Send("idehello\r");
        again.RunUntil(() => again.Terminal.ScreenText().Contains("Hello from the IDE!"));
        Assert.Contains(new BoardFileSystem(again.Session.CardSnapshot(400)).Files, f => f.Name == "idehello" && f.IsExecutable);
    }

    [Fact]
    public void RunsAtTheBoardsSpeedOnItsOwnThreadAndBreaks()
    {
        using var board = new Board();
        long before = board.Session.Snapshot().Cycles;
        var clock = Stopwatch.StartNew();
        board.Session.Run();
        Thread.Sleep(400);
        // a busy host may give the board's thread little of that: until it has said it is ready
        while (board.Terminal.RowText(0) != "system ready 1.16" && clock.ElapsedMilliseconds < 20_000)
        {
            Thread.Sleep(5);
            board.Pump();
        }
        Assert.True(board.Session.Running);
        board.Session.BreakAll();
        var wait = Stopwatch.StartNew();
        while (board.Session.Running && wait.ElapsedMilliseconds < 2000) Thread.Sleep(5);
        double seconds = clock.Elapsed.TotalSeconds;
        Assert.False(board.Session.Running);
        Assert.Equal(StopReason.BreakAll, board.Session.LastStop);
        long cycles = board.Session.Snapshot().Cycles - before;
        Assert.InRange(cycles, 50_000, (long)(seconds * HopperSbcV2.FastClockHz * 1.1) + 100_000); // throttled to 14 MHz
        board.Pump();
        Assert.Equal("system ready 1.16", board.Terminal.RowText(0));
    }

    [Fact]
    public void WithoutAThreadItRunsAsMuchAsRealTimeWhenAdvancedAndBreaks()
    {
        // the browser has one thread: the UI's timer advances the board by the time that has passed
        using var board = new Board(ownThread: false);
        Assert.False(board.Session.OwnThread);
        long before = board.Session.Snapshot().Cycles;
        board.Session.Run();
        Thread.Sleep(200);
        Assert.Equal(before, board.Session.Snapshot().Cycles);         // nothing runs by itself
        var clock = Stopwatch.StartNew();
        while (clock.ElapsedMilliseconds < 400
            || board.Terminal.RowText(0) != "system ready 1.16" && clock.ElapsedMilliseconds < 20_000)
        {
            board.Session.Advance(TimeSpan.FromMilliseconds(12));
            board.Pump();
            Thread.Sleep(15);
        }
        double seconds = clock.Elapsed.TotalSeconds;
        long cycles = board.Session.Snapshot().Cycles - before;
        Assert.InRange(cycles, 50_000, (long)(seconds * HopperSbcV2.FastClockHz * 1.1) + 100_000); // throttled to 14 MHz
        board.Pump();
        Assert.Equal("system ready 1.16", board.Terminal.RowText(0));

        // Break All is taken on the next advance; Pause stops at once
        board.Session.BreakAll();
        board.Session.Advance(TimeSpan.FromMilliseconds(12));
        Assert.False(board.Session.Running);
        Assert.Equal(StopReason.BreakAll, board.Session.LastStop);
        board.Session.Run();
        board.Session.Pause();
        Assert.False(board.Session.Running);
    }

    [Fact]
    public void TheSoundCardIsHeardWhileTheV3BoardRunsAtItsClock()
    {
        using var v2 = new EmulatorSession(ownThread: false);
        Assert.Null(v2.Sound);
        using var session = new EmulatorSession(ownThread: false, v3: true);
        var sound = session.Sound!;
        Assert.False(sound.Audible);
        session.Run();
        Assert.True(sound.Audible);
        Assert.Equal(session.ClockHz, sound.ClockHz);
        session.Advance(TimeSpan.FromMilliseconds(5));
        Assert.Equal(session.Snapshot().Cycles, sound.BoardCycles);
        session.FullSpeed = true;
        Assert.Equal(0, sound.ClockHz);
        session.Pause();
        Assert.False(sound.Audible);
    }

    [Fact]
    public void FullSpeedIsNotHeldToTheBoardsClock()
    {
        using var board = new Board();
        // how fast this host runs the board flat out; too slow a host can't show the difference
        var host = Stopwatch.StartNew();
        board.Session.RunForCycles(28_000_000);
        double hostMHz = 28.0 / host.Elapsed.TotalSeconds;
        if (hostMHz < 28) return;

        board.Session.FullSpeed = true;
        long before = board.Session.Snapshot().Cycles;
        var clock = Stopwatch.StartNew();
        board.Session.Run();
        long cycles = 0;
        while (clock.ElapsedMilliseconds < 3000)
        {
            Thread.Sleep(100);
            cycles = board.Session.Snapshot().Cycles - before;
            if (cycles > clock.Elapsed.TotalSeconds * HopperSbcV2.FastClockHz * 1.5) break;
        }
        board.Session.Pause();
        Assert.True(cycles > clock.Elapsed.TotalSeconds * HopperSbcV2.FastClockHz * 1.5,
            $"{cycles:N0} cycles in {clock.Elapsed.TotalSeconds:0.00} s at full speed (the host does {hostMHz:0} MHz)");
    }

    [Fact]
    public void BreakpointsStopABackgroundRun()
    {
        using var board = new Board();
        var bios = TestPaths.BuildBios();
        ushort prompt = (ushort)bios.Symbols["Shell.showMemory"];
        board.Session.SetBreakpoints(new[] { prompt });
        board.Session.Run();
        var wait = Stopwatch.StartNew();
        while (board.Session.Running && wait.ElapsedMilliseconds < 5000) Thread.Sleep(5);
        Assert.Equal(StopReason.Breakpoint, board.Session.LastStop);
        Assert.Equal(prompt, board.Session.Snapshot().PC);

        // Run To stops at an address once, then the address is not a breakpoint
        board.Session.SetBreakpoints(Array.Empty<ushort>());
        ushort readLine = (ushort)bios.Symbols["Shell.readLine"];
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
        Assert.Equal(bios.Memory[0xE020..0xE030], board.Session.ReadMemory(0xE020, 16));
        board.Session.Poke(0x2000, 0x5A);
        Assert.Equal(0x5A, board.Session.Peek(0x2000));
    }
}
