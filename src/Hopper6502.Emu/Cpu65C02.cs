namespace Hopper6502.Emu;

/// <summary>
/// The WDC 65C02 core, including the Rockwell/WDC bit instructions (RMB, SMB, BBR, BBS),
/// WAI and STP. Unused opcodes are the documented 65C02 NOPs of the right length.
/// Cycle counts follow the WDC data sheet, including page-crossing and decimal-mode penalties.
/// Dummy bus cycles are not performed: every instruction reads and writes each operand once.
/// </summary>
public sealed class Cpu65C02
{
    /// <summary>Negative flag.</summary>
    public const byte FlagN = 0x80;
    /// <summary>Overflow flag.</summary>
    public const byte FlagV = 0x40;
    /// <summary>Unused bit, always reads as 1.</summary>
    public const byte FlagU = 0x20;
    /// <summary>Break bit: only exists in copies of P pushed by BRK and PHP.</summary>
    public const byte FlagB = 0x10;
    /// <summary>Decimal mode flag.</summary>
    public const byte FlagD = 0x08;
    /// <summary>Interrupt disable flag.</summary>
    public const byte FlagI = 0x04;
    /// <summary>Zero flag.</summary>
    public const byte FlagZ = 0x02;
    /// <summary>Carry flag.</summary>
    public const byte FlagC = 0x01;

    /// <summary>Where the NMI handler address is stored.</summary>
    public const ushort NmiVector = 0xFFFA;
    /// <summary>Where the reset address is stored.</summary>
    public const ushort ResetVector = 0xFFFC;
    /// <summary>Where the IRQ / BRK handler address is stored.</summary>
    public const ushort IrqVector = 0xFFFE;

    /// <summary>Cycles taken by an interrupt (IRQ, NMI) or a reset sequence.</summary>
    public const int InterruptCycles = 7;

    // Base cycles per opcode. Branches (including BRA) list 2: taking one adds 1, crossing a page 1 more.
    private static readonly byte[] baseCycles =
    {
        //0 1  2  3  4  5  6  7  8  9  A  B  C  D  E  F
        7, 6, 2, 1, 5, 3, 5, 5, 3, 2, 2, 1, 6, 4, 6, 5, // 0x
        2, 5, 5, 1, 5, 4, 6, 5, 2, 4, 2, 1, 6, 4, 6, 5, // 1x
        6, 6, 2, 1, 3, 3, 5, 5, 4, 2, 2, 1, 4, 4, 6, 5, // 2x
        2, 5, 5, 1, 4, 4, 6, 5, 2, 4, 2, 1, 4, 4, 6, 5, // 3x
        6, 6, 2, 1, 3, 3, 5, 5, 3, 2, 2, 1, 3, 4, 6, 5, // 4x
        2, 5, 5, 1, 4, 4, 6, 5, 2, 4, 3, 1, 8, 4, 6, 5, // 5x
        6, 6, 2, 1, 3, 3, 5, 5, 4, 2, 2, 1, 6, 4, 6, 5, // 6x
        2, 5, 5, 1, 4, 4, 6, 5, 2, 4, 4, 1, 6, 4, 6, 5, // 7x
        2, 6, 2, 1, 3, 3, 3, 5, 2, 2, 2, 1, 4, 4, 4, 5, // 8x
        2, 6, 5, 1, 4, 4, 4, 5, 2, 5, 2, 1, 4, 5, 5, 5, // 9x
        2, 6, 2, 1, 3, 3, 3, 5, 2, 2, 2, 1, 4, 4, 4, 5, // Ax
        2, 5, 5, 1, 4, 4, 4, 5, 2, 4, 2, 1, 4, 4, 4, 5, // Bx
        2, 6, 2, 1, 3, 3, 5, 5, 2, 2, 2, 3, 4, 4, 6, 5, // Cx
        2, 5, 5, 1, 4, 4, 6, 5, 2, 4, 3, 3, 4, 4, 7, 5, // Dx
        2, 6, 2, 1, 3, 3, 5, 5, 2, 2, 2, 1, 4, 4, 6, 5, // Ex
        2, 5, 5, 1, 4, 4, 6, 5, 2, 4, 4, 1, 4, 4, 7, 5, // Fx
    };

