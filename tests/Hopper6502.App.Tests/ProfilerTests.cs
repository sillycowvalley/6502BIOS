using System.Diagnostics;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Hopper6502.Asm;

namespace Hopper6502.IdeTests;

public class ProfilerTests
{
    private static AssemblyResult Made()
    {
        var r = new AssemblyResult();
        r.Methods.Add(new MethodSpan("Main.Hopper", 0x1000, 0x40, "main.asm", 1));
        r.Methods.Add(new MethodSpan("Util.Small", 0x1010, 0x08, "util.asm", 5, InlinedInto: "Main.Hopper", CallPath: "main.asm", CallLine: 3));
        r.Methods.Add(new MethodSpan("Util.Print", 0x2000, 0x20, "util.asm", 9));
        return r;
    }

    [Fact]
    public void CyclesGoToTheInnermostMethod()
    {
        var p = new Profiler(new[] { Made() });
        p.Record(0x1000, 2);          // Main.Hopper
        p.Record(0x1012, 3);          // the copy of Util.Small inside it
        p.Record(0x1018, 4);          // Main.Hopper again, past the copy
        p.Record(0x2005, 6);          // Util.Print
        p.Record(0xE000, 5);          // nobody's
        var rows = p.Rows().ToDictionary(r => r.Method);
        Assert.Equal(6, rows["Main.Hopper"].Cycles);
        Assert.Equal(3, rows["Util.Small (inlined in Main.Hopper)"].Cycles);
        Assert.Equal(6, rows["Util.Print"].Cycles);
        Assert.Equal(5, rows[Profiler.OtherCode].Cycles);
        Assert.Equal(20, p.TotalCycles);
        Assert.Equal(100.0, p.Rows().Sum(r => r.Percent), 6);
        Assert.Equal("Main.Hopper", p.Rows()[0].Method == "Util.Print" ? "Main.Hopper" : p.Rows()[0].Method);
    }

    [Fact]
    public void JumpsToAMethodsFirstAddressAreCalls()
    {
        var p = new Profiler(new[] { Made() });
        p.RecordJump(0x2000);
        p.RecordJump(0x2000);
        p.RecordJump(0x2004);         // inside, not a call
        p.RecordJump(0x1010);         // an inlined copy has no calls
        var rows = p.Rows().ToDictionary(r => r.Method);
        Assert.Equal(2, rows["Util.Print"].Calls);
        Assert.False(rows.ContainsKey("Util.Small (inlined in Main.Hopper)"));
        p.Reset();
        Assert.Empty(p.Rows());
        Assert.Equal(0, p.TotalCycles);
        Assert.StartsWith("Method\tCalls\tCycles\t%", Profiler.ToText(new[] { new ProfileRow("A", 1, 2, 3) }));
    }

    [Fact]
    public void ProfilesTheBiosBooting()
    {
        var bios = TestPaths.BuildBios();
        using var board = new Board();
        board.Session.Profiler = new Profiler(new[] { bios });
        long before = board.Session.Snapshot().Cycles;
        board.BootToPrompt();
        long ran = board.Session.Snapshot().Cycles - before;
        var rows = board.Session.ProfileRows();
        Assert.Equal(ran, rows.Sum(r => r.Cycles));
        Assert.DoesNotContain(rows, r => r.Method == Profiler.OtherCode);   // the BIOS is all the code there is
        // the shell's methods, calls to them (the boot prints each character through Serial), and
        // the optimiser's inlined copies as rows of their own
        Assert.Contains(rows, r => r.Method.StartsWith("Shell.", StringComparison.Ordinal));
        Assert.Contains(rows, r => r.Calls > 0 && r.Method.StartsWith("Serial", StringComparison.Ordinal));
        Assert.Contains(rows, r => r.Method.Contains("(inlined in ", StringComparison.Ordinal));
        Assert.Contains(rows, r => r.Method == "CompactFlash.fastLoop (in RAM)" && r.Cycles > 0);   // the card's read loop, copied to RAM
        Assert.Equal("system ready 1.11", board.Terminal.RowText(0));               // and it booted as without profiling

        board.Session.ResetProfile();
        Assert.Empty(board.Session.ProfileRows());
        board.Session.Profiler = null;
        Assert.Empty(board.Session.ProfileRows());
    }

    [Fact]
    public void ProfilingStopsAtBreakpoints()
    {
        var bios = TestPaths.BuildBios();
        using var board = new Board();
        board.Session.Profiler = new Profiler(new[] { bios });
        ushort prompt = (ushort)bios.Symbols["Shell.showMemory"];
        board.Session.SetBreakpoints(new[] { prompt });
        Assert.Equal(StopReason.Breakpoint, board.RunUntil(() => false));
        Assert.Equal(prompt, board.Session.Snapshot().PC);
    }

    [AvaloniaFact]
    public void TheProfileWindowShowsAndSorts()
    {
        var made = new List<ProfileRow> { new("A.Slow", 1, 900, 90), new("B.Fast", 5, 100, 10) };
        var window = new ProfileView(() => made, () => made.Clear());
        window.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(new[] { "A.Slow", "B.Fast" }, window.Shown.Select(i => i.Method));
        made[1] = new("B.Fast", 6, 1900, 67.9);
        window.Refresh();
        Assert.Equal(new[] { "B.Fast", "A.Slow" }, window.Shown.Select(i => i.Method));   // still sorted by cycles
        Assert.Contains("2,800 cycles", window.Summary.Replace(' ', ','));
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        string folder = Environment.GetEnvironmentVariable("HOPPER6502_SCREENSHOTS") ?? Path.Combine(AppContext.BaseDirectory, "screenshots");
        Directory.CreateDirectory(folder);
        window.CaptureRenderedFrame()?.Save(Path.Combine(folder, "profile-window.png"));
        window.Close();
    }
}
