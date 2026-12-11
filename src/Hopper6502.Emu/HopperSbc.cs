namespace Hopper6502.Emu;

/// <summary>
/// The Hopper 6502 SBC v1 (PCB rev 12): a 65C02, RAM from 0x0000 (32K, 48K or 56K) with ROM above it,
/// a 6850 ACIA at 0xEC-0xED, a 65C22 VIA at 0xF0-0xFF, and a 24AA512 EEPROM at I2C address 0x50
/// on VIA port B (SCL = PB0, SDA = PB1, with pull-ups). The IRQ line is ACIA OR VIA. No wait states.
/// Threading rules are <see cref="HopperBoard"/>'s.
/// </summary>
public sealed class HopperSbc : HopperBoard
{
    /// <summary>Address of the ACIA control / status register.</summary>
    public const ushort AciaBase = 0x00EC;

    /// <summary>The serial line speed the board's ACIA clock gives.</summary>
    public const int BaudRate = 57600;

    private readonly byte[] memory = new byte[0x10000];

    /// <summary>Creates a machine with 32, 48 or 56 KB of RAM and a CPU clock in Hz.</summary>
    public HopperSbc(int ramKilobytes = 32, long clockHz = 8_000_000)
        : base(clockHz, new Acia6850 { CyclesPerByte = (int)(clockHz * 10 / BaudRate) })
    {
        if (ramKilobytes != 32 && ramKilobytes != 48 && ramKilobytes != 56)
        {
            throw new ArgumentOutOfRangeException(nameof(ramKilobytes), "RAM must be 32, 48 or 56 KB.");
        }
        RamSize = ramKilobytes * 1024;
        Eeprom = new Eeprom24AA512();
        I2c.Attach(Eeprom);
    }

    /// <inheritdoc/>
    public override BoardModel Model => BoardModel.V1;

    /// <summary>The serial port.</summary>
    public Acia6850 Acia => (Acia6850)Serial;

    /// <summary>The file system EEPROM.</summary>
    public Eeprom24AA512 Eeprom { get; }

    /// <summary>Bytes of RAM, from address 0. Everything above is ROM.</summary>
    public int RamSize { get; }

    /// <summary>The first ROM address (0x8000, 0xC000 or 0xE000).</summary>
    public override ushort RomStart => (ushort)RamSize;

    /// <summary>Copies an image into memory (normally the ROM area) at an origin.</summary>
    public override void LoadRom(byte[] image, ushort origin)
    {
        if (origin + image.Length > memory.Length)
        {
            throw new ArgumentException("The image does not fit below 0x10000.", nameof(image));
        }
        image.CopyTo(memory, origin);
    }

    /// <summary>Writes memory directly, including ROM and bypassing I/O (for loaders and debuggers).</summary>
    public override void Poke(ushort address, byte value) => memory[address] = value;

    /// <summary>Loads the EEPROM's contents from a file (up to 64 KB; the rest reads 0xFF).</summary>
    public void LoadEeprom(string path) => Eeprom.Load(path);

    /// <summary>Saves the EEPROM's 64 KB contents to a file.</summary>
    public void SaveEeprom(string path) => Eeprom.Save(path);

    /// <inheritdoc/>
    protected override void ResetDevices()
    {
        Acia.Reset();
        Via.Reset();
    }

    /// <inheritdoc/>
    protected override void ClearRam() => Array.Clear(memory, 0, RamSize);

    /// <inheritdoc/>
    protected override void TickDevices(int cycles)
    {
        Via.Tick(cycles);
        Acia.Tick(cycles);
        Eeprom.Tick(cycles);
    }

    /// <inheritdoc/>
    protected override long CyclesToNextEvent() => Math.Min(Via.CyclesToNextEvent, Acia.CyclesToNextEvent);

    /// <inheritdoc/>
    public override byte Read(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            NoteSideEffect();
            if (address >= ViaBase) return Via.Read(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Read(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }

    /// <inheritdoc/>
    public override void Write(ushort address, byte value)
    {
        NoteSideEffect();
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
    public override byte Peek(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Peek(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }
}
