using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>
/// Every cycle of an instruction is one bus cycle: a read, a write or a dummy read
/// (<see cref="IBus.Idle"/>), in the W65C02S's order and at its addresses (TTLSim's model of the
/// part, the reference for the v2 board's wait states).
/// </summary>
public class BusCycleTests
{
    private const ushort Origin = 0x0200;

    /// <summary>Plain RAM that records each bus cycle as R, W or I and its address.</summary>
    private sealed class RecordingBus : IBus
    {
        public byte[] Memory { get; } = new byte[0x10000];

        public List<string> Cycles { get; } = new();

        public byte Read(ushort address)
        {
            Cycles.Add($"R{address:X4}");
            return Memory[address];
        }

        public void Write(ushort address, byte value)
        {
            Cycles.Add($"W{address:X4}");
            Memory[address] = value;
        }

        public byte Peek(ushort address) => Memory[address];

        public void Idle(ushort address) => Cycles.Add($"I{address:X4}");
    }

    private static (Cpu65C02 Cpu, RecordingBus Bus) Make(params byte[] program)
    {
        var bus = new RecordingBus();
        program.CopyTo(bus.Memory, Origin);
        bus.Memory[0xFFFC] = Origin & 0xFF;
        bus.Memory[0xFFFD] = Origin >> 8;
        var cpu = new Cpu65C02(bus);
        cpu.Reset();
        bus.Cycles.Clear();
        return (cpu, bus);
    }

    [Fact]
    public void EveryOpcodeMakesOneBusCyclePerCycle()
    {
        var random = new Random(6502);
        for (int opcode = 0; opcode < 256; opcode++)
        {
            for (int trial = 0; trial < 64; trial++)
            {
                var bus = new RecordingBus();
                random.NextBytes(bus.Memory);
                bus.Memory[Origin] = (byte)opcode;
                var cpu = new Cpu65C02(bus) { PC = Origin, A = (byte)random.Next(256), X = (byte)random.Next(256), Y = (byte)random.Next(256), SP = (byte)random.Next(256) };
                cpu.P = (byte)random.Next(256);
                int cycles = cpu.Step();
                Assert.True(cycles == bus.Cycles.Count, $"opcode {opcode:X2}: {cycles} cycles, {bus.Cycles.Count} bus cycles ({string.Join(" ", bus.Cycles)})");
            }
        }
    }

    [Fact]
    public void InterruptsAndResetMakeSevenBusCycles()
    {
        var (cpu, bus) = Make(0xEA);
        cpu.P = 0;
        cpu.IrqLine = true;
        Assert.Equal(7, cpu.Step());
        Assert.Equal(7, bus.Cycles.Count);
        bus.Cycles.Clear();
        cpu.TriggerNmi();
        Assert.Equal(7, cpu.Step());
        Assert.Equal(7, bus.Cycles.Count);
        bus.Cycles.Clear();
        cpu.Reset();
        Assert.Equal(7, bus.Cycles.Count);
    }

    [Theory]
    // STA (0x10),Y: the index cycle reads the operand byte again, never the target (TTLSim, W65C02S Table 7-1)
    [InlineData(new byte[] { 0x91, 0x10 }, "R0200 R0201 R0010 R0011 I0201 W3005")]
    // LDA 0x30FF,X across a page: the extra cycle reads the high byte again
    [InlineData(new byte[] { 0xBD, 0xFF, 0x30 }, "R0200 R0201 R0202 I0202 R3104")]
    // LDA 0x3000,X within the page: no extra cycle
    [InlineData(new byte[] { 0xBD, 0x00, 0x30 }, "R0200 R0201 R0202 R3005")]
    // INC 0x40: read, read again, write
    [InlineData(new byte[] { 0xE6, 0x40 }, "R0200 R0201 R0040 I0040 W0040")]
    // INC 0x3000,X: the index cycle always, then the read-modify-write
    [InlineData(new byte[] { 0xFE, 0x00, 0x30 }, "R0200 R0201 R0202 I0202 R3005 I3005 W3005")]
    // LDA 0x40,X: the index cycle reads the operand byte again
    [InlineData(new byte[] { 0xB5, 0x40 }, "R0200 R0201 I0201 R0045")]
    // INY: the next byte, read and dropped
    [InlineData(new byte[] { 0xC8 }, "R0200 I0201")]
    // PHA, PLA
    [InlineData(new byte[] { 0x48 }, "R0200 I0201 W01FD")]
    [InlineData(new byte[] { 0x68 }, "R0200 I0201 I01FD R01FE")]
    // BNE taken (Z clear after reset), same page: the next opcode's address read and dropped
    [InlineData(new byte[] { 0xD0, 0x10 }, "R0200 R0201 I0202")]
    // JSR 0x1234: low byte, a stack read, two pushes, high byte
    [InlineData(new byte[] { 0x20, 0x34, 0x12 }, "R0200 R0201 I01FD W01FD W01FC R0202")]
    // SMB0 0x40: read, read again, write
    [InlineData(new byte[] { 0x87, 0x40 }, "R0200 R0201 R0040 I0040 W0040")]
    // BBR0 0x40,+2 (bit clear: taken): read, read again, offset, then the dummy of a taken branch
    [InlineData(new byte[] { 0x0F, 0x40, 0x02 }, "R0200 R0201 R0040 I0040 R0202 I0203")]
    public void BusCyclesFollowTheW65C02S(byte[] program, string expected)
    {
        var (cpu, bus) = Make(program);
        cpu.X = 5;
        cpu.Y = 5;
        bus.Memory[0x10] = 0x00;
        bus.Memory[0x11] = 0x30;
        cpu.Step();
        Assert.Equal(expected, string.Join(" ", bus.Cycles));
    }

    [Fact]
    public void RtsReadsTheJsrLastByteAgain()
    {
        var (cpu, bus) = Make(0x20, 0x00, 0x03);     // JSR 0x0300
        bus.Memory[0x0300] = 0x60;                    // RTS
        cpu.Step();
        bus.Cycles.Clear();
        cpu.Step();
        Assert.Equal("R0300 I0301 I01FB R01FC R01FD I0202", string.Join(" ", bus.Cycles));
        Assert.Equal(0x0203, cpu.PC);
    }
}
