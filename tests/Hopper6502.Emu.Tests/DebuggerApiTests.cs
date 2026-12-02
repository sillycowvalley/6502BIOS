using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The parts of HopperSbc the IDE's debugger uses.</summary>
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
    private static HopperSbc Board()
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
        var sbc = new HopperSbc();
        sbc.LoadRom(rom, 0xE000);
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
        sbc.RunCycles(8_000_000);
        Assert.InRange(sbc.ElapsedTime.TotalMilliseconds, 1000, 1001);
    }

    [Fact]
    public void PeekMemoryHasNoSideEffects()
    {
        var sbc = Board();
        sbc.Write(HopperSbc.AciaBase, 0x95); // 8N1, receive interrupt on
        sbc.Receive("A");
        sbc.Acia.Tick(1_000_000);
        byte[] before = sbc.PeekMemory(HopperSbc.AciaBase, 2);
        byte[] after = sbc.PeekMemory(HopperSbc.AciaBase, 2);
        Assert.Equal(before, after);
        Assert.Equal((byte)'A', after[1]);
        Assert.True((after[0] & Acia6850.StatusRdrf) != 0);
        Assert.Equal(new byte[] { 0xE6, 0x20 }, sbc.PeekMemory(0xE010, 2));
    }

    [Fact]
    public void TakeOutputReturnsTransmittedBytesOnce()
    {
        var sbc = Board();
        sbc.BufferOutput = true;
        sbc.Write(HopperSbc.AciaBase, 0x15);
        sbc.Write(HopperSbc.AciaBase + 1, (byte)'H');
        sbc.Write(HopperSbc.AciaBase + 1, (byte)'i');
        Assert.Equal("Hi"u8.ToArray(), sbc.TakeOutput());
        Assert.Empty(sbc.TakeOutput());
    }

    [Fact]
    public void PowerCycleClearsRamButKeepsTheEeprom()
    {
        var sbc = Board();
        sbc.Write(0x0400, 0x55);
        sbc.Eeprom.Data[0x1234] = 0x66;
        sbc.PowerCycle();
        Assert.Equal(0, sbc.Peek(0x0400));
        Assert.Equal(0x66, sbc.Eeprom.Data[0x1234]);
        Assert.Equal(0xE000, sbc.Cpu.PC);
    }

    [Fact]
    public void EepromContentsRoundTripThroughAFile()
    {
        string path = Path.GetTempFileName();
        try
        {
            var sbc = Board();
            sbc.Eeprom.Data[0] = 0x12;
            sbc.Eeprom.Data[0xFFFF] = 0x34;
            sbc.SaveEeprom(path);
            var other = Board();
            other.LoadEeprom(path);
            Assert.Equal(sbc.Eeprom.Data, other.Eeprom.Data);
        }
        finally
        {
            File.Delete(path);
        }
    }
}
