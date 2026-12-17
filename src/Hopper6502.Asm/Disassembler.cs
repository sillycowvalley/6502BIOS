namespace Hopper6502.Asm;

/// <summary>An instruction decoded from memory: where it is, its length and its text.</summary>
public sealed record Instruction(int Address, int Length, string Text);

/// <summary>
/// Turns machine code back into instructions, written as Hopper Assembly writes them
/// (<c>LDA [0x7C], Y</c>, <c>JMP [0x1234, X]</c>, hex as <c>0x</c>), with a branch's target as its address.
/// A byte that is no instruction on the CPU is a <c>.byte</c>.
/// </summary>
public static class Disassembler
{
    /// <summary>The instruction at <paramref name="address"/> in <paramref name="memory"/> (64K, or indexed from 0).</summary>
    public static Instruction Decode(byte[] memory, int address, CpuKind cpu = CpuKind.Wdc65C02S)
    {
        byte opcode = memory[address];
        if (!Opcodes.TryDecode(opcode, cpu, out string mnemonic, out Mode mode))
            return new Instruction(address, 1, $".byte 0x{opcode:X2}");
        int length = Opcodes.Length(mode);
        int Byte(int offset) => address + offset < memory.Length ? memory[address + offset] : 0;
        int b1 = Byte(1), word = b1 | (Byte(2) << 8);
        string operand = mode switch
        {
            Mode.Implied => "",
            Mode.Accumulator => "A",
            Mode.Immediate => $"#0x{b1:X2}",
            Mode.ZeroPage => $"0x{b1:X2}",
            Mode.ZeroPageX => $"0x{b1:X2}, X",
            Mode.ZeroPageY => $"0x{b1:X2}, Y",
            Mode.Absolute => $"0x{word:X4}",
            Mode.AbsoluteX => $"0x{word:X4}, X",
            Mode.AbsoluteY => $"0x{word:X4}, Y",
            Mode.Indirect => $"[0x{word:X4}]",
            Mode.IndirectX => $"[0x{word:X4}, X]",
            Mode.ZeroPageIndirectX => $"[0x{b1:X2}, X]",
            Mode.ZeroPageIndirectY => $"[0x{b1:X2}], Y",
            Mode.ZeroPageIndirect => $"[0x{b1:X2}]",
            Mode.Relative => $"0x{(address + 2 + (sbyte)b1) & 0xFFFF:X4}",
            Mode.ZeroPageRelative => $"0x{b1:X2}, 0x{(address + 3 + (sbyte)Byte(2)) & 0xFFFF:X4}",
            _ => "",
        };
        return new Instruction(address, length, operand.Length == 0 ? mnemonic : mnemonic + " " + operand);
    }

    /// <summary>The instructions from <paramref name="start"/> up to (not including) <paramref name="end"/>.</summary>
    public static List<Instruction> Decode(byte[] memory, int start, int end, CpuKind cpu = CpuKind.Wdc65C02S)
    {
        var list = new List<Instruction>();
        for (int address = start; address < end;)
        {
            var instruction = Decode(memory, address, cpu);
            if (address + instruction.Length > end) instruction = new Instruction(address, 1, $".byte 0x{memory[address]:X2}");
            list.Add(instruction);
            address += instruction.Length;
        }
        return list;
    }
}
