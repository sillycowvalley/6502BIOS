using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

public class HopperSbcTests
{
    /// <summary>Builds an 8 KB ROM for 0xE000 with code at its start and the given vectors.</summary>
    private static byte[] Rom(byte[] code, ushort irq = 0xE000, ushort nmi = 0xE000)
    {
        var rom = new byte[0x2000];
        Array.Fill(rom, (byte)0xEA);
        code.CopyTo(rom, 0);
        void Vector(int at, ushort target)
        {
            rom[at - 0xE000] = (byte)target;
            rom[at - 0xE000 + 1] = (byte)(target >> 8);
        }
        Vector(0xFFFA, nmi);
        Vector(0xFFFC, 0xE000);
        Vector(0xFFFE, irq);
        return rom;
    }

    private static HopperSbc Boot(byte[] rom, int ramKilobytes = 32)
    {
        var sbc = new HopperSbc(ramKilobytes);
        sbc.LoadRom(rom, 0xE000);
        sbc.Reset();
        return sbc;
    }

    [Fact]
    public void RomWritesHiToTheAcia()
    {
        byte[] code =
        {
            0xA9, 0x03,       // E000 LDA #$03
            0x85, 0xEC,       // E002 STA $EC      master reset
            0xA9, 0x16,       // E004 LDA #$16
            0x85, 0xEC,       // E006 STA $EC      8-N-1
            0xA2, 0x00,       // E008 LDX #0
            0xBD, 0x18, 0xE0, // E00A LDA $E018,X
            0xF0, 0x08,       // E00D BEQ $E017
            0x1F, 0xEC, 0xFD, // E00F BBR1 $EC,$E00F  wait for TDRE
            0x85, 0xED,       // E012 STA $ED
            0xE8,             // E014 INX
            0x80, 0xF3,       // E015 BRA $E00A
            0xDB,             // E017 STP
            (byte)'H', (byte)'I', 0x00, // E018
        };
        var sbc = Boot(Rom(code));
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);

        Assert.Equal(RunResult.Stopped, sbc.RunCycles(10_000));
        Assert.Equal("HI", output.ToString());
        Assert.Equal(0xE018, sbc.Cpu.PC);
    }

    [Fact]
    public void AciaInterruptEchoesReceivedBytes()
    {
        byte[] code =
        {
            0xA9, 0x03, 0x85, 0xEC, // E000 master reset
            0xA9, 0x96, 0x85, 0xEC, // E004 8-N-1, receive interrupt
            0x58,                   // E008 CLI
            0xCB,                   // E009 WAI
            0x80, 0xFD,             // E00A BRA $E009
            0x48,                   // E00C ISR: PHA
            0xA5, 0xED,             // E00D LDA $ED
            0x85, 0xED,             // E00F STA $ED
            0x68,                   // E011 PLA
            0x40,                   // E012 RTI
        };
        var sbc = Boot(Rom(code, irq: 0xE00C));
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);

        sbc.RunCycles(1000);
        foreach (char c in "Hello") sbc.Receive((byte)c);
        sbc.RunCycles(5 * 1389 + 1000);
        Assert.Equal("Hello", output.ToString());
    }

    [Fact]
    public void ViaTimerInterruptTicks()
    {
        byte[] code =
        {
            0xA9, 0x40, 0x85, 0xFB, // E000 ACR = free run
            0xA9, 0xE7, 0x85, 0xF4, // E004 T1CL = $E7
            0xA9, 0x03, 0x85, 0xF5, // E008 T1CH = $03: latch 999, start
            0xA9, 0xC0, 0x85, 0xFE, // E00C IER = set timer 1
            0x58,                   // E010 CLI
            0xCB,                   // E011 WAI
            0x80, 0xFD,             // E012 BRA $E011
            0x24, 0xF4,             // E014 ISR: BIT T1CL (clears the flag)
            0xE6, 0x10,             // E016 INC $10
            0x40,                   // E018 RTI
        };
        var sbc = Boot(Rom(code, irq: 0xE014));
        sbc.RunCycles(100 * 1001 + 30);
        Assert.InRange(sbc.Peek(0x10), 99, 100);
    }

    [Fact]
    public void RomIsReadOnlyAndRamSizeSetsTheBoundary()
    {
        var sbc = new HopperSbc(48);
        Assert.Equal(0xC000, sbc.RomStart);
        sbc.Write(0xBFFF, 0x12);
        sbc.Write(0xC000, 0x34);
        Assert.Equal(0x12, sbc.Read(0xBFFF));
        Assert.Equal(0x00, sbc.Read(0xC000));
        sbc.LoadRom(new byte[] { 0x56 }, 0xC000);
        Assert.Equal(0x56, sbc.Read(0xC000));
        Assert.Throws<ArgumentOutOfRangeException>(() => new HopperSbc(40));
    }

    [Fact]
    public void ZeroPageIoIsMapped()
    {
        var sbc = new HopperSbc();
        sbc.Reset();
        sbc.Write(0x00F3, 0xFF); // DDRA
        Assert.Equal(0xFF, sbc.Via.A.Direction);
        sbc.Write(0x00EB, 0x77); // plain RAM just below the ACIA
        Assert.Equal(0x77, sbc.Read(0x00EB));
        sbc.Write(0x00EC, 0x16);
        Assert.Equal(Acia6850.StatusTdre, sbc.Read(0x00EC));
    }

    [Fact]
    public void BreakpointStopsBeforeTheInstruction()
    {
        byte[] code = { 0xEA, 0xEA, 0xEA, 0x4C, 0x00, 0xE0 }; // NOPs, JMP $E000
        var sbc = Boot(Rom(code));
        sbc.Breakpoints.Add(0xE002);
        Assert.Equal(RunResult.Breakpoint, sbc.RunCycles(1000));
        Assert.Equal(0xE002, sbc.Cpu.PC);
        Assert.Equal(RunResult.Breakpoint, sbc.RunCycles(1000)); // leaves the breakpoint, loops back to it
        Assert.Equal(0xE002, sbc.Cpu.PC);
        sbc.Breakpoints.Clear();
        Assert.Equal(RunResult.Completed, sbc.RunCycles(1000));
    }

    [Fact]
    public void NmiButtonRunsTheNmiHandler()
    {
        byte[] code =
        {
            0x80, 0xFE,       // E000 BRA $E000
            0xE6, 0x20,       // E002 NMI: INC $20
            0x40,             // E004 RTI
        };
        var sbc = Boot(Rom(code, nmi: 0xE002));
        sbc.RunCycles(100);
        sbc.PressNmi();
        sbc.RunCycles(100);
        Assert.Equal(1, sbc.Peek(0x20));
    }
}
