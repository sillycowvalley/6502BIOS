namespace Hopper6502.Emu;

/// <summary>
/// The Reggie-16 real-time clock card (TTLSim, <c>RTC_Card.md</c>) in one of the v3 board's slots: a
/// DS12885 behind two words. A write to the index word names one of the chip's 128 registers and reads
/// it into the card's latch; a read of the data word answers the latch, with 0 above it; a write there
/// goes to the register named. The behaviour is that of Ida's model of the card (TTLSim).
///
/// Registers 0-9 are the time, the alarms and the calendar, in binary or BCD and in 24 or 12 hours as
/// register B says; A holds UIP, the oscillator's bits and the rate; C reads 0; D reads 0x80 (the cell is
/// good); 14-127 are RAM. The chip keeps emulated time. While B's SET is 1 the program's copy stands
/// and the chip's own runs on; a time written then takes over when SET clears. UIP reads 1 in the last
/// 244 us of each second. The years are 2000-2099. Not modelled: the alarm and periodic interrupts
/// (the card does not wire the chip's), the square wave and daylight saving.
/// </summary>
public sealed class RtcCard : ISlotCard
{
    /// <summary>The word that names a register (write only).</summary>
    public const ushort IndexWord = 0x3FCA;

    /// <summary>The word that reads the latch and writes the register named.</summary>
    public const ushort DataWord = 0x3FCB;

    /// <summary>The card's contract: every access comes at least this long after the last write to it.</summary>
    public const int SpacingNs = 2_500;

    private const int RegA = 10, RegB = 11, RegC = 12, RegD = 13;
    private const byte SetBit = 0x80, UpdateInterrupt = 0x10, Binary = 0x04, Hours24 = 0x02;

    private readonly HopperBoard board;
    private readonly long hz;
    private readonly long spacing;
    private readonly byte[] registers = new byte[128];      // A, B, the alarms and the RAM, as written
    private DateTime time;              // the chip's time at the cycle count origin
    private int dayOfWeek;              // 1 (Sunday) to 7, at that time
    private long origin;
    private DateTime copy;              // the program's copy while SET is 1
    private int copyDay;
    private bool copyWritten;
    private int index;
    private byte latch;
    private long lastWrite;
    private bool written;

    /// <summary>A card whose chip is set and running: binary, 24 hours, as <c>date</c> leaves it.</summary>
    public RtcCard(HopperBoard board, DateTime start) : this(board)
    {
        registers[RegA] = 0x20;
        registers[RegB] = Binary | Hours24;
        time = new DateTime(2000 + start.Year % 100, start.Month, start.Day, start.Hour, start.Minute, start.Second);
        dayOfWeek = (int)time.DayOfWeek + 1;
    }

    /// <summary>A card with a new chip, never set: its registers hold noise and its oscillator is off.</summary>
    public RtcCard(HopperBoard board)
    {
        this.board = board;
        hz = board.ClockHz;
        spacing = (SpacingNs * hz + 999_999_999) / 1_000_000_000;
        var noise = new Random(HopperBoard.DefaultRamSeed);
        noise.NextBytes(registers);
        registers[RegA] &= 0x0F;
        time = new DateTime(2000, 1, 1).AddDays(noise.Next(36_525)).AddSeconds(noise.Next(86_400));
        dayOfWeek = noise.Next(1, 8);
        (copy, copyDay) = (time, dayOfWeek);        // SET may be 1 in the noise
        origin = board.Cycles;
    }

    /// <summary>False: the chip does not drive its bus (not seated, say), so every register reads 0xFF.</summary>
    public bool ChipFitted { get; set; } = true;

    /// <summary>False: the cell is flat, so register D reads 0.</summary>
    public bool CellGood { get; set; } = true;

    /// <summary>Accesses made sooner than <see cref="SpacingNs"/> after the last write to the card.</summary>
    public int Crowded { get; private set; }

    /// <summary>Values written that name no time (31 February, 25 o'clock), which the chip leaves undefined. The time stands from then.</summary>
    public int Invalid { get; private set; }

    /// <summary>The time a program would read now.</summary>
    public DateTime Time => Now().Time;

    /// <summary>A register as a read would give it now, without touching the card.</summary>
    public byte Peek(int register) => ReadChip(register & 0x7F);

    /// <inheritdoc/>
    public bool Answers(ushort address) => address is IndexWord or DataWord;

    /// <inheritdoc/>
    public ushort Read(ushort address)
    {
        if (address != DataWord) return 0;      // the index has no read: the slots' pull-downs answer
        CheckSpacing();
        return latch;
    }

    /// <inheritdoc/>
    public void Write(ushort address, ushort value)
    {
        CheckSpacing();
        written = true;
        lastWrite = board.Cycles;
        if (address == IndexWord)
        {
            index = value & 0x7F;
            latch = ReadChip(index);
        }
        else if (ChipFitted) WriteChip(index, (byte)value);
    }

