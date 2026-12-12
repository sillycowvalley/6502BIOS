namespace Hopper6502.IdeTests;

public class DebuggerTests
{
    [Fact]
    public void BreakpointsMapToTheFirstCodeOfALine()
    {
        var hello = TestPaths.BuildHello();
        var map = new DebugMap(hello, TestPaths.BuildBios());
        Assert.Equal(((ushort)0x0B00, TestPaths.HelloFirstLine), map.BreakpointAddress(TestPaths.HelloPath, TestPaths.HelloFirstLine));
        // the line with 'loop' has no code: the breakpoint goes to the next line with code
        var moved = map.BreakpointAddress(TestPaths.HelloPath, TestPaths.HelloLoopLine);
        Assert.Equal(TestPaths.HelloDexLine, moved?.Line);
        // a line inside the BIOS
        var bios = TestPaths.BuildBios();
        var format = bios.Methods.Single(m => m.Name == "Shell.showMemory");
        var spot = map.BreakpointAddress(format.Path, format.Line);
        Assert.NotNull(spot);
        Assert.Equal("Shell.showMemory", map.MethodAt(spot!.Value.Address)?.Name);
        Assert.Null(map.BreakpointAddress(TestPaths.HelloPath, 1000));
    }

    [Fact]
    public void ZeroPageNamesComeFromTheBiosConstants()
    {
        var map = new DebugMap(TestPaths.BuildBios());
        Assert.Contains("ZP.ACCL", map.ZeroPageNames(0x10));
        Assert.StartsWith("ZP.", map.ZeroPageNames(0x10)[0]);
        Assert.Contains("ZP.FLAGS", map.ZeroPageNames(0x00));
    }

