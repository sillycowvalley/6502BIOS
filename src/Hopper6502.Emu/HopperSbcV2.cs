namespace Hopper6502.Emu;

/// <summary>
/// Wait states (extra cycles with RDY held low) per access, as the v2 board's GAL 2 inserts them.
/// RAM never waits; ROM waits only on reads (writes to 0xE000-0xFFFF go to the RAM underneath).
/// </summary>
public readonly record struct WaitStates(int CompactFlash, int Uart, int Via, int Rom)
{
    /// <summary>The 14 MHz counts (the FAST jumper fitted): CF 6, UART 1, VIA 1, ROM 2.</summary>
    public static WaitStates Fast => new(6, 1, 1, 2);

    /// <summary>The 8 MHz bring-up counts (FAST jumper off): CF 3, UART 1, VIA 0, ROM 1.</summary>
    public static WaitStates Slow => new(3, 1, 0, 1);

    /// <summary>No wait states.</summary>
    public static WaitStates None => new(0, 0, 0, 0);

    /// <summary>
    /// The counts for a clock: <see cref="Fast"/> above 10.5 MHz (where the VIA needs its wait),
    /// <see cref="Slow"/> at or below.
    /// </summary>
    public static WaitStates For(long clockHz) => clockHz > 10_500_000 ? Fast : Slow;
}

/// <summary>
/// The Hopper 6502 SBC v2 (Docs/Research/NextBoard.md): a W65C02S at 14 MHz (8 MHz for bring-up),
/// two 32K RAMs (0x0000-0xFFFF), a 28C64 8K ROM at 0xE000, and in zero page a CompactFlash card
/// (0xE0-0xE7, 8-bit True IDE), a TL16C550C UART (0xE8-0xEF, 7.3728 MHz crystal) and a W65C22S VIA
/// (0xF0-0xFF). No 24AA512: the I2C bus on PB0 / PB1 goes to a header (attach devices to
/// <see cref="HopperBoard.I2c"/>).
/// <list type="bullet">
/// <item>ROM: at reset VIA PB7 is an input and a pull-down holds it low (ROMOFF low): reads of
/// 0xE000-0xFFFF come from the ROM, writes go to the RAM underneath. Once the firmware drives PB7
/// high the RAM copy is read instead and writes there are ignored (write-protected). Reset brings
/// the ROM back.</item>
/// <item>Card detect: /CD1 on VIA <see cref="CardDetectPin"/> (PB6), low while a card is in. With no
/// card the CF registers read 0xFF (status: busy, so a BIOS must check card detect or time out)
/// and writes to them are lost.</item>
/// <item>IRQ: VIA OR UART (GAL 2 combines them).</item>
/// <item>Wait states: each CF, UART, VIA access and each ROM read adds <see cref="Waits"/> cycles,
/// so <see cref="HopperBoard.Cycles"/> is true to the board. The devices see those cycles too.</item>
/// </list>
/// Threading rules are <see cref="HopperBoard"/>'s.
/// </summary>
public sealed class HopperSbcV2 : HopperBoard
{
    /// <summary>The CompactFlash task file (0xE0-0xE7).</summary>
    public const ushort CompactFlashBase = 0x00E0;

    /// <summary>The UART's registers (0xE8-0xEF).</summary>
    public const ushort UartBase = 0x00E8;

    /// <summary>The ROM's address.</summary>
    public const ushort RomBase = 0xE000;

    /// <summary>The ROM's size (a 28C64).</summary>
    public const int RomSize = 0x2000;

    /// <summary>The CPU clock the board is built for.</summary>
    public const long FastClockHz = 14_000_000;

    /// <summary>The bring-up clock (an 8 MHz oscillator in the same socket).</summary>
    public const long BringUpClockHz = 8_000_000;

    /// <summary>The serial line speed the firmware sets (divisor 4 from the 7.3728 MHz crystal).</summary>
    public const int BaudRate = 115200;

    /// <summary>VIA port B pin that switches the ROM off (PB7, pulled down).</summary>
    public const byte RomOffPin = 0x80;

    /// <summary>VIA port B pin the card's /CD1 is wired to (PB6, pulled up): low while a card is in.</summary>
    public const byte CardDetectPin = 0x40;

    private readonly byte[] ram = new byte[0x10000];
    private readonly byte[] rom = new byte[RomSize];
    private bool cardInserted = true;

    /// <summary>A v2 board at a clock (14 MHz, or 8 MHz for bring-up) with a card of a number of sectors.</summary>
    public HopperSbcV2(long clockHz = FastClockHz, int cardSectors = 65536)
        : base(clockHz, new Uart16C550(clockHz))
    {
        Card = new CompactFlash(cardSectors);
        Waits = WaitStates.For(clockHz);
        Array.Fill(rom, (byte)0xFF);
        UpdatePortB();
    }

    /// <inheritdoc/>
    public override BoardModel Model => BoardModel.V2;

