using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The parts of the board the IDE's debugger uses (on the v2 board).</summary>
public class DebuggerApiTests
{
    // E000 JSR E010      main
    // E003 NOP
    // E004 BRA E004
    // E010 INC $20       outer
    // E012 JSR E020
    // E015 RTS
    // E020 INC $21       inner
    // E022 RTS
    // E030 INC $22       NMI handler
    // E032 RTI
    // E040 JSR E043      endless subroutine
    // E043 BRA E043
    private static HopperSbcV2 Board()
    {
        var rom = new byte[0x2000];
        Array.Fill(rom, (byte)0xEA);
        void Put(int address, params byte[] bytes) => bytes.CopyTo(rom, address - 0xE000);
        Put(0xE000, 0x20, 0x10, 0xE0, 0xEA, 0x80, 0xFE);
        Put(0xE010, 0xE6, 0x20, 0x20, 0x20, 0xE0, 0x60);
        Put(0xE020, 0xE6, 0x21, 0x60);
        Put(0xE030, 0xE6, 0x22, 0x40);
        Put(0xE040, 0x20, 0x43, 0xE0, 0x80, 0xFE);
        Put(0xFFFA, 0x30, 0xE0, 0x00, 0xE0, 0x00, 0xE0);
        var sbc = new HopperSbcV2();
        sbc.LoadRom(rom, 0xE000);
        for (ushort a = 0x20; a <= 0x22; a++) sbc.Poke(a, 0);     // the counters start at 0
        sbc.Reset();
        return sbc;
    }

    [Fact]
    public void StepIntoEntersTheSubroutine()
    {
        var sbc = Board();
        Assert.Equal(RunResult.Completed, sbc.StepInto());
        Assert.Equal(0xE010, sbc.Cpu.PC);
    }

    [Fact]
    public void StepOverRunsTheWholeCall()
    {
        var sbc = Board();
        Assert.Equal(RunResult.Completed, sbc.StepOver());
        Assert.Equal(0xE003, sbc.Cpu.PC);
        Assert.Equal(1, sbc.Peek(0x20));
        Assert.Equal(1, sbc.Peek(0x21));
        Assert.Equal(0xFD, sbc.Cpu.SP);
    }

    [Fact]
    public void StepOverOfAnOrdinaryInstructionIsOneStep()
    {
        var sbc = Board();
        sbc.StepInto();
        Assert.Equal(RunResult.Completed, sbc.StepOver()); // INC $20
        Assert.Equal(0xE012, sbc.Cpu.PC);
    }

    [Fact]
    public void StepOverStopsAtABreakpointInside()
    {
        var sbc = Board();
        sbc.Breakpoints.Add(0xE020);
        Assert.Equal(RunResult.Breakpoint, sbc.StepOver());
        Assert.Equal(0xE020, sbc.Cpu.PC);
    }

    [Fact]
    public void StepOutReturnsToTheCaller()
    {
        var sbc = Board();
        sbc.StepInto();             // into outer
        sbc.StepInto();             // INC $20
        sbc.StepInto();             // into inner
        Assert.Equal(0xE020, sbc.Cpu.PC);
        Assert.Equal(RunResult.Completed, sbc.StepOut());
        Assert.Equal(0xE015, sbc.Cpu.PC);
        Assert.Equal(RunResult.Completed, sbc.StepOut());
        Assert.Equal(0xE003, sbc.Cpu.PC);
    }

    [Fact]
    public void StepOutLeavesABreakpointAtTheStart()
    {
        var sbc = Board();
        sbc.StepInto();
        sbc.Breakpoints.Add(0xE010);
        Assert.Equal(RunResult.Completed, sbc.StepOut());
        Assert.Equal(0xE003, sbc.Cpu.PC);
    }

