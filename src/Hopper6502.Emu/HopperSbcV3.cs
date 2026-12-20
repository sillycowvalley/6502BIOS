namespace Hopper6502.Emu;

/// <summary>
/// The Hopper 6502 SBC v3, 3.3 V (Docs/Research/Board3V3.md, Boards/HopperSBCv3): a W65C02S at 6 MHz, a 512K RAM, a
/// 512K flash (SST39VF040) that holds the BIOS and the file system, and in zero page the expansion
/// select (0xE0-0xE7, /EXP to the 2x8 expansion header), an FT245R USB FIFO (0xE8 data, 0xE9
/// status and control, mirrored to 0xEF; <see cref="Ft245Fifo"/>), a W65C22S VIA (0xF0-0xFF) and the bank register (0xDF).
/// No CompactFlash: the I2C bus on PB0 / PB1 goes to a header (attach devices to
/// <see cref="HopperBoard.I2c"/>).
/// <list type="bullet">
/// <item>Memory: 0x0000-0xBFFF are RAM pages 0-5. 0xC000-0xDFFF is the window: the page the bank
/// register names (bits 0-5), RAM with bit 6 clear, flash with it set. 0xE000-0xFFFF is RAM page 7.
/// Bank 6 shows the RAM that is there without banking. Reset clears the register to 0.</item>
/// <item>The bank register (0x00DF) reads back its 7 bits (bit 7 reads 0); the RAM byte under it is
/// never selected.</item>
/// <item>Flash: at reset VIA PB7 is an input and a pull-down holds it low (ROMOFF low): reads of
/// 0xE000-0xFFFF come from the flash at 0x0E000-0x0FFFF, writes go to the RAM underneath. Once the
/// firmware drives PB7 high the RAM copy is read instead and writes there are ignored
/// (write-protected). In the window with bit 6 set, reads come from the flash and writes are its
/// commands (<see cref="Sst39Flash"/>).</item>
/// <item>Expansion: with nothing on the header, reads of 0xE0-0xE7 give 0xFF (the bus floats to the
/// pull-ups) and writes are lost. A device can be attached with <see cref="Expansion"/>.</item>
/// <item>IRQ: VIA OR (the FIFO has a byte AND its interrupt is enabled), in the glue. The reset
/// button resets the CPU, the VIA, the bank register and the FIFO's interrupt enable; the FIFO
/// keeps its bytes (USB powers it); a power cycle empties it.</item>
/// <item>Wait states per bus cycle (dummy cycles included): an expansion, FIFO or VIA access or a
/// flash read waits W - 1 cycles (<see cref="Counts"/>): at 6 MHz the counter always sees the cycle's
/// first PHI2 rise. A slow cycle right after another waits W: the rise that ends one count clears
/// it, so the next starts a rise late. Flash writes, RAM and the bank register have none.</item>
/// </list>
/// Threading rules are <see cref="HopperBoard"/>'s.
/// </summary>
public sealed class HopperSbcV3 : HopperBoard
{
    /// <summary>The expansion select's 8 addresses (0xE0-0xE7).</summary>
    public const ushort ExpansionBase = 0x00E0;

    /// <summary>The FIFO's registers (0xE8 data, 0xE9 status / control; A0 decoded, so 0xE8-0xEF).</summary>
    public const ushort FifoBase = 0x00E8;

    /// <summary>The bank register.</summary>
    public const ushort BankRegister = 0x00DF;

    /// <summary>The banking window (8K).</summary>
    public const ushort WindowBase = 0xC000;

    /// <summary>A page's size: the window's.</summary>
    public const int PageSize = 0x2000;

    /// <summary>The bank that shows, in the window, the RAM that is there without banking.</summary>
    public const byte NormalBank = 6;

    /// <summary>Bank register bit 6: the window shows a flash page.</summary>
    public const byte FlashBank = 0x40;

    /// <summary>Where the BIOS is read from at reset (the top 8K of the 64K map).</summary>
    public const ushort RomBase = 0xE000;

    /// <summary>The RAM's size (an IS61WV5128).</summary>
    public const int RamSize = 0x80000;

    /// <summary>The CPU clock (6 MHz: under the W65C02S's 8 MHz rating at 3.3 V, for margin).</summary>
    public const long ClockHzRated = 6_000_000;

    /// <summary>The speed the IDE's terminal is said to run at (the FIFO has no baud rate: USB sets the pace).</summary>
    public const int BaudRate = 115200;

    /// <summary>VIA port B pin that switches the flash off at 0xE000 (PB7, pulled down).</summary>
    public const byte RomOffPin = 0x80;

