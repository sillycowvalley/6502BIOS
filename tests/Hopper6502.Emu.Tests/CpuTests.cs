using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

public class CpuTests
{
    private const ushort Origin = 0x0200;

    private static (Cpu65C02 Cpu, FlatBus Bus) Make(params byte[] program)
    {
        var bus = new FlatBus();
        bus.Load(Origin, program);
        bus.SetVector(Cpu65C02.ResetVector, Origin);
        var cpu = new Cpu65C02(bus);
        cpu.Reset();
        return (cpu, bus);
    }

    private static int Run(Cpu65C02 cpu, int instructions)
    {
        int cycles = 0;
        for (int i = 0; i < instructions; i++) cycles += cpu.Step();
        return cycles;
    }

    private static bool Flag(Cpu65C02 cpu, byte flag) => (cpu.P & flag) != 0;

    [Fact]
    public void ResetLoadsVectorAndState()
    {
        var (cpu, _) = Make(0xEA);
        Assert.Equal(Origin, cpu.PC);
        Assert.Equal(0xFD, cpu.SP);
        Assert.True(Flag(cpu, Cpu65C02.FlagI));
        Assert.False(Flag(cpu, Cpu65C02.FlagD));
        Assert.True(Flag(cpu, Cpu65C02.FlagU));
    }

    [Fact]
    public void LoadImmediateSetsZeroAndNegative()
    {
        var (cpu, _) = Make(0xA9, 0x00, 0xA9, 0x80);
        cpu.Step();
        Assert.True(Flag(cpu, Cpu65C02.FlagZ));
        cpu.Step();
        Assert.Equal(0x80, cpu.A);
        Assert.True(Flag(cpu, Cpu65C02.FlagN));
        Assert.False(Flag(cpu, Cpu65C02.FlagZ));
    }

    [Fact]
    public void AddressingModes()
    {
        var (cpu, bus) = Make(
            0xA2, 0x05,       // LDX #5
            0xA0, 0x10,       // LDY #$10
            0xB5, 0xFE,       // LDA $FE,X   -> $03 (zero page wraps)
            0x85, 0x40,       // STA $40
            0xB9, 0x00, 0x30, // LDA $3000,Y -> $3010
            0x85, 0x41,       // STA $41
            0xA1, 0x10,       // LDA ($10,X) -> pointer at $15
            0x85, 0x42,       // STA $42
            0xB1, 0x20,       // LDA ($20),Y -> [$20]+$10
            0x85, 0x43,       // STA $43
            0xB2, 0xFF,       // LDA ($FF)   -> pointer at $FF/$00
            0x85, 0x44);      // STA $44
        bus.Memory[0x03] = 0x11;
        bus.Memory[0x3010] = 0x22;
        bus.Load(0x15, 0x00, 0x40);
        bus.Memory[0x4000] = 0x33;
        bus.Load(0x20, 0xF8, 0x40);
        bus.Memory[0x4108] = 0x44;
        bus.Memory[0xFF] = 0x34;
        bus.Memory[0x00] = 0x12;
        bus.Memory[0x1234] = 0x55;
        Run(cpu, 12);
        Assert.Equal(new byte[] { 0x11, 0x22, 0x33, 0x44, 0x55 }, bus.Memory[0x40..0x45]);
    }

    [Fact]
    public void AddWithCarryAndOverflow()
    {
        var (cpu, _) = Make(0x18, 0xA9, 0x50, 0x69, 0x50, 0x38, 0xA9, 0xFF, 0x69, 0x00);
        Run(cpu, 3);
        Assert.Equal(0xA0, cpu.A);
        Assert.True(Flag(cpu, Cpu65C02.FlagV));
        Assert.False(Flag(cpu, Cpu65C02.FlagC));
        Run(cpu, 3);
        Assert.Equal(0x00, cpu.A);
        Assert.True(Flag(cpu, Cpu65C02.FlagC));
        Assert.True(Flag(cpu, Cpu65C02.FlagZ));
    }

    [Fact]
    public void SubtractWithBorrow()
    {
        var (cpu, _) = Make(0x38, 0xA9, 0x50, 0xE9, 0xB0);
        Run(cpu, 3);
        Assert.Equal(0xA0, cpu.A);
        Assert.True(Flag(cpu, Cpu65C02.FlagV));
        Assert.False(Flag(cpu, Cpu65C02.FlagC));
    }

