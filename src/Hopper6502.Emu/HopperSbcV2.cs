namespace Hopper6502.Emu;

/// <summary>
/// The PHI2 rises the glue's wait counter counts (W) for each slow device: it loads 8 - W at the
/// first rise of a slow cycle and releases RDY at 7.
/// </summary>
public readonly record struct WaitCounts(int CompactFlash, int Uart, int Via, int Flash)
{
    /// <summary>The 3.3 V board at 8 MHz: CF 5, UART 3, VIA 2, flash reads 2.</summary>
    public static WaitCounts Board => new(5, 3, 2, 2);
}

/// <summary>
/// The Hopper 6502 SBC v2, 3.3 V (Docs/Research/Board3V3.md): a W65C02S at 8 MHz, a 512K RAM, a
/// 512K flash (SST39VF040), and in zero page a CompactFlash card (0xE0-0xE7, 8-bit True IDE, in a
/// socket on the board), a TL16C550C UART (0xE8-0xEF, 7.3728 MHz crystal, to USB through an
/// FT230XS), a W65C22S VIA (0xF0-0xFF) and the bank register (0xDF). No 24AA512: the I2C bus on
/// PB0 / PB1 goes to a header (attach devices to <see cref="HopperBoard.I2c"/>).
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
/// <item>Card detect: the socket's CD1 / CD2 pull VIA PB6 low while a card is in. With no card the
/// CF registers read 0xFF (nothing drives the bus) and writes to them are lost.</item>
/// <item>IRQ: VIA OR UART (the glue combines them). The reset button resets the CPU, the VIA, the
/// card and the bank register, not the UART (its MR is tied low); a power cycle resets it too.</item>
/// <item>Wait states per bus cycle (dummy cycles included): a CF, UART or VIA access or a flash
/// read waits W - 1 cycles (<see cref="Counts"/>): at 8 MHz the counter always sees the cycle's
/// first PHI2 rise. A slow cycle right after another waits W: the rise that ends one count clears
/// it, so the next starts a rise late. Flash writes, RAM and the bank register have none.</item>
/// </list>
/// Threading rules are <see cref="HopperBoard"/>'s.
/// </summary>
public sealed class HopperSbcV2 : HopperBoard
{
    /// <summary>The CompactFlash task file (0xE0-0xE7).</summary>
    public const ushort CompactFlashBase = 0x00E0;

    /// <summary>The UART's registers (0xE8-0xEF).</summary>
    public const ushort UartBase = 0x00E8;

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

    /// <summary>The CPU clock (8 MHz: the W65C02S's rating at 3.3 V).</summary>
    public const long ClockHzRated = 8_000_000;

    /// <summary>The serial line speed the firmware sets (divisor 4 from the 7.3728 MHz crystal).</summary>
    public const int BaudRate = 115200;

    /// <summary>VIA port B pin that switches the flash off at 0xE000 (PB7, pulled down).</summary>
    public const byte RomOffPin = 0x80;

    /// <summary>VIA port B pin the CF socket's card detect pulls low (PB6).</summary>
    public const byte CardDetectPin = 0x40;

    private readonly byte[] ram = new byte[RamSize];
    private bool lastCycleSlow;
    private bool cardInserted = true;

    /// <summary>A v2 board with a card of a number of sectors (the clock is for tests; the board runs at 8 MHz).</summary>
    public HopperSbcV2(long clockHz = ClockHzRated, int cardSectors = 65536)
        : base(clockHz, new Uart16C550(clockHz))
    {
        Card = new CompactFlash(cardSectors);
        Flash = new Sst39Flash(clockHz);
        UpdatePortB();
    }

    /// <inheritdoc/>
    public override BoardModel Model => BoardModel.V2;

    /// <summary>The serial port.</summary>
    public Uart16C550 Uart => (Uart16C550)Serial;

    /// <summary>The CompactFlash card.</summary>
    public CompactFlash Card { get; }

    /// <summary>The flash chip (the BIOS lives at its 0x0E000).</summary>
    public Sst39Flash Flash { get; }

    /// <summary>The rises the wait counter counts per device.</summary>
    public WaitCounts Counts => WaitCounts.Board;

    /// <summary>The bank register (7 bits).</summary>
    public byte Bank { get; private set; }

    /// <inheritdoc/>
    public override ushort RomStart => RomBase;