    private readonly byte[] ram = new byte[RamSize];
    private bool lastCycleSlow;

    /// <summary>A v3 board (the clock is for tests; the board runs at 6 MHz).</summary>
    public HopperSbcV3(long clockHz = ClockHzRated)
        : base(clockHz, new Ft245Fifo((int)(clockHz / 100_000)))
    {
        Flash = new Sst39Flash(clockHz);
        UpdatePortB();
        PowerOnRam(ram);
    }

    /// <inheritdoc/>
    public override BoardModel Model => BoardModel.V3;

    /// <summary>The serial port.</summary>
    public Ft245Fifo Fifo => (Ft245Fifo)Serial;

    /// <summary>The flash chip (the BIOS at its 0x0C000-0x0FFFF, the file system around it).</summary>
    public Sst39Flash Flash { get; }

    /// <summary>
    /// A device on the expansion header (register 0-7 for 0xE0-0xE7): read and write. Null (the
    /// default) is an empty header.
    /// </summary>
    public IExpansionDevice? Expansion { get; set; }

    /// <summary>The rises the wait counter counts per device (expansion, FIFO, VIA, flash reads): 4, 1, 1, 1 waits.</summary>
    public WaitCounts Counts => new(5, 2, 2, 2);

    /// <summary>The bank register (7 bits).</summary>
    public byte Bank { get; private set; }

    /// <inheritdoc/>
    public override ushort RomStart => RomBase;

    /// <summary>True while the flash is mapped for reads at 0xE000 (PB7 low: after reset, until the firmware switches it off).</summary>
    public bool RomEnabled => (Via.B.Pins & RomOffPin) == 0;

    /// <summary>
    /// Programs the flash (as a TL866 would, off the board) with a BIOS image that lies within
    /// 0xC000-0xFFFF: it goes to the flash at the same address (0x0C000-0x0FFFF). The BIOS's
    /// banked part is at 0xC000-0xDFFF, its fixed 8K at 0xE000.
    /// </summary>
    public override void LoadRom(byte[] image, ushort origin)
    {
        if (origin < WindowBase || origin + image.Length > 0x10000)
        {
            throw new ArgumentException($"The v3 BIOS lies in 0xC000-0xFFFF of the flash; this image starts at 0x{origin:X4}.", nameof(image));
        }
        image.CopyTo(Flash.Data, origin);
    }

    /// <summary>Loads RAM directly (a loader or test), at a 64K address (pages 0-7 as they are without banking).</summary>
    public void LoadRam(byte[] image, ushort origin)
    {
        if (origin + image.Length > 0x10000) throw new ArgumentException("The image does not fit below 0x10000.", nameof(image));
        image.CopyTo(ram, origin);
    }

    /// <summary>Reads the RAM itself at a 64K address (pages 0-7, under the I/O block and the flash too), without side effects.</summary>
    public byte PeekRam(ushort address) => ram[address];

    /// <summary>Reads the RAM itself at a physical address (0-0x7FFFF).</summary>
    public byte PeekPhysical(int address) => ram[address];

    /// <summary>Loads the flash's image (the BIOS and the files) from a file.</summary>
    public void LoadFlash(string path) => Flash.Load(path);

    /// <summary>Saves the flash's image to a file.</summary>
    public void SaveFlash(string path) => Flash.Save(path);

    /// <inheritdoc/>
    protected override void ResetDevices()
    {
        Via.Reset();
        Fifo.Reset();
        Bank = 0;
        lastCycleSlow = false;
        UpdatePortB();
    }

    /// <inheritdoc/>
    protected override void PowerOnDevices()
    {
        Fifo.PowerOn();
        Flash.Reset();
    }

    /// <inheritdoc/>
    protected override void ClearRam() => PowerOnRam(ram);

    /// <inheritdoc/>
    protected override void TickDevices(int cycles)
    {
        Via.Tick(cycles);
        Fifo.Tick(cycles);
        Flash.Tick(cycles);
    }

    /// <inheritdoc/>
    protected override long CyclesToNextEvent() => Math.Min(Via.CyclesToNextEvent, Fifo.CyclesToNextEvent);

    /// <summary>Where a CPU address goes: RAM (physical), flash (its address), or neither (-1).</summary>
    private int Physical(ushort address, out bool flash)
    {
        flash = false;
        if (address >= WindowBase && address < RomBase)
        {
            flash = (Bank & FlashBank) != 0;
            return (Bank & 0x3F) * PageSize + (address - WindowBase);
        }
        return address;
    }