    /// <summary>The serial port.</summary>
    public Uart16C550 Uart => (Uart16C550)Serial;

    /// <summary>The CompactFlash card.</summary>
    public CompactFlash Card { get; }

    /// <summary>The wait states GAL 2 inserts (set from the clock; may be changed between runs).</summary>
    public WaitStates Waits { get; set; }

    /// <inheritdoc/>
    public override ushort RomStart => RomBase;

    /// <summary>The ROM chip's 8K.</summary>
    public byte[] Rom => rom;

    /// <summary>True while the ROM is mapped for reads at 0xE000 (PB7 low: after reset, until the firmware switches it off).</summary>
    public bool RomEnabled => (Via.B.Pins & RomOffPin) == 0;

    /// <summary>True while a card is in the socket (the default). Card detect follows it.</summary>
    public bool CardInserted
    {
        get => cardInserted;
        set
        {
            cardInserted = value;
            UpdatePortB();
        }
    }

    /// <summary>
    /// Programs the ROM chip (as a TL866 would, off the board): the image must lie within 0xE000-0xFFFF.
    /// </summary>
    public override void LoadRom(byte[] image, ushort origin)
    {
        if (origin < RomBase || origin + image.Length > 0x10000)
        {
            throw new ArgumentException($"The v2 board's ROM is 8K at 0xE000-0xFFFF; this image starts at 0x{origin:X4}.", nameof(image));
        }
        image.CopyTo(rom, origin - RomBase);
    }

    /// <summary>Loads RAM directly (a loader or test), from an address.</summary>
    public void LoadRam(byte[] image, ushort origin)
    {
        if (origin + image.Length > ram.Length) throw new ArgumentException("The image does not fit below 0x10000.", nameof(image));
        image.CopyTo(ram, origin);
    }

    /// <summary>Writes what the debugger sees at an address: the ROM chip while it is mapped there, else RAM.</summary>
    public override void Poke(ushort address, byte value)
    {
        if (address >= RomBase && RomEnabled) rom[address - RomBase] = value;
        else ram[address] = value;
    }

    /// <summary>Reads the RAM itself (under the I/O block and the ROM too), without side effects.</summary>
    public byte PeekRam(ushort address) => ram[address];

    /// <summary>Loads the card's image from a file.</summary>
    public void LoadCard(string path) => Card.Load(path);

    /// <summary>Saves the card's image to a file.</summary>
    public void SaveCard(string path) => Card.Save(path);

    /// <inheritdoc/>
    protected override void ResetDevices()
    {
        Uart.Reset();
        Via.Reset();
        Card.Reset();
        UpdatePortB();
    }

    /// <inheritdoc/>
    protected override void ClearRam() => Array.Clear(ram);

    /// <inheritdoc/>
    protected override void TickDevices(int cycles)
    {
        Via.Tick(cycles);
        Uart.Tick(cycles);
        Card.Tick(cycles);
    }

    /// <inheritdoc/>
    public override byte Read(ushort address)
    {
        if (address >= CompactFlashBase && address <= 0x00FF)
        {
            if (address >= ViaBase)
            {
                Wait(Waits.Via);
                return Via.Read(address - ViaBase);
            }
            if (address >= UartBase)
            {
                Wait(Waits.Uart);
                return Uart.Read(address - UartBase);
            }
            Wait(Waits.CompactFlash);
            return cardInserted ? Card.Read(address - CompactFlashBase) : (byte)0xFF;   // no card: the data bus floats high
        }
        if (address >= RomBase && RomEnabled)
        {
            Wait(Waits.Rom);
            return rom[address - RomBase];
        }
        return ram[address];
    }

    /// <inheritdoc/>
    public override void Write(ushort address, byte value)
    {
        if (address >= CompactFlashBase && address <= 0x00FF)
        {
            if (address >= ViaBase)
            {
                Wait(Waits.Via);
                Via.Write(address - ViaBase, value);
            }
            else if (address >= UartBase)
            {
                Wait(Waits.Uart);
                Uart.Write(address - UartBase, value);
            }
            else
            {
                Wait(Waits.CompactFlash);
                if (cardInserted) Card.Write(address - CompactFlashBase, value);
            }
            UpdateIrq();
            return;
        }
        if (address >= RomBase && !RomEnabled) return;              // the BIOS's RAM copy is write-protected
        ram[address] = value;
    }

    /// <inheritdoc/>
    public override byte Peek(ushort address)
    {
        if (address >= CompactFlashBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            if (address >= UartBase) return Uart.Peek(address - UartBase);
            return cardInserted ? PeekCard(address - CompactFlashBase) : (byte)0xFF;
        }
        if (address >= RomBase && RomEnabled) return rom[address - RomBase];
        return ram[address];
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
        if (cardInserted) external |= CardDetectPin;                         // /CD1 is grounded by the card
        Via.B.ExternalLow = external;
    }
}
