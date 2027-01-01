namespace Hopper6502.Emu;

/// <summary>
/// The PHI2 rises GAL 2 counts (W) for each slow device: the count it loads is 8 - W, and it
/// releases RDY at 7. The FAST jumper (J1) picks one of two sets.
/// </summary>
public readonly record struct WaitCounts(int CompactFlash, int Uart, int Via, int Rom)
{
    /// <summary>The FAST jumper fitted (the counts for 10 MHz and up, also safe at 8 MHz): CF 4, UART 3, VIA 2, ROM 4.</summary>
    public static WaitCounts FastFitted => new(4, 3, 2, 4);

    /// <summary>The FAST jumper open (8 MHz only): CF 5, UART 3, VIA 2, ROM 2.</summary>
    public static WaitCounts FastOpen => new(5, 3, 2, 2);
}

/// <summary>
/// The Hopper 6502 SBC v2 (Boards/HopperSBCv2/HopperSBCv2.md): a W65C02S at 14 MHz (8 MHz for
/// bring-up), two 32K RAMs (0x0000-0xFFFF), an AT28C64B 8K ROM at 0xE000, and in zero page a
/// CompactFlash card (0xE0-0xE7, 8-bit True IDE through a CF-to-IDE-44 adapter), a TL16C550C UART
/// (0xE8-0xEF, 1.8432 MHz crystal) and a W65C22S VIA (0xF0-0xFF). The I2C bus on
/// PB0 / PB1 goes to a header (attach devices to <see cref="HopperBoard.I2c"/>).
/// <list type="bullet">
/// <item>ROM: at reset VIA PB7 is an input and a pull-down holds it low (ROMOFF low): reads of
/// 0xE000-0xFFFF come from the ROM, writes go to the RAM underneath. Once the firmware drives PB7
/// high the RAM copy is read instead and writes there are ignored (write-protected). Reset brings
/// the ROM back.</item>
/// <item>No card detect: the adapter has no card-detect line, and PB2-PB6 are free pins. With no
/// card in the adapter the CF registers read 0xFF (nothing drives the bus) and writes to them are
/// lost.</item>
/// <item>IRQ: VIA OR UART (GAL 2 combines them), and on the v3 board a card's. The reset button resets the CPU, the VIA and the
/// card, not the UART (its MR is tied low); a power cycle resets it too.</item>
/// <item>Wait states, as GAL 2 counts them per bus cycle (dummy cycles included): a CF, UART or VIA
/// access or a ROM read waits W cycles (<see cref="Counts"/>) when the bus cycle before it was also
/// slow (the rise that ends DONE clears the count, so the next one starts a rise late), else W - 1
/// when GAL 2 sees the cycle's first PHI2 rise (<see cref="FirstRiseCounted"/>) and W when it does
/// not. <see cref="HopperBoard.Cycles"/> is true to the board; the devices see the wait cycles too.</item>
/// <item>With <see cref="Slots"/> it is the v3 board (Boards/HopperSBCv3/HopperSBCv3.md): v2 with card
/// slots, whose window hides the ROM and the RAM at 0xE000-0xE01F, and has a wait counter of its own.</item>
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

    /// <summary>The board's name.</summary>
    public const string BoardName = "Hopper 6502 SBC v2";

    /// <summary>The name of the board with card slots.</summary>
    public const string V3BoardName = "Hopper 6502 SBC v3";

    /// <summary>The ROM's size (an AT28C64B).</summary>
    public const int RomSize = 0x2000;

    /// <summary>
    /// The CPU clock the board runs at: a 14.7456 MHz can (the author's board; above the W65C02S's
    /// 14 MHz rating, HopperSBCv2.md, Slower parts). The BIOS build for it is CPU_14MHZ.
    /// </summary>
    public const long FastClockHz = 14_745_600;

    /// <summary>A 16 MHz can: past the W65C02S's 14 MHz rating and every datasheet margin (HopperSBCv2.md, Timing at 16 MHz).</summary>
    public const long OverclockHz = 16_000_000;

    /// <summary>A clock in MHz as the IDE shows it: "14.7456", "10", "8".</summary>
    public static string Megahertz(long clockHz) => (clockHz / 1e6).ToString("0.####", System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>The bring-up clock (an 8 MHz oscillator in the same socket).</summary>
    public const long BringUpClockHz = 8_000_000;

    /// <summary>The clock for slower GALs or SRAMs (a 10 MHz oscillator; HopperSBCv2.md, Slower parts).</summary>
    public const long SlowPartsClockHz = 10_000_000;

    /// <summary>The serial line speed the firmware sets (divisor 1 from the 1.8432 MHz crystal).</summary>
    public const int BaudRate = 115200;

    /// <summary>VIA port B pin that switches the ROM off (PB7, pulled down).</summary>
    public const byte RomOffPin = 0x80;

    /// <summary>
    /// The fastest clock at which GAL 2 is sure to see a slow cycle's first PHI2 rise: GAL 1's
    /// /SLOW arrives 37.5 ns into the cycle at the slowest corner, so PHI2's low half must be longer.
    /// </summary>
    public const long FirstRiseClockHz = 13_333_333;

    private readonly byte[] ram = new byte[0x10000];
    private readonly byte[] rom = new byte[RomSize];
    private bool lastCycleSlow;
    private bool lastCycleCard;

    /// <summary>
    /// A v2 board at a clock (14 MHz, or 8 MHz for bring-up) with a card of a number of sectors,
    /// and the FAST jumper fitted (the board's default) or open. With card slots it is the v3 board.
    /// </summary>
    public HopperSbcV2(long clockHz = FastClockHz, int cardSectors = 65536, bool fastJumper = true, CardSlots? slots = null)
        : base(clockHz, new Uart16C550(clockHz))
    {
        Card = new CompactFlash(cardSectors);
        FastJumper = fastJumper;
        Slots = slots;
        FirstRiseCounted = clockHz <= FirstRiseClockHz;
        Array.Fill(rom, (byte)0xFF);
        UpdatePortB();
        PowerOnRam(ram);
    }

    /// <inheritdoc/>
    public override string Name => Slots is null ? BoardName : V3BoardName;

    /// <summary>The v3 board's card slots, or null on the v2 board, which has none.</summary>
    public CardSlots? Slots { get; }

    /// <summary>The serial port.</summary>
    public Uart16C550 Uart => (Uart16C550)Serial;

    /// <summary>The CompactFlash card.</summary>
    public CompactFlash Card { get; }

    /// <summary>True with the FAST jumper (J1) fitted: the 14 MHz wait counts. May be changed between runs.</summary>
    public bool FastJumper { get; set; }

    /// <summary>The rises GAL 2 counts per device, from <see cref="FastJumper"/>.</summary>
    public WaitCounts Counts => FastJumper ? WaitCounts.FastFitted : WaitCounts.FastOpen;

    /// <summary>
    /// True when GAL 2 sees the first PHI2 rise of a slow cycle that follows a fast one, which saves
    /// that cycle a wait: always at 8 MHz; at 14 MHz only with a fast GAL 1 and GAL 2, so false there
    /// by default (the slowest corner, as TTLSim simulates the board). May be changed between runs.
    /// </summary>
    public bool FirstRiseCounted { get; set; }

    /// <inheritdoc/>
    public override ushort RomStart => RomBase;

    /// <summary>The ROM chip's 8K.</summary>
    public byte[] Rom => rom;

    /// <summary>True while the ROM is mapped for reads at 0xE000 (PB7 low: after reset, until the firmware switches it off).</summary>
    public bool RomEnabled => (Via.B.Pins & RomOffPin) == 0;

    /// <summary>True while a card is in the adapter (the default). No card: its registers read 0xFF.</summary>
    public bool CardInserted { get; set; } = true;

    /// <summary>True while U2 (the RAM at 0x0000-0x7FFF) is in its socket (the default). Bring-up stages run without it.</summary>
    public bool LowRamFitted { get; set; } = true;

    /// <summary>True while U3 (the RAM at 0x8000-0xFFFF) is in its socket (the default). Bring-up stages run without it.</summary>
    public bool HighRamFitted { get; set; } = true;

    /// <summary>True while U8 (the UART) is in its socket (the default). Bring-up stages run without it.</summary>
    public bool UartFitted { get; set; } = true;

    /// <summary>The last byte on the data bus: what a read of an empty socket returns, as the bus holds it.</summary>
    private byte busValue = 0xFF;

    private bool RamFitted(ushort address) => address < 0x8000 ? LowRamFitted : HighRamFitted;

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
        Via.Reset();
        Card.Reset();
        Slots?.Reset();
        lastCycleSlow = false;
        lastCycleCard = false;
        UpdatePortB();
    }

    /// <inheritdoc/>
    protected override void PowerOnDevices() => Uart.Reset();

    /// <inheritdoc/>
    protected override void ClearRam() => PowerOnRam(ram);

    /// <inheritdoc/>
    protected override void TickDevices(int cycles)
    {
        Via.Tick(cycles);
        Uart.Tick(cycles);
        Card.Tick(cycles);
        Slots?.Tick(cycles);
    }

    /// <inheritdoc/>
    protected override bool IrqAsserted => base.IrqAsserted || Slots is { Irq: true };

    /// <inheritdoc/>
    protected override long CyclesToNextEvent() => Math.Min(Via.CyclesToNextEvent, Math.Min(Math.Min(Uart.CyclesToNextEvent, Card.CyclesToNextEvent), Slots?.CyclesToNextEvent ?? long.MaxValue));

    /// <summary>A bus cycle GAL 2 holds for <paramref name="counted"/> rises (see the class remarks).</summary>
    private void Slow(int counted)
    {
        NoteSideEffect();
        Wait(lastCycleSlow || !FirstRiseCounted ? counted : counted - 1);
        lastCycleSlow = true;
        lastCycleCard = false;
    }

    private bool InWindow(ushort address) => Slots is not null && CardSlots.Contains(address);

    /// <summary>A bus cycle in the card window, held by U11, whose counter is GAL 2's over again.</summary>
    private void SlowCard(ushort address)
    {
        NoteSideEffect();
        int counted = CardSlots.Count(address - CardSlots.WindowBase);
        Wait(lastCycleCard || !FirstRiseCounted ? counted : counted - 1);
        lastCycleCard = true;
        lastCycleSlow = false;
    }

    /// <summary>A bus cycle no wait counter holds.</summary>
    private void Fast()
    {
        lastCycleSlow = false;
        lastCycleCard = false;
    }

    /// <summary>The rises GAL 2 counts for a read at an address, or 0 for a cycle with no wait (RAM).</summary>
    private int ReadCount(ushort address)
    {
        if (address >= CompactFlashBase && address <= 0x00FF)
        {
            WaitCounts counts = Counts;
            return address >= ViaBase ? counts.Via : address >= UartBase ? counts.Uart : counts.CompactFlash;
        }
        return address >= RomBase && RomEnabled ? Counts.Rom : 0;
    }

    /// <inheritdoc/>
    public override byte Read(ushort address) => busValue = ReadBus(address);

    private byte ReadBus(ushort address)
    {
        if (InWindow(address))
        {
            SlowCard(address);
            return Slots!.Read(address - CardSlots.WindowBase);
        }
        int counted = ReadCount(address);
        if (counted == 0)
        {
            Fast();
            if (RamFitted(address)) return ram[address];
            NoteSideEffect();
            return busValue;
        }
        Slow(counted);
        if (address >= ViaBase && address <= 0x00FF) return Via.Read(address - ViaBase);
        if (address >= UartBase && address < ViaBase) return UartFitted ? Uart.Read(address - UartBase) : busValue;
        if (address >= CompactFlashBase && address < UartBase)
        {
            return CardInserted ? Card.Read(address - CompactFlashBase) : (byte)0xFF;   // no card: nothing drives the bus
        }
        return rom[address - RomBase];
    }

    /// <inheritdoc/>
    public override void Idle(ushort address)
    {
        if (InWindow(address))
        {
            busValue = ReadBus(address);        // a dummy read is a read to a card
            return;
        }
        int counted = ReadCount(address);
        if (counted == 0) Fast();
        else Slow(counted);
    }

    /// <inheritdoc/>
    public override void Write(ushort address, byte value)
    {
        NoteSideEffect();
        busValue = value;
        if (InWindow(address))
        {
            SlowCard(address);
            Slots!.Write(address - CardSlots.WindowBase, value);
            UpdateIrq();
            return;
        }
        if (address >= CompactFlashBase && address <= 0x00FF)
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
                if (UartFitted) Uart.Write(address - UartBase, value);
            }
            else
            {
                Slow(counts.CompactFlash);
                if (CardInserted) Card.Write(address - CompactFlashBase, value);
            }
            UpdateIrq();
            return;
        }
        Fast();                                                     // RAM, also under the ROM: no wait
        if (address >= RomBase && !RomEnabled) return;              // the BIOS's RAM copy is write-protected
        if (RamFitted(address)) ram[address] = value;
    }

    /// <inheritdoc/>
    public override byte Peek(ushort address)
    {
        if (address >= CompactFlashBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            if (address >= UartBase) return Uart.Peek(address - UartBase);
            return CardInserted ? PeekCard(address - CompactFlashBase) : (byte)0xFF;
        }
        if (InWindow(address)) return Slots!.Peek(address - CardSlots.WindowBase);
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
        byte external = (byte)(Via.B.ExternalLow & ~RomOffPin);
        if ((Via.B.Direction & RomOffPin) == 0) external |= RomOffPin;      // the pull-down wins only while PB7 is an input
        Via.B.ExternalLow = external;
    }
}
