namespace Hopper6502.Emu;

/// <summary>Why <see cref="HopperSbc.RunCycles"/> returned.</summary>
public enum RunResult
{
    /// <summary>The requested cycles have run.</summary>
    Completed,

    /// <summary>The next instruction is at an address in <see cref="HopperSbc.Breakpoints"/>.</summary>
    Breakpoint,

    /// <summary>The CPU executed STP.</summary>
    Stopped,
}

/// <summary>
/// The Hopper 6502 SBC: a 65C02, RAM from 0x0000 (32K, 48K or 56K) with ROM above it,
/// a 6850 ACIA at 0xEC-0xED, a 65C22 VIA at 0xF0-0xFF, and a 24AA512 EEPROM at I2C address 0x50
/// on VIA port B (SCL = PB0, SDA = PB1, with pull-ups). The IRQ line is ACIA OR VIA.
/// Run it on one thread; <see cref="Receive(byte)"/> and <see cref="PressNmi"/> may be called from any thread.
/// </summary>
public sealed class HopperSbc : IBus
{
    /// <summary>Address of the ACIA control / status register.</summary>
    public const ushort AciaBase = 0x00EC;

    /// <summary>Address of the first VIA register (port B).</summary>
    public const ushort ViaBase = 0x00F0;

    /// <summary>The serial line speed the board's ACIA clock gives.</summary>
    public const int BaudRate = 57600;

    private readonly byte[] memory = new byte[0x10000];

    /// <summary>Creates a machine with 32, 48 or 56 KB of RAM and a CPU clock in Hz.</summary>
    public HopperSbc(int ramKilobytes = 32, long clockHz = 8_000_000)
    {
        if (ramKilobytes != 32 && ramKilobytes != 48 && ramKilobytes != 56)
        {
            throw new ArgumentOutOfRangeException(nameof(ramKilobytes), "RAM must be 32, 48 or 56 KB.");
        }
        RamSize = ramKilobytes * 1024;
        ClockHz = clockHz;

        Cpu = new Cpu65C02(this);
        Acia = new Acia6850 { CyclesPerByte = (int)(clockHz * 10 / BaudRate) };
        Via = new Via65C22();
        I2c = new I2cBus();
        Eeprom = new Eeprom24AA512();
        I2c.Attach(Eeprom);
        Via.B.Changed += UpdateI2c;
    }

    /// <summary>The CPU.</summary>
    public Cpu65C02 Cpu { get; }

    /// <summary>The serial port.</summary>
    public Acia6850 Acia { get; }

    /// <summary>The VIA (GPIO, 1 ms timer).</summary>
    public Via65C22 Via { get; }

    /// <summary>The I2C bus on VIA port B.</summary>
    public I2cBus I2c { get; }

    /// <summary>The file system EEPROM.</summary>
    public Eeprom24AA512 Eeprom { get; }

    /// <summary>Bytes of RAM, from address 0. Everything above is ROM.</summary>
    public int RamSize { get; }

    /// <summary>The first ROM address (0x8000, 0xC000 or 0xE000).</summary>
    public ushort RomStart => (ushort)RamSize;

    /// <summary>The CPU clock in Hz.</summary>
    public long ClockHz { get; }

    /// <summary>Addresses to stop at: <see cref="RunCycles"/> returns before executing an instruction at one.</summary>
    public HashSet<ushort> Breakpoints { get; } = new();

    /// <summary>Raised for each byte the firmware sends to the serial port (on the emulation thread).</summary>
    public event Action<byte>? Transmitted
    {
        add => Acia.Transmitted += value;
        remove => Acia.Transmitted -= value;
    }

    /// <summary>Copies an image into memory (normally the ROM area) at an origin.</summary>
    public void LoadRom(byte[] image, ushort origin)
    {
        if (origin + image.Length > memory.Length)
        {
            throw new ArgumentException("The image does not fit below 0x10000.", nameof(image));
        }
        image.CopyTo(memory, origin);
    }

    /// <summary>Writes memory directly, including ROM and bypassing I/O (for loaders and debuggers).</summary>
    public void Poke(ushort address, byte value) => memory[address] = value;

    /// <summary>Resets the CPU, ACIA and VIA (as the reset button does). RAM, ROM and the EEPROM are kept.</summary>
    public void Reset()
    {
        Acia.Reset();
        Via.Reset();
        UpdateIrq();
        Cpu.Reset();
    }

    /// <summary>Presses the NMI button. Thread-safe.</summary>
    public void PressNmi() => Cpu.TriggerNmi();

    /// <summary>Queues a byte typed or pasted on the host's terminal. Thread-safe.</summary>
    public void Receive(byte value) => Acia.Receive(value);

    /// <summary>Executes one instruction (or takes an interrupt) and clocks the peripherals. Returns cycles used.</summary>
    public int Step()
    {
        UpdateIrq();
        int cycles = Cpu.Step();
        Via.Tick(cycles);
        Acia.Tick(cycles);
        Eeprom.Tick(cycles);
        UpdateIrq();
        return cycles;
    }

    /// <summary>
    /// Runs for about a number of cycles. Returns early when the next instruction is at a
    /// breakpoint (not checked for the first instruction, so a run can leave a breakpoint) or
    /// the CPU has stopped.
    /// </summary>
    public RunResult RunCycles(long cycles)
    {
        long end = Cpu.Cycles + cycles;
        bool first = true;
        while (Cpu.Cycles < end)
        {
            if (Cpu.Stopped) return RunResult.Stopped;
            if (!first && Breakpoints.Count > 0 && Breakpoints.Contains(Cpu.PC)) return RunResult.Breakpoint;
            first = false;
            Step();
        }
        return Cpu.Stopped ? RunResult.Stopped : RunResult.Completed;
    }

    /// <inheritdoc/>
    public byte Read(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Read(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Read(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }

    /// <inheritdoc/>
    public void Write(ushort address, byte value)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) Via.Write(address - ViaBase, value);
            else if (address <= AciaBase + 1) Acia.Write(address - AciaBase, value);
            UpdateIrq();
            return;
        }
        if (address < RamSize) memory[address] = value; // writes to ROM are ignored
    }

    /// <inheritdoc/>
    public byte Peek(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Peek(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }

    private void UpdateIrq() => Cpu.IrqLine = Acia.Irq || Via.Irq;

    private void UpdateI2c()
    {
        byte low = Via.B.DrivenLow;
        I2c.SetMaster((low & 0x01) == 0, (low & 0x02) == 0);
        int bus = (I2c.Scl ? 0 : 0x01) | (I2c.Sda ? 0 : 0x02);
        Via.B.ExternalLow = (byte)((Via.B.ExternalLow & ~0x03) | bus);
    }
}