    [Fact]
    public void StepIntoRunsAPendingInterruptThrough()
    {
        var sbc = Board();
        sbc.PressNmi();
        Assert.Equal(RunResult.Completed, sbc.StepInto());
        Assert.Equal(1, sbc.Peek(0x22));
        Assert.Equal(0xE010, sbc.Cpu.PC);
    }

    [Fact]
    public void StepOverAnEndlessCallTimesOut()
    {
        var sbc = Board();
        sbc.Cpu.PC = 0xE040;
        Assert.Equal(RunResult.TimedOut, sbc.StepOver(10_000));
        Assert.Equal(0xE043, sbc.Cpu.PC);
    }

    [Fact]
    public void RequestPauseStopsALongRunFromAnotherThread()
    {
        var sbc = Board();
        var pauser = new Thread(() =>
        {
            while (sbc.Cycles < 100_000) Thread.Yield();
            sbc.RequestPause();
        });
        pauser.Start();
        Assert.Equal(RunResult.Paused, sbc.RunCycles(long.MaxValue / 2));
        pauser.Join();
        Assert.Equal(RunResult.Completed, sbc.RunCycles(100)); // the request is used up
    }

    [Fact]
    public void ElapsedTimeFollowsTheClock()
    {
        var sbc = Board();
        sbc.RunCycles(HopperSbcV2.FastClockHz);
        Assert.InRange(sbc.ElapsedTime.TotalMilliseconds, 1000, 1001);
    }

    [Fact]
    public void PeekMemoryHasNoSideEffects()
    {
        var sbc = Board();
        ushort uart = HopperSbcV2.UartBase;
        sbc.Write((ushort)(uart + Uart16C550.RegLcr), 0x80);          // divisor 1: 115200 baud
        sbc.Write(uart, 1);
        sbc.Write((ushort)(uart + Uart16C550.RegLcr), 0x03);          // 8N1
        sbc.Write((ushort)(uart + Uart16C550.RegFcr), 0x07);          // FIFOs on
        sbc.Write((ushort)(uart + Uart16C550.RegMcr), Uart16C550.McrRts);
        sbc.Receive("A");
        sbc.RunCycles(100_000);
        byte[] before = sbc.PeekMemory(uart, 8);
        byte[] after = sbc.PeekMemory(uart, 8);
        Assert.Equal(before, after);
        Assert.Equal((byte)'A', after[Uart16C550.RegData]);
        Assert.True((after[Uart16C550.RegLsr] & Uart16C550.LsrDataReady) != 0);
        Assert.Equal(new byte[] { 0xE6, 0x20 }, sbc.PeekMemory(0xE010, 2));
    }

    [Fact]
    public void TakeOutputReturnsTransmittedBytesOnce()
    {
        var sbc = Board();
        sbc.BufferOutput = true;
        ushort uart = HopperSbcV2.UartBase;
        sbc.Write((ushort)(uart + Uart16C550.RegLcr), 0x80);          // divisor 1: 115200 baud
        sbc.Write(uart, 1);
        sbc.Write((ushort)(uart + Uart16C550.RegLcr), 0x03);
        sbc.Write((ushort)(uart + Uart16C550.RegFcr), 0x07);
        sbc.Write(uart, (byte)'H');
        sbc.Write(uart, (byte)'i');
        sbc.RunCycles(100_000);
        Assert.Equal("Hi"u8.ToArray(), sbc.TakeOutput());
        Assert.Empty(sbc.TakeOutput());
    }

    [Fact]
    public void PowerCycleRefillsRamButKeepsTheCard()
    {
        var sbc = Board();
        sbc.Write(0x0400, 0x55);
        sbc.Card.Image[0x1234] = 0x66;
        sbc.PowerCycle();
        Assert.Equal(new HopperSbcV2().PeekRam(0x0400), sbc.Peek(0x0400));   // the power-on noise again
        Assert.Equal(0x66, sbc.Card.Image[0x1234]);
        Assert.Equal(0xE000, sbc.Cpu.PC);
    }
}