    [Theory]
    [InlineData(0x58, 0x46, false, 0x04, true)]
    [InlineData(0x12, 0x34, false, 0x46, false)]
    [InlineData(0x99, 0x00, true, 0x00, true)]
    [InlineData(0x79, 0x00, true, 0x80, false)]
    public void DecimalAdd(byte a, byte operand, bool carryIn, byte expected, bool carryOut)
    {
        var (cpu, _) = Make(0xF8, carryIn ? (byte)0x38 : (byte)0x18, 0xA9, a, 0x69, operand);
        Run(cpu, 3);
        int cycles = cpu.Step();
        Assert.Equal(expected, cpu.A);
        Assert.Equal(carryOut, Flag(cpu, Cpu65C02.FlagC));
        Assert.Equal(expected == 0, Flag(cpu, Cpu65C02.FlagZ));
        Assert.Equal((expected & 0x80) != 0, Flag(cpu, Cpu65C02.FlagN));
        Assert.Equal(3, cycles); // one extra cycle in decimal mode
    }

    [Theory]
    [InlineData(0x46, 0x12, 0x34, true)]
    [InlineData(0x40, 0x13, 0x27, true)]
    [InlineData(0x00, 0x01, 0x99, false)]
    [InlineData(0x12, 0x12, 0x00, true)]
    public void DecimalSubtract(byte a, byte operand, byte expected, bool carryOut)
    {
        var (cpu, _) = Make(0xF8, 0x38, 0xA9, a, 0xE9, operand);
        Run(cpu, 4);
        Assert.Equal(expected, cpu.A);
        Assert.Equal(carryOut, Flag(cpu, Cpu65C02.FlagC));
        Assert.Equal(expected == 0, Flag(cpu, Cpu65C02.FlagZ));
        Assert.Equal((expected & 0x80) != 0, Flag(cpu, Cpu65C02.FlagN));
    }

    [Fact]
    public void BranchCycles()
    {
        // LDA #0; BEQ +2 (taken); BNE (not taken); BRA back across nothing
        var (cpu, _) = Make(0xA9, 0x00, 0xF0, 0x02, 0xEA, 0xEA, 0xD0, 0x10, 0x80, 0xFE);
        cpu.Step();
        Assert.Equal(3, cpu.Step());
        Assert.Equal(0x0206, cpu.PC);
        Assert.Equal(2, cpu.Step());
        Assert.Equal(3, cpu.Step()); // BRA to itself
        Assert.Equal(0x0208, cpu.PC);
    }

    [Fact]
    public void BranchAcrossPageTakesFourCycles()
    {
        var bus = new FlatBus();
        bus.Load(0x02F0, 0x80, 0x20); // BRA +$20 from $02F2 -> $0312
        var cpu = new Cpu65C02(bus) { PC = 0x02F0 };
        Assert.Equal(4, cpu.Step());
        Assert.Equal(0x0312, cpu.PC);
    }

    [Fact]
    public void StackInstructions()
    {
        var (cpu, bus) = Make(
            0xA9, 0x12, 0x48,       // LDA #$12; PHA
            0xA2, 0x34, 0xDA,       // LDX #$34; PHX
            0xA0, 0x56, 0x5A,       // LDY #$56; PHY
            0x68,                   // PLA -> $56
            0x7A,                   // PLY -> $34
            0xFA,                   // PLX -> $12
            0x08);                  // PHP
        Run(cpu, 9);
        Assert.Equal(0x56, cpu.A);
        Assert.Equal(0x34, cpu.Y);
        Assert.Equal(0x12, cpu.X);
        cpu.Step();
        Assert.Equal(Cpu65C02.FlagB | Cpu65C02.FlagU, bus.Memory[0x01FD] & 0x30); // PHP pushes B and U
        Assert.Equal(0xFC, cpu.SP);
    }

    [Fact]
    public void JsrAndRts()
    {
        var (cpu, bus) = Make(0x20, 0x00, 0x03, 0xEA);
        bus.Load(0x0300, 0x60);
        Assert.Equal(6, cpu.Step());
        Assert.Equal(0x0300, cpu.PC);
        Assert.Equal(0x02, bus.Memory[0x01FD]);
        Assert.Equal(0x02, bus.Memory[0x01FC]); // return address - 1 = $0202
        Assert.Equal(6, cpu.Step());
        Assert.Equal(0x0203, cpu.PC);
    }

    [Fact]
    public void IrqIsLevelTriggeredAndMasked()
    {
        var (cpu, bus) = Make(0xEA, 0x58, 0xEA, 0xEA);
        bus.SetVector(Cpu65C02.IrqVector, 0x0400);
        bus.Load(0x0400, 0x40); // RTI
        cpu.IrqLine = true;
        cpu.Step(); // NOP: I is set after reset
        Assert.Equal(0x0201, cpu.PC);
        cpu.Step(); // CLI
        Assert.Equal(7, cpu.Step()); // IRQ taken
        Assert.Equal(0x0400, cpu.PC);
        Assert.True(Flag(cpu, Cpu65C02.FlagI));
        Assert.Equal(0, bus.Memory[0x01FB] & Cpu65C02.FlagB); // B clear for IRQ
        cpu.IrqLine = false;
        cpu.Step(); // RTI
        Assert.Equal(0x0202, cpu.PC);
        Assert.False(Flag(cpu, Cpu65C02.FlagI));
    }