    [Fact]
    public void SteppingThroughAnApplet()
    {
        using var board = new Board();
        var hello = board.StartHello();
        var map = new DebugMap(hello, TestPaths.BuildBios());
        var entry = map.BreakpointAddress(TestPaths.HelloPath, TestPaths.HelloFirstLine)!.Value.Address;
        board.Session.SetBreakpoints(new[] { entry });

        Assert.Equal(StopReason.Breakpoint, board.RunUntil(() => false));
        var cpu = board.Session.Snapshot();
        Assert.Equal(0x0B00, cpu.PC);
        Assert.Equal(TestPaths.HelloFirstLine, map.LineAt(cpu.PC)?.Line);

        // F10 over the four loads and stores to the call
        for (int line = TestPaths.HelloFirstLine + 1; line <= TestPaths.HelloCallLine; line++)
        {
            Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Over, map));
            Assert.Equal(line, map.LineAt(board.Session.Snapshot().PC)?.Line);
        }

        // F11 into Print.String: one level deeper
        byte sp = board.Session.Snapshot().SP;
        Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Into, map));
        cpu = board.Session.Snapshot();
        Assert.Equal("Print.String", map.MethodAt(cpu.PC)?.Name);
        Assert.Equal(sp - 2, cpu.SP);

        // the call stack shows the caller at the call's line
        var stack = board.Session.CallStack(map);
        Assert.Equal("Print.String", stack[0].Method);
        Assert.Equal("IdeHello.Hopper", stack[1].Method);
        Assert.Equal(TestPaths.HelloCallLine, stack[1].Line?.Line);

        // Shift+F11 back out: the string has been printed
        Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Out, map));
        cpu = board.Session.Snapshot();
        Assert.Equal(sp, cpu.SP);
        Assert.Equal("IdeHello.Hopper", map.MethodAt(cpu.PC)?.Name);
        Assert.Equal(TestPaths.HelloLdxLine, map.LineAt(cpu.PC)?.Line); // just after the call

        // F10 round the loop: DEX, the test (whose branch goes back to the top), DEX again
        var lines = new List<int>();
        for (int i = 0; i < 5; i++)
        {
            Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Over, map));
            lines.Add(map.LineAt(board.Session.Snapshot().PC)!.Value.Line);
        }
        Assert.Equal(TestPaths.HelloDexLine, lines[0]);
        Assert.True(lines.Count(l => l == TestPaths.HelloDexLine) >= 2, string.Join(",", lines));

        // the string was printed: the UART sends the last characters on its own
        board.Session.RunForCycles(200_000);
        board.Pump();
        Assert.Contains("Hello from the IDE!", board.Terminal.ScreenText());
    }

    [Fact]
    public void StepOverACallRunsItWhole()
    {
        using var board = new Board();
        var hello = board.StartHello();
        var map = new DebugMap(hello, TestPaths.BuildBios());
        var call = map.BreakpointAddress(TestPaths.HelloPath, TestPaths.HelloCallLine)!.Value.Address;
        board.Session.SetBreakpoints(new[] { call });
        Assert.Equal(StopReason.Breakpoint, board.RunUntil(() => false));
        byte sp = board.Session.Snapshot().SP;
        Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Over, map));
        var cpu = board.Session.Snapshot();
        Assert.Equal(TestPaths.HelloLdxLine, map.LineAt(cpu.PC)?.Line);
        Assert.Equal(sp, cpu.SP);
        board.Session.RunForCycles(200_000);                        // the UART sends the last characters
        board.Pump();
        Assert.Contains("Hello from the IDE!", board.Terminal.ScreenText());
    }

    [Fact]
    public void StepIntoNeverStopsInTheTimerInterrupt()
    {
        using var board = new Board();
        var bios = TestPaths.BuildBios();
        var map = new DebugMap(bios);
        // the shell's input loop runs with the 1 ms timer interrupt firing all the time
        ushort readLine = (ushort)bios.Symbols["Shell.readLine"];
        board.Session.SetBreakpoints(new[] { readLine });
        Assert.Equal(StopReason.Breakpoint, board.RunUntil(() => false));
        board.Session.SetBreakpoints(Array.Empty<ushort>());
        long start = board.Session.Snapshot().Cycles;
        var handlers = new[] { "BIOS.IRQ", "BIOS.NMI", "Serial.ISR", "SerialDevice.isr" };
        for (int i = 0; i < 12000; i++)
        {
            Assert.Equal(StopReason.Step, board.Session.StepNow(StepKind.Into, map));
            string? method = map.MethodAt(board.Session.Snapshot().PC)?.Name;
            Assert.DoesNotContain(method, handlers);
        }
        // enough time went by for the timer to have interrupted many times
        Assert.True(board.Session.Snapshot().Cycles - start > 3 * 14000, $"{board.Session.Snapshot().Cycles - start} cycles");
    }

    [Fact]
    public void StepControllerRules()
    {
        var bios = TestPaths.BuildBios();
        var map = new DebugMap(bios);
        var method = bios.Methods.Single(m => m.Name == "Shell.showMemory");
        var lines = bios.Lines.Where(l => l.Address >= method.Address && l.Address < method.Address + method.Size).ToList();
        ushort first = (ushort)lines[0].Address;
        var other = lines.First(l => l.Line != lines[0].Line);
        ushort irq = (ushort)bios.Symbols["BIOS.IRQ"];

        // into: an interrupt entry (three bytes pushed) is run through, even past lines of the handler
        var into = new StepController(StepKind.Into, map, first, 0xF0);
        Assert.False(into.ShouldStop(first, 0xF0, 0xEA, irq, 0xED));
        Assert.False(into.ShouldStop(irq, 0xED, 0x48, (ushort)(irq + 1), 0xEC));
        Assert.False(into.ShouldStop((ushort)(irq + 5), 0xED, 0x40, first, 0xF0)); // RTI back to the same line
        Assert.True(into.ShouldStop(first, 0xF0, 0xEA, (ushort)other.Address, 0xF0));

        // over: nothing deeper than the start stops it
        var over = new StepController(StepKind.Over, map, first, 0xF0);
        Assert.False(over.ShouldStop(first, 0xF0, 0x20, irq, 0xEE));
        Assert.True(over.ShouldStop(first, 0xF0, 0x60, (ushort)other.Address, 0xF0));

        // out: an RTS that lifts the stack above the start
        var outStep = new StepController(StepKind.Out, map, first, 0xF0);
        Assert.False(outStep.ShouldStop(first, 0xF0, 0x60, 0x1234, 0xF0));
        Assert.True(outStep.ShouldStop(first, 0xF0, 0x60, 0x1234, 0xF2));
    }
}