    private readonly IBus bus;
    private byte status = FlagU | FlagI;
    private int extraCycles;
    private volatile bool nmiPending;

    /// <summary>Creates a CPU on a bus. Call <see cref="Reset"/> once the bus holds the vectors.</summary>
    public Cpu65C02(IBus bus)
    {
        this.bus = bus;
    }

    /// <summary>Accumulator.</summary>
    public byte A { get; set; }

    /// <summary>X index register.</summary>
    public byte X { get; set; }

    /// <summary>Y index register.</summary>
    public byte Y { get; set; }

    /// <summary>Stack pointer (the stack is at 0x0100 + SP).</summary>
    public byte SP { get; set; }

    /// <summary>Program counter.</summary>
    public ushort PC { get; set; }

    /// <summary>Processor status. The unused bit always reads 1 and the B bit always reads 0.</summary>
    public byte P
    {
        get => status;
        set => status = (byte)((value | FlagU) & ~FlagB);
    }

    /// <summary>Total cycles executed since the CPU was created.</summary>
    public long Cycles { get; private set; }

    /// <summary>Adds cycles the CPU spent held by RDY: the wait states a board inserts for slow devices.</summary>
    public void AddWaitCycles(int cycles) => Cycles += cycles;

    /// <summary>True after STP: only a reset restarts the CPU.</summary>
    public bool Stopped { get; private set; }

    /// <summary>True after WAI until an IRQ or NMI arrives.</summary>
    public bool Waiting { get; private set; }

    /// <summary>The level-sensitive IRQ input: true while some device requests an interrupt.</summary>
    public bool IrqLine { get; set; }

    /// <summary>The opcode of the last instruction executed.</summary>
    public byte LastOpcode { get; private set; }

    /// <summary>True if the last <see cref="Step"/> took an interrupt (IRQ or NMI) instead of executing an instruction.</summary>
    public bool LastStepWasInterrupt { get; private set; }

    /// <summary>Runs the reset sequence: SP = 0xFD, I set, D clear, PC from 0xFFFC.</summary>
    public void Reset()
    {
        SP = 0xFD;
        status = (byte)((status | FlagI | FlagU) & ~(FlagD | FlagB));
        PC = ReadWord(ResetVector);
        Stopped = false;
        Waiting = false;
        nmiPending = false;
        Cycles += InterruptCycles;
    }

    /// <summary>A falling edge on NMI: the interrupt is taken before the next instruction. Thread-safe.</summary>
    public void TriggerNmi() => nmiPending = true;

    /// <summary>Takes a pending interrupt, or executes one instruction. Returns the cycles used.</summary>
    public int Step()
    {
        LastStepWasInterrupt = false;
        if (Stopped)
        {
            Cycles++;
            return 1;
        }
        if (nmiPending)
        {
            nmiPending = false;
            Waiting = false;
            LastStepWasInterrupt = true;
            EnterInterrupt(NmiVector, false);
            Cycles += InterruptCycles;
            return InterruptCycles;
        }
        if (IrqLine)
        {
            if ((status & FlagI) == 0)
            {
                Waiting = false;
                LastStepWasInterrupt = true;
                EnterInterrupt(IrqVector, false);
                Cycles += InterruptCycles;
                return InterruptCycles;
            }
            Waiting = false; // WAI with interrupts masked: carry on after the WAI
        }
        if (Waiting)
        {
            Cycles++;
            return 1;
        }

        byte opcode = Fetch();
        LastOpcode = opcode;
        extraCycles = 0;
        Execute(opcode);
        int cycles = baseCycles[opcode] + extraCycles;
        Cycles += cycles;
        return cycles;
    }

    private bool Carry => (status & FlagC) != 0;

    private void SetFlag(byte flag, bool on)
    {
        status = on ? (byte)(status | flag) : (byte)(status & ~flag);
    }

    private void SetNZ(byte value)
    {
        SetFlag(FlagZ, value == 0);
        SetFlag(FlagN, (value & 0x80) != 0);
    }

    private byte Read(ushort address) => bus.Read(address);

    private void Write(ushort address, byte value) => bus.Write(address, value);