    [Fact]
    public void NmiIsEdgeTriggered()
    {
        var (cpu, bus) = Make(0xEA, 0xEA, 0xEA);
        bus.SetVector(Cpu65C02.NmiVector, 0x0500);
        bus.Load(0x0500, 0x40);
        cpu.TriggerNmi();
        cpu.Step();
        Assert.Equal(0x0500, cpu.PC); // taken even though I is set
        cpu.Step(); // RTI
        cpu.Step();
        Assert.Equal(0x0201, cpu.PC); // only once
    }

    [Fact]
    public void BrkPushesBreakFlagAndClearsDecimal()
    {
        var (cpu, bus) = Make(0xF8, 0x00, 0xFF, 0xEA);
        bus.SetVector(Cpu65C02.IrqVector, 0x0600);
        cpu.Step();
        Assert.Equal(7, cpu.Step());
        Assert.Equal(0x0600, cpu.PC);
        Assert.Equal(0x03, bus.Memory[0x01FC]); // return to $0203, past the signature byte
        Assert.Equal(Cpu65C02.FlagB, bus.Memory[0x01FB] & Cpu65C02.FlagB);
        Assert.False(Flag(cpu, Cpu65C02.FlagD));
    }

    [Fact]
    public void RmbSmbBbrBbs()
    {
        var (cpu, bus) = Make(
            0x97, 0x10,       // SMB1 $10
            0x47, 0x10,       // RMB4 $10
            0x9F, 0x10, 0x02, // BBS1 $10,+2 (taken)
            0xEA, 0xEA,
            0x1F, 0x10, 0x05, // BBR1 $10,+5 (not taken)
            0x4F, 0x10, 0x01); // BBR4 $10,+1 (taken)
        bus.Memory[0x10] = 0x10;
        Run(cpu, 2);
        Assert.Equal(0x02, bus.Memory[0x10]);
        Assert.Equal(6, cpu.Step());
        Assert.Equal(0x0209, cpu.PC);
        Assert.Equal(5, cpu.Step());
        Assert.Equal(0x020C, cpu.PC);
        cpu.Step();
        Assert.Equal(0x0210, cpu.PC);
    }

    [Fact]
    public void WaiResumesOnMaskedIrqAndStpStops()
    {
        var (cpu, _) = Make(0xCB, 0xEA, 0xDB, 0xEA);
        cpu.Step();
        Assert.True(cpu.Waiting);
        Assert.Equal(1, cpu.Step());
        Assert.Equal(0x0201, cpu.PC);
        cpu.IrqLine = true; // I is set: wake and carry on, no interrupt
        cpu.Step();
        Assert.False(cpu.Waiting);
        Assert.Equal(0x0202, cpu.PC);
        cpu.Step();
        Assert.True(cpu.Stopped);
        cpu.Step();
        Assert.Equal(0x0203, cpu.PC);
    }

    [Fact]
    public void WaiTakesIrqWhenEnabled()
    {
        var (cpu, bus) = Make(0x58, 0xCB, 0xEA);
        bus.SetVector(Cpu65C02.IrqVector, 0x0400);
        Run(cpu, 3);
        Assert.True(cpu.Waiting);
        cpu.IrqLine = true;
        cpu.Step();
        Assert.Equal(0x0400, cpu.PC);
        Assert.Equal(0x02, bus.Memory[0x01FC]); // returns to the instruction after WAI
    }

    [Fact]
    public void JumpIndirectHasNoPageBug()
    {
        var (cpu, bus) = Make(0x6C, 0xFF, 0x30);
        bus.Memory[0x30FF] = 0x34;
        bus.Memory[0x3100] = 0x12;
        bus.Memory[0x3000] = 0x99;
        Assert.Equal(6, cpu.Step());
        Assert.Equal(0x1234, cpu.PC);
    }

    [Fact]
    public void JumpIndexedIndirect()
    {
        var (cpu, bus) = Make(0xA2, 0x04, 0x7C, 0x00, 0x30);
        bus.Load(0x3004, 0x78, 0x56);
        Run(cpu, 2);
        Assert.Equal(0x5678, cpu.PC);
    }

    [Fact]
    public void BitImmediateOnlyAffectsZero()
    {
        var (cpu, bus) = Make(0xA9, 0x01, 0x89, 0xC0, 0x24, 0x10);
        bus.Memory[0x10] = 0xC1;
        Run(cpu, 2);
        Assert.True(Flag(cpu, Cpu65C02.FlagZ));
        Assert.False(Flag(cpu, Cpu65C02.FlagN));
        Assert.False(Flag(cpu, Cpu65C02.FlagV));
        cpu.Step();
        Assert.False(Flag(cpu, Cpu65C02.FlagZ));
        Assert.True(Flag(cpu, Cpu65C02.FlagN));
        Assert.True(Flag(cpu, Cpu65C02.FlagV));
    }

