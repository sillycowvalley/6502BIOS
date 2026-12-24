namespace Hopper6502.Emu;

/// <summary>
/// An SST39VF040 (Microchip): 512K x 8 parallel NOR flash at 3.3 V, the v2 board's ROM. Reads give
/// the array. Writes are commands, as on the chip (addresses compared on A14-A0):
/// <list type="bullet">
/// <item>Byte program: AA to 5555, 55 to 2AAA, A0 to 5555, then the byte to its address. Programming
/// only clears bits (1 to 0).</item>
/// <item>Sector erase (4K): AA, 55, 80, AA, 55 as above, then 30 to an address in the sector.
/// Block erase (64K): the same with 50. Chip erase: the same with 10 to 5555.</item>
/// <item>Software ID: AA, 55, 90 to 5555; then address 0 reads the maker (BF), address 1 the
/// device (D7); F0 anywhere, or the AA, 55, F0 sequence, returns to reading the array.</item>
/// <item>While the chip is busy (<see cref="Busy"/>) a read returns the status: DQ7 is the
/// complement of the byte's bit 7 (0 during an erase) and DQ6 toggles on each read. Commands
/// written while busy are ignored.</item>
/// </list>
/// Times are the sheet's maxima: byte program 20 us, sector or block erase 25 ms, chip erase 100 ms.
/// </summary>
public sealed class Sst39Flash
{
    /// <summary>The chip's size in bytes.</summary>
    public const int Size = 0x80000;

    /// <summary>The sector size in bytes (sector erase).</summary>
    public const int SectorSize = 0x1000;

    /// <summary>The block size in bytes (block erase).</summary>
    public const int BlockSize = 0x10000;

    /// <summary>Software ID: the maker (SST / Microchip) and the device (SST39VF040).</summary>
    public const byte MakerId = 0xBF, DeviceId = 0xD7;

    private const double ProgramSeconds = 20e-6, SectorEraseSeconds = 25e-3, ChipEraseSeconds = 100e-3;

    private readonly byte[] array = new byte[Size];
    private readonly long clockHz;
    private int step;               // 0 idle; 1 after AA; 2 after AA 55; 3 after 80; 4 after 80 AA; 5 after 80 AA 55
    private bool programNext, softwareId, toggle;
    private long busyCycles;
    private byte busyStatus;

    /// <summary>An erased chip (every byte 0xFF), timed against a CPU clock.</summary>
    public Sst39Flash(long clockHz)
    {
        this.clockHz = clockHz;
        Array.Fill(array, (byte)0xFF);
    }

    /// <summary>The array itself: what a programmer writes and reads, off the board.</summary>
    public byte[] Data => array;

    /// <summary>Programs and erases since the chip was made or loaded (to save an image only when it changed).</summary>
    public long Changes { get; private set; }

    /// <summary>Loads the array from an image file (shorter files leave the rest erased).</summary>
    public void Load(string path) => Load(File.ReadAllBytes(path));

    /// <summary>Loads the array from an image's bytes (fewer leave the rest erased).</summary>
    public void Load(byte[] bytes)
    {
        Array.Fill(array, (byte)0xFF);
        Array.Copy(bytes, array, Math.Min(bytes.Length, Size));
        Changes = 0;
    }

    /// <summary>Saves the array to an image file (512K).</summary>
    public void Save(string path) => File.WriteAllBytes(path, array);

    /// <summary>True while a program or erase is still running.</summary>
    public bool Busy => busyCycles > 0;

    /// <summary>True while software ID mode is on.</summary>
    public bool SoftwareIdMode => softwareId;

    /// <summary>Back to reading the array, as at power-up (the array keeps its contents).</summary>
    public void Reset()
    {
        step = 0;
        programNext = softwareId = false;
        busyCycles = 0;
    }

    /// <summary>Time passes.</summary>
    public void Tick(int cycles)
    {
        if (busyCycles > 0) busyCycles = Math.Max(0, busyCycles - cycles);
    }

    /// <summary>A read cycle at an address in the chip.</summary>
    public byte Read(int address)
    {
        if (Busy)
        {
            toggle = !toggle;
            return (byte)(busyStatus | (toggle ? 0x40 : 0));
        }
        if (softwareId) return (address & 1) == 0 ? MakerId : DeviceId;
        return array[address & (Size - 1)];
    }

    /// <summary>What a read would give, without toggling the status.</summary>
    public byte Peek(int address)
    {
        if (Busy) return busyStatus;
        if (softwareId) return (address & 1) == 0 ? MakerId : DeviceId;
        return array[address & (Size - 1)];
    }

    /// <summary>A write cycle: a command byte, or the byte of a program.</summary>
    public void Write(int address, byte value)
    {
        if (Busy) return;
        address &= Size - 1;
        int command = address & 0x7FFF;
        if (programNext)
        {
            programNext = false;
            array[address] &= value;
            Start(ProgramSeconds, (byte)(~value & 0x80));
            return;
        }
        if (value == 0xF0 && step != 2)                             // exit software ID, anywhere
        {
            softwareId = false;
            step = 0;
            return;
        }
        switch (step)
        {
            case 0 or 3:
                step = value == 0xAA && command == 0x5555 ? step + 1 : 0;
                break;
            case 1 or 4:
                step = value == 0x55 && command == 0x2AAA ? step + 1 : 0;
                break;
            case 2:
                step = 0;
                if (command != 0x5555) break;
                if (value == 0xA0) programNext = true;
                else if (value == 0x80) step = 3;
                else if (value == 0x90) softwareId = true;
                else if (value == 0xF0) softwareId = false;
                break;
            case 5:
                step = 0;
                if (value == 0x30) Erase(address & ~(SectorSize - 1), SectorSize, SectorEraseSeconds);
                else if (value == 0x50) Erase(address & ~(BlockSize - 1), BlockSize, SectorEraseSeconds);
                else if (value == 0x10 && command == 0x5555) Erase(0, Size, ChipEraseSeconds);
                break;
        }
    }

    private void Erase(int start, int length, double seconds)
    {
        Array.Fill(array, (byte)0xFF, start, length);
        Start(seconds, 0);
    }

    private void Start(double seconds, byte status)
    {
        Changes++;
        busyCycles = (long)Math.Ceiling(seconds * clockHz);
        busyStatus = status;
        toggle = false;
    }
}