    private ushort ReadWord(ushort address) => (ushort)(Read(address) | (Read((ushort)(address + 1)) << 8));

    private byte Fetch() => Read(PC++);

    private ushort FetchWord()
    {
        byte low = Fetch();
        return (ushort)(low | (Fetch() << 8));
    }

    private void Push(byte value)
    {
        Write((ushort)(0x0100 + SP), value);
        SP--;
    }

    private byte Pull()
    {
        SP++;
        return Read((ushort)(0x0100 + SP));
    }

    private void PushWord(ushort value)
    {
        Push((byte)(value >> 8));
        Push((byte)value);
    }

    private ushort PullWord()
    {
        byte low = Pull();
        return (ushort)(low | (Pull() << 8));
    }

    private void EnterInterrupt(ushort vector, bool brk)
    {
        PushWord(PC);
        Push((byte)(brk ? status | FlagB | FlagU : (status | FlagU) & ~FlagB));
        status = (byte)((status | FlagI) & ~FlagD);
        PC = ReadWord(vector);
    }

    // Addressing modes: each returns the effective address and consumes the operand bytes.

    private ushort Immediate() => PC++;

    private ushort ZeroPage() => Fetch();

    private ushort ZeroPageX() => (byte)(Fetch() + X);

    private ushort ZeroPageY() => (byte)(Fetch() + Y);

    private ushort Absolute() => FetchWord();

    private ushort Indexed(ushort baseAddress, byte index, bool pagePenalty)
    {
        ushort address = (ushort)(baseAddress + index);
        if (pagePenalty && ((address ^ baseAddress) & 0xFF00) != 0) extraCycles++;
        return address;
    }

    private ushort AbsoluteX(bool pagePenalty) => Indexed(FetchWord(), X, pagePenalty);

    private ushort AbsoluteY(bool pagePenalty) => Indexed(FetchWord(), Y, pagePenalty);

    private ushort ZeroPageWord(byte pointer) => (ushort)(Read(pointer) | (Read((byte)(pointer + 1)) << 8));

    private ushort IndexedIndirect() => ZeroPageWord((byte)(Fetch() + X));

    private ushort IndirectIndexed(bool pagePenalty) => Indexed(ZeroPageWord(Fetch()), Y, pagePenalty);

    private ushort ZeroPageIndirect() => ZeroPageWord(Fetch());

    /// <summary>The address for the ORA/AND/EOR/ADC/STA/LDA/CMP/SBC group, from bits 4-2 of the opcode.</summary>
    private ushort GroupOneAddress(byte opcode, bool pagePenalty) => ((opcode >> 2) & 7) switch
    {
        0 => IndexedIndirect(),
        1 => ZeroPage(),
        2 => Immediate(),
        3 => Absolute(),
        4 => (opcode & 3) == 1 ? IndirectIndexed(pagePenalty) : ZeroPageIndirect(),
        5 => ZeroPageX(),
        6 => AbsoluteY(pagePenalty),
        _ => AbsoluteX(pagePenalty),
    };