    /// <summary>True while the flash is mapped for reads at 0xE000 (PB7 low: after reset, until the firmware switches it off).</summary>
    public bool RomEnabled => (Via.B.Pins & RomOffPin) == 0;

    /// <summary>True while a card is in the socket (the default). No card: its registers read 0xFF and PB6 is high.</summary>
    public bool CardInserted
    {
        get => cardInserted;
        set { cardInserted = value; UpdatePortB(); }
    }

    /// <summary>
    /// Programs the flash (as a TL866 would, off the board) with a BIOS image that lies within
    /// 0xE000-0xFFFF: it goes to the flash at the same address (0x0E000-0x0FFFF).
    /// </summary>
    public override void LoadRom(byte[] image, ushort origin)
    {
        if (origin < RomBase || origin + image.Length > 0x10000)
        {
            throw new ArgumentException($"The v2 board boots from the flash at 0xE000-0xFFFF; this image starts at 0x{origin:X4}.", nameof(image));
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

    /// <summary>Loads the card's image from a file.</summary>
    public void LoadCard(string path) => Card.Load(path);

    /// <summary>Saves the card's image to a file.</summary>
    public void SaveCard(string path) => Card.Save(path);

    /// <inheritdoc/>
    protected override void ResetDevices()
    {
        Via.Reset();
        Card.Reset();
        Bank = 0;
        lastCycleSlow = false;
        UpdatePortB();
    }

    /// <inheritdoc/>
    protected override void PowerOnDevices()
    {
        Uart.Reset();
        Flash.Reset();
    }

    /// <inheritdoc/>
    protected override void ClearRam() => Array.Clear(ram);

    /// <inheritdoc/>
    protected override void TickDevices(int cycles)
    {
        Via.Tick(cycles);
        Uart.Tick(cycles);
        Card.Tick(cycles);
        Flash.Tick(cycles);
    }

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
        Wait(lastCycleSlow ? counted : counted - 1);
        lastCycleSlow = true;
    }

    private static bool IsIo(ushort address) => address >= CompactFlashBase && address <= 0x00FF;

    /// <summary>The rises counted for a read, or 0 for a cycle with no wait.</summary>
    private int ReadCount(ushort address)
    {
        if (IsIo(address))
        {
            WaitCounts counts = Counts;
            return address >= ViaBase ? counts.Via : address >= UartBase ? counts.Uart : counts.CompactFlash;
        }
        if (address >= RomBase) return RomEnabled ? Counts.Flash : 0;
        return address >= WindowBase && (Bank & FlashBank) != 0 ? Counts.Flash : 0;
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
        if (address >= UartBase && address < ViaBase) return Uart.Read(address - UartBase);
        if (address >= CompactFlashBase && address < UartBase)
        {
            return CardInserted ? Card.Read(address - CompactFlashBase) : (byte)0xFF;   // no card: nothing drives the bus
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
        if (IsIo(address))
        {
            WaitCounts counts = Counts;
            if (address >= ViaBase)
            {
                Slow(counts.Via);
                Via.Write(address - ViaBase, value);
            }
            else if (address >= UartBase)
            {
                Slow(counts.Uart);
                Uart.Write(address - UartBase, value);
            }
            else
            {
                Slow(counts.CompactFlash);
                if (CardInserted) Card.Write(address - CompactFlashBase, value);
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
            if (address >= UartBase) return Uart.Peek(address - UartBase);
            return CardInserted ? PeekCard(address - CompactFlashBase) : (byte)0xFF;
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

    private byte PeekCard(int register) => register switch
    {
        CompactFlash.RegData => 0xFF,                               // reading data would move the transfer on
        CompactFlash.RegError => Card.Error,
        CompactFlash.RegCount => Card.Count,
        CompactFlash.RegLba0 => Card.Lba0,
        CompactFlash.RegLba1 => Card.Lba1,
        CompactFlash.RegLba2 => Card.Lba2,
        CompactFlash.RegDevice => Card.Device,
        _ => Card.Status,
    };

    /// <inheritdoc/>
    protected override void UpdatePortB()
    {
        base.UpdatePortB();
        byte external = (byte)(Via.B.ExternalLow & ~(RomOffPin | CardDetectPin));
        if ((Via.B.Direction & RomOffPin) == 0) external |= RomOffPin;      // the pull-down wins only while PB7 is an input
        if (cardInserted) external |= CardDetectPin;                         // the card grounds CD1 / CD2
        Via.B.ExternalLow = external;
    }
}