    /// <summary>A bus cycle the counter holds for <paramref name="counted"/> rises (see the class remarks).</summary>
    private void Slow(int counted)
    {
        NoteSideEffect();
        Wait(lastCycleSlow ? counted : counted - 1);
        lastCycleSlow = true;
    }

    private static bool IsIo(ushort address) => address >= ExpansionBase && address <= 0x00FF;

    /// <summary>The rises counted for a read, or 0 for a cycle with no wait.</summary>
    private int ReadCount(ushort address)
    {
        if (IsIo(address))
        {
            WaitCounts counts = Counts;
            return address >= ViaBase ? counts.Via : address >= FifoBase ? counts.Uart : counts.CompactFlash;   // the expansion select
        }
        if (address >= RomBase) return RomEnabled ? Counts.Rom : 0;
        return address >= WindowBase && (Bank & FlashBank) != 0 ? Counts.Rom : 0;
    }

    /// <inheritdoc/>
    public override byte Read(ushort address)
    {
        int counted = ReadCount(address);
        if (counted == 0)
        {
            lastCycleSlow = false;
            if (address == BankRegister) return Bank;
            return ram[Physical(address, out _)];
        }
        Slow(counted);
        if (address >= ViaBase && address <= 0x00FF) return Via.Read(address - ViaBase);
        if (address >= FifoBase && address < ViaBase) return Fifo.Read(address - FifoBase);
        if (address >= ExpansionBase && address < FifoBase)
        {
            return Expansion?.Read(address - ExpansionBase) ?? 0xFF;    // empty header: the bus floats high
        }
        return Flash.Read(Physical(address, out _));
    }

    /// <inheritdoc/>
    public override void Idle(ushort address)
    {
        int counted = ReadCount(address);
        if (counted == 0) lastCycleSlow = false;
        else Slow(counted);
    }

    /// <inheritdoc/>
    public override void Write(ushort address, byte value)
    {
        NoteSideEffect();
        if (IsIo(address))
        {
            WaitCounts counts = Counts;
            if (address >= ViaBase)
            {
                Slow(counts.Via);
                Via.Write(address - ViaBase, value);
            }
            else if (address >= FifoBase)
            {
                Slow(counts.Uart);
                Fifo.Write(address - FifoBase, value);
            }
            else
            {
                Slow(counts.CompactFlash);
                Expansion?.Write(address - ExpansionBase, value);
            }
            UpdateIrq();
            return;
        }
        lastCycleSlow = false;                                      // RAM, flash writes, the register: no wait
        if (address == BankRegister)
        {
            Bank = (byte)(value & 0x7F);
            return;
        }
        if (address >= RomBase && !RomEnabled) return;              // the BIOS's RAM copy is write-protected
        int physical = Physical(address, out bool flash);
        if (flash) Flash.Write(physical, value);
        else ram[physical] = value;
    }

    /// <inheritdoc/>
    public override byte Peek(ushort address)
    {
        if (IsIo(address))
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            if (address >= FifoBase) return Fifo.Peek(address - FifoBase);
            return Expansion?.Peek(address - ExpansionBase) ?? 0xFF;
        }
        if (address == BankRegister) return Bank;
        if (address >= RomBase && RomEnabled) return Flash.Peek(address);
        int physical = Physical(address, out bool flash);
        return flash ? Flash.Peek(physical) : ram[physical];
    }

    /// <summary>Writes what the debugger sees at an address: the flash's array where the flash is read, else RAM.</summary>
    public override void Poke(ushort address, byte value)
    {
        if (address == BankRegister) { Bank = (byte)(value & 0x7F); return; }
        if (address >= RomBase && RomEnabled) { Flash.Data[address] = value; return; }
        int physical = Physical(address, out bool flash);
        if (flash) Flash.Data[physical] = value;
        else ram[physical] = value;
    }

    /// <inheritdoc/>
    protected override void UpdatePortB()
    {
        base.UpdatePortB();
        byte external = (byte)(Via.B.ExternalLow & ~RomOffPin);
        if ((Via.B.Direction & RomOffPin) == 0) external |= RomOffPin;      // the pull-down wins only while PB7 is an input
        Via.B.ExternalLow = external;
    }
}

/// <summary>A device on the v3 expansion header: 8 registers selected by /EXP (0xE0-0xE7).</summary>
public interface IExpansionDevice
{
    /// <summary>A read cycle of register 0-7.</summary>
    byte Read(int register);

    /// <summary>What a read would give, without side effects (for the debugger).</summary>
    byte Peek(int register);

    /// <summary>A write cycle to register 0-7.</summary>
    void Write(int register, byte value);
}