    private void Execute(byte opcode)
    {
        // ORA, AND, EOR, ADC, STA, LDA, CMP, SBC in all their modes, plus the 65C02 (zp) forms.
        if (((opcode & 3) == 1 && opcode != 0x89) || (opcode & 0x1F) == 0x12)
        {
            int operation = opcode >> 5;
            if (operation == 4)
            {
                Write(GroupOneAddress(opcode, false), A);
                return;
            }
            byte value = Read(GroupOneAddress(opcode, true));
            switch (operation)
            {
                case 0: A |= value; SetNZ(A); break;
                case 1: A &= value; SetNZ(A); break;
                case 2: A ^= value; SetNZ(A); break;
                case 3: Adc(value); break;
                case 5: A = value; SetNZ(A); break;
                case 6: Compare(A, value); break;
                default: Sbc(value); break;
            }
            return;
        }

        // RMBn / SMBn zp and BBRn / BBSn zp,rel
        if ((opcode & 0x0F) == 0x07)
        {
            ushort address = ZeroPage();
            byte mask = (byte)(1 << ((opcode >> 4) & 7));
            byte value = Read(address);
            Write(address, opcode >= 0x80 ? (byte)(value | mask) : (byte)(value & ~mask));
            return;
        }
        if ((opcode & 0x0F) == 0x0F)
        {
            byte value = Read(ZeroPage());
            bool bitSet = (value & (1 << ((opcode >> 4) & 7))) != 0;
            Branch(bitSet == (opcode >= 0x80));
            return;
        }

        ushort a;
        switch (opcode)
        {
            // Shifts and rotates
            case 0x0A: A = Asl(A); break;
            case 0x06: a = ZeroPage(); Write(a, Asl(Read(a))); break;
            case 0x16: a = ZeroPageX(); Write(a, Asl(Read(a))); break;
            case 0x0E: a = Absolute(); Write(a, Asl(Read(a))); break;
            case 0x1E: a = AbsoluteX(true); Write(a, Asl(Read(a))); break;
            case 0x4A: A = Lsr(A); break;
            case 0x46: a = ZeroPage(); Write(a, Lsr(Read(a))); break;
            case 0x56: a = ZeroPageX(); Write(a, Lsr(Read(a))); break;
            case 0x4E: a = Absolute(); Write(a, Lsr(Read(a))); break;
            case 0x5E: a = AbsoluteX(true); Write(a, Lsr(Read(a))); break;
            case 0x2A: A = Rol(A); break;
            case 0x26: a = ZeroPage(); Write(a, Rol(Read(a))); break;
            case 0x36: a = ZeroPageX(); Write(a, Rol(Read(a))); break;
            case 0x2E: a = Absolute(); Write(a, Rol(Read(a))); break;
            case 0x3E: a = AbsoluteX(true); Write(a, Rol(Read(a))); break;
            case 0x6A: A = Ror(A); break;
            case 0x66: a = ZeroPage(); Write(a, Ror(Read(a))); break;
            case 0x76: a = ZeroPageX(); Write(a, Ror(Read(a))); break;
            case 0x6E: a = Absolute(); Write(a, Ror(Read(a))); break;
            case 0x7E: a = AbsoluteX(true); Write(a, Ror(Read(a))); break;

            // Increments and decrements
            case 0x1A: A++; SetNZ(A); break;
            case 0x3A: A--; SetNZ(A); break;
            case 0xE6: a = ZeroPage(); Write(a, Inc(Read(a))); break;
            case 0xF6: a = ZeroPageX(); Write(a, Inc(Read(a))); break;
            case 0xEE: a = Absolute(); Write(a, Inc(Read(a))); break;
            case 0xFE: a = AbsoluteX(false); Write(a, Inc(Read(a))); break;
            case 0xC6: a = ZeroPage(); Write(a, Dec(Read(a))); break;
            case 0xD6: a = ZeroPageX(); Write(a, Dec(Read(a))); break;
            case 0xCE: a = Absolute(); Write(a, Dec(Read(a))); break;
            case 0xDE: a = AbsoluteX(false); Write(a, Dec(Read(a))); break;
            case 0xE8: X++; SetNZ(X); break;
            case 0xCA: X--; SetNZ(X); break;
            case 0xC8: Y++; SetNZ(Y); break;
            case 0x88: Y--; SetNZ(Y); break;

            // Loads and stores
            case 0xA2: X = Read(Immediate()); SetNZ(X); break;
            case 0xA6: X = Read(ZeroPage()); SetNZ(X); break;
            case 0xB6: X = Read(ZeroPageY()); SetNZ(X); break;
            case 0xAE: X = Read(Absolute()); SetNZ(X); break;
            case 0xBE: X = Read(AbsoluteY(true)); SetNZ(X); break;
            case 0xA0: Y = Read(Immediate()); SetNZ(Y); break;
            case 0xA4: Y = Read(ZeroPage()); SetNZ(Y); break;
            case 0xB4: Y = Read(ZeroPageX()); SetNZ(Y); break;
            case 0xAC: Y = Read(Absolute()); SetNZ(Y); break;
            case 0xBC: Y = Read(AbsoluteX(true)); SetNZ(Y); break;
            case 0x86: Write(ZeroPage(), X); break;
            case 0x96: Write(ZeroPageY(), X); break;
            case 0x8E: Write(Absolute(), X); break;
            case 0x84: Write(ZeroPage(), Y); break;
            case 0x94: Write(ZeroPageX(), Y); break;
            case 0x8C: Write(Absolute(), Y); break;
            case 0x64: Write(ZeroPage(), 0); break;
            case 0x74: Write(ZeroPageX(), 0); break;
            case 0x9C: Write(Absolute(), 0); break;
            case 0x9E: Write(AbsoluteX(false), 0); break;

            // Compares
            case 0xE0: Compare(X, Read(Immediate())); break;
            case 0xE4: Compare(X, Read(ZeroPage())); break;
            case 0xEC: Compare(X, Read(Absolute())); break;
            case 0xC0: Compare(Y, Read(Immediate())); break;
            case 0xC4: Compare(Y, Read(ZeroPage())); break;
            case 0xCC: Compare(Y, Read(Absolute())); break;

            // Bit tests
            case 0x89: SetFlag(FlagZ, (A & Read(Immediate())) == 0); break;
            case 0x24: Bit(Read(ZeroPage())); break;
            case 0x34: Bit(Read(ZeroPageX())); break;
            case 0x2C: Bit(Read(Absolute())); break;
            case 0x3C: Bit(Read(AbsoluteX(true))); break;
            case 0x04: a = ZeroPage(); Tsb(a); break;
            case 0x0C: a = Absolute(); Tsb(a); break;
            case 0x14: a = ZeroPage(); Trb(a); break;
            case 0x1C: a = Absolute(); Trb(a); break;

            // Transfers
            case 0xAA: X = A; SetNZ(X); break;
            case 0x8A: A = X; SetNZ(A); break;
            case 0xA8: Y = A; SetNZ(Y); break;
            case 0x98: A = Y; SetNZ(A); break;
            case 0xBA: X = SP; SetNZ(X); break;
            case 0x9A: SP = X; break;

            // Stack
            case 0x48: Push(A); break;
            case 0x68: A = Pull(); SetNZ(A); break;
            case 0xDA: Push(X); break;
            case 0xFA: X = Pull(); SetNZ(X); break;
            case 0x5A: Push(Y); break;
            case 0x7A: Y = Pull(); SetNZ(Y); break;
            case 0x08: Push((byte)(status | FlagB | FlagU)); break;
            case 0x28: P = Pull(); break;

            // Flags
            case 0x18: SetFlag(FlagC, false); break;
            case 0x38: SetFlag(FlagC, true); break;
            case 0x58: SetFlag(FlagI, false); break;
            case 0x78: SetFlag(FlagI, true); break;
            case 0xD8: SetFlag(FlagD, false); break;
            case 0xF8: SetFlag(FlagD, true); break;
            case 0xB8: SetFlag(FlagV, false); break;

            // Branches
            case 0x10: Branch((status & FlagN) == 0); break;
            case 0x30: Branch((status & FlagN) != 0); break;
            case 0x50: Branch((status & FlagV) == 0); break;
            case 0x70: Branch((status & FlagV) != 0); break;
            case 0x90: Branch(!Carry); break;
            case 0xB0: Branch(Carry); break;
            case 0xD0: Branch((status & FlagZ) == 0); break;
            case 0xF0: Branch((status & FlagZ) != 0); break;
            case 0x80: Branch(true); break;

            // Jumps, calls, returns
            case 0x4C: PC = FetchWord(); break;
            case 0x6C: PC = ReadWord(FetchWord()); break;
            case 0x7C: PC = ReadWord((ushort)(FetchWord() + X)); break;
            case 0x20:
            {
                ushort target = FetchWord();
                PushWord((ushort)(PC - 1));
                PC = target;
                break;
            }
            case 0x60: PC = (ushort)(PullWord() + 1); break;
            case 0x40: P = Pull(); PC = PullWord(); break;
            case 0x00:
                PC++; // BRK skips a signature byte
                EnterInterrupt(IrqVector, true);
                break;

            // WAI, STP, NOP
            case 0xCB: Waiting = true; break;
            case 0xDB: Stopped = true; break;
            case 0xEA: break;

            default:
                SkipUnusedOpcode(opcode);
                break;
        }
    }