    /// <summary>Nothing: the chip and its cell do not see the slots' RST.</summary>
    public void Reset() { }

    private bool Running => (registers[RegA] & 0x70) == 0x20;

    private bool Setting => (registers[RegB] & SetBit) != 0;

    private void CheckSpacing()
    {
        if (written && board.Cycles - lastWrite < spacing) Crowded++;
    }

    /// <summary>The chip's own time, its day of the week and the cycles into the second.</summary>
    private (DateTime Time, int Day, long Phase) Now()
    {
        if (!Running || Invalid > 0) return (time, dayOfWeek, 0);
        long elapsed = board.Cycles - origin;
        DateTime now = time.AddSeconds(elapsed / hz);
        int day = (dayOfWeek - 1 + (now.Date - time.Date).Days) % 7 + 1;
        if (now.Year > 2099) now = now.AddYears(-100);
        return (now, day, elapsed % hz);
    }

    private byte Encode(int value) => (registers[RegB] & Binary) != 0 ? (byte)value : (byte)(value / 10 << 4 | value % 10);

    private int Decode(int value) => (registers[RegB] & Binary) != 0 ? value : (value >> 4) * 10 + (value & 0x0F);

    private byte EncodeHour(int hour)
    {
        if ((registers[RegB] & Hours24) != 0) return Encode(hour);
        return (byte)(Encode((hour + 11) % 12 + 1) | (hour >= 12 ? 0x80 : 0));
    }

    private int DecodeHour(byte value)
    {
        if ((registers[RegB] & Hours24) != 0) return Decode(value);
        return Decode(value & 0x7F) % 12 + ((value & 0x80) != 0 ? 12 : 0);
    }

    private byte ReadChip(int register)
    {
        if (!ChipFitted) return 0xFF;
        var (now, day, phase) = Setting ? (copy, copyDay, 0L) : Now();
        switch (register)
        {
            case 0: return Encode(now.Second);
            case 2: return Encode(now.Minute);
            case 4: return EncodeHour(now.Hour);
            case 6: return (byte)day;
            case 7: return Encode(now.Day);
            case 8: return Encode(now.Month);
            case 9: return Encode(now.Year % 100);
            case RegA:
                bool updating = Running && !Setting && Invalid == 0 && phase >= hz - hz * 244 / 1_000_000;
                return (byte)(registers[RegA] & 0x7F | (updating ? 0x80 : 0));
            case RegC: return 0;
            case RegD: return (byte)(CellGood ? 0x80 : 0);
            default: return registers[register];
        }
    }

    private void WriteChip(int register, byte value)
    {
        switch (register)
        {
            case 0: case 2: case 4: case 6: case 7: case 8: case 9:
                WriteTime(register, value);
                return;
            case RegA:
                bool ran = Running;
                (time, dayOfWeek, long phase) = Now();
                registers[RegA] = (byte)(value & 0x7F);
                // the first second ends 500 ms after the oscillator starts
                origin = board.Cycles - (ran ? phase : hz / 2);
                return;
            case RegB:
                bool wasSetting = Setting;
                if (!wasSetting && (value & SetBit) != 0)
                {
                    (copy, copyDay, _) = Now();
                    copyWritten = false;
                    value = (byte)(value & ~UpdateInterrupt);
                }
                else if (wasSetting && (value & SetBit) == 0 && copyWritten) TakeUp(copy, copyDay);
                registers[RegB] = value;
                return;
            case RegC: case RegD:
                return;
            default:
                registers[register] = value;
                return;
        }
    }

    private void WriteTime(int register, byte value)
    {
        var (now, day, _) = Setting ? (copy, copyDay, 0L) : Now();
        int second = now.Second, minute = now.Minute, hour = now.Hour, date = now.Day, month = now.Month, year = now.Year - 2000;
        switch (register)
        {
            case 0: second = Decode(value & 0x7F); break;
            case 2: minute = Decode(value); break;
            case 4: hour = DecodeHour(value); break;
            case 6: day = value; break;
            case 7: date = Decode(value); break;
            case 8: month = Decode(value); break;
            case 9: year = Decode(value); break;
        }
        if (second > 59 || minute > 59 || hour > 23 || year > 99 || day is < 1 or > 7 || month is < 1 or > 12 ||
            date < 1 || date > DateTime.DaysInMonth(2000 + year, month))
        {
            (time, dayOfWeek, _) = Now();
            Invalid++;
            return;
        }
        var next = new DateTime(2000 + year, month, date, hour, minute, second);
        if (Setting)
        {
            copy = next;
            copyDay = day;
            copyWritten = true;
        }
        else TakeUp(next, day);
    }

    /// <summary>The chip counts on from a time, its second's phase kept.</summary>
    private void TakeUp(DateTime next, int day)
    {
        origin = board.Cycles - Now().Phase;
        time = next;
        dayOfWeek = day;
    }
}