    [Fact]
    public void TsbAndTrb()
    {
        var (cpu, bus) = Make(0xA9, 0x0F, 0x04, 0x10, 0x14, 0x11);
        bus.Memory[0x10] = 0xF0;
        bus.Memory[0x11] = 0xFF;
        Run(cpu, 2);
        Assert.Equal(0xFF, bus.Memory[0x10]);
        Assert.True(Flag(cpu, Cpu65C02.FlagZ));
        cpu.Step();
        Assert.Equal(0xF0, bus.Memory[0x11]);
        Assert.False(Flag(cpu, Cpu65C02.FlagZ));
    }

    [Fact]
    public void IncDecAccumulatorAndStz()
    {
        var (cpu, bus) = Make(0xA9, 0xFF, 0x1A, 0x3A, 0x3A, 0x64, 0x10, 0x9C, 0x00, 0x30);
        bus.Memory[0x10] = 0x55;
        bus.Memory[0x3000] = 0x66;
        Run(cpu, 2);
        Assert.Equal(0x00, cpu.A);
        Assert.True(Flag(cpu, Cpu65C02.FlagZ));
        Run(cpu, 2);
        Assert.Equal(0xFE, cpu.A);
        Run(cpu, 2);
        Assert.Equal(0, bus.Memory[0x10]);
        Assert.Equal(0, bus.Memory[0x3000]);
    }

    [Theory]
    [InlineData(0x02, 2, 2)]
    [InlineData(0x03, 1, 1)]
    [InlineData(0x44, 2, 3)]
    [InlineData(0x54, 2, 4)]
    [InlineData(0x5C, 3, 8)]
    [InlineData(0xDC, 3, 4)]
    [InlineData(0xFB, 1, 1)]
    public void UnusedOpcodesAreNops(byte opcode, int length, int cycles)
    {
        var (cpu, _) = Make(opcode, 0x00, 0x00);
        cpu.A = 0x42;
        byte p = cpu.P;
        Assert.Equal(cycles, cpu.Step());
        Assert.Equal(Origin + length, cpu.PC);
        Assert.Equal(0x42, cpu.A);
        Assert.Equal(p, cpu.P);
    }

    [Theory]
    [InlineData(new byte[] { 0xA9, 0x00 }, 0, 2)]          // LDA #
    [InlineData(new byte[] { 0xAD, 0x00, 0x30 }, 0, 4)]    // LDA abs
    [InlineData(new byte[] { 0xBD, 0x00, 0x30 }, 0x10, 4)] // LDA abs,X no page cross
    [InlineData(new byte[] { 0xBD, 0xF8, 0x30 }, 0x10, 5)] // LDA abs,X page cross
    [InlineData(new byte[] { 0x9D, 0x00, 0x30 }, 0x10, 5)] // STA abs,X
    [InlineData(new byte[] { 0xFE, 0x00, 0x30 }, 0x10, 7)] // INC abs,X
    [InlineData(new byte[] { 0x1E, 0x00, 0x30 }, 0x10, 6)] // ASL abs,X
    [InlineData(new byte[] { 0x06, 0x10 }, 0, 5)]          // ASL zp
    [InlineData(new byte[] { 0xB2, 0x10 }, 0, 5)]          // LDA (zp)
    [InlineData(new byte[] { 0x91, 0x10 }, 0, 6)]          // STA (zp),Y
    [InlineData(new byte[] { 0xDA }, 0, 3)]                // PHX
    [InlineData(new byte[] { 0xFA }, 0, 4)]                // PLX
    [InlineData(new byte[] { 0x04, 0x10 }, 0, 5)]          // TSB zp
    [InlineData(new byte[] { 0x07, 0x10 }, 0, 5)]          // RMB0 zp
    public void CycleCounts(byte[] program, byte x, int expected)
    {
        var (cpu, _) = Make(program);
        cpu.X = x;
        Assert.Equal(expected, cpu.Step());
    }

    [Fact]
    public void IndirectIndexedPageCrossAddsCycle()
    {
        var (cpu, bus) = Make(0xA0, 0x10, 0xB1, 0x20);
        bus.Load(0x20, 0xF8, 0x30);
        cpu.Step();
        Assert.Equal(6, cpu.Step());
    }

    [Fact]
    public void CycleCounterAccumulates()
    {
        var (cpu, _) = Make(0xEA, 0xEA);
        long before = cpu.Cycles;
        Run(cpu, 2);
        Assert.Equal(before + 4, cpu.Cycles);
    }
}