    /// <summary>The 65C02's unused opcodes are NOPs of 1, 2 or 3 bytes.</summary>
    private void SkipUnusedOpcode(byte opcode)
    {
        int low = opcode & 0x0F;
        if (low == 0x02 || opcode == 0x44 || opcode == 0x54 || opcode == 0xD4 || opcode == 0xF4)
        {
            PC++;
        }
        else if (opcode == 0x5C || opcode == 0xDC || opcode == 0xFC)
        {
            PC += 2;
        }
        // x3 and xB: one byte, one cycle
    }

    private void Branch(bool taken)
    {
        sbyte offset = (sbyte)Fetch();
        if (!taken) return;
        ushort target = (ushort)(PC + offset);
        extraCycles += ((target ^ PC) & 0xFF00) != 0 ? 2 : 1;
        PC = target;
    }

    private byte Asl(byte value)
    {
        SetFlag(FlagC, (value & 0x80) != 0);
        value <<= 1;
        SetNZ(value);
        return value;
    }

    private byte Lsr(byte value)
    {
        SetFlag(FlagC, (value & 0x01) != 0);
        value >>= 1;
        SetNZ(value);
        return value;
    }

    private byte Rol(byte value)
    {
        int result = (value << 1) | (Carry ? 1 : 0);
        SetFlag(FlagC, (value & 0x80) != 0);
        SetNZ((byte)result);
        return (byte)result;
    }

    private byte Ror(byte value)
    {
        int result = (value >> 1) | (Carry ? 0x80 : 0);
        SetFlag(FlagC, (value & 0x01) != 0);
        SetNZ((byte)result);
        return (byte)result;
    }

    private byte Inc(byte value)
    {
        value++;
        SetNZ(value);
        return value;
    }

    private byte Dec(byte value)
    {
        value--;
        SetNZ(value);
        return value;
    }

    private void Compare(byte register, byte value)
    {
        SetFlag(FlagC, register >= value);
        SetNZ((byte)(register - value));
    }

    private void Bit(byte value)
    {
        SetFlag(FlagZ, (A & value) == 0);
        SetFlag(FlagN, (value & 0x80) != 0);
        SetFlag(FlagV, (value & 0x40) != 0);
    }

    private void Tsb(ushort address)
    {
        byte value = Read(address);
        SetFlag(FlagZ, (A & value) == 0);
        Write(address, (byte)(value | A));
    }

    private void Trb(ushort address)
    {
        byte value = Read(address);
        SetFlag(FlagZ, (A & value) == 0);
        Write(address, (byte)(value & ~A));
    }

    private void Adc(byte value)
    {
        int carry = Carry ? 1 : 0;
        if ((status & FlagD) == 0)
        {
            int sum = A + value + carry;
            SetFlag(FlagV, (~(A ^ value) & (A ^ sum) & 0x80) != 0);
            SetFlag(FlagC, sum > 0xFF);
            A = (byte)sum;
        }
        else
        {
            // Decimal mode, 65C02 style: N and Z are valid, one extra cycle.
            int low = (A & 0x0F) + (value & 0x0F) + carry;
            if (low >= 0x0A) low = ((low + 0x06) & 0x0F) + 0x10;
            int sum = (A & 0xF0) + (value & 0xF0) + low;
            int signedSum = (sbyte)(A & 0xF0) + (sbyte)(value & 0xF0) + low;
            SetFlag(FlagV, signedSum < -128 || signedSum > 127);
            if (sum >= 0xA0) sum += 0x60;
            SetFlag(FlagC, sum >= 0x100);
            A = (byte)sum;
            extraCycles++;
        }
        SetNZ(A);
    }

    private void Sbc(byte value)
    {
        int carry = Carry ? 1 : 0;
        int result = A - value + carry - 1;
        SetFlag(FlagV, ((A ^ value) & (A ^ result) & 0x80) != 0);
        SetFlag(FlagC, result >= 0);
        if ((status & FlagD) != 0)
        {
            int low = (A & 0x0F) - (value & 0x0F) + carry - 1;
            if (result < 0) result -= 0x60;
            if (low < 0) result -= 0x06;
            extraCycles++;
        }
        A = (byte)result;
        SetNZ(A);
    }
}
