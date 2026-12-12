namespace Hopper6502.Emu;

/// <summary>
/// A CompactFlash card in True IDE mode, seen through its eight task-file registers
/// (/CS0 with address lines A0-A2; /CS1 is not used): the v2 board's disk, at 0xE0-0xE7 in
/// <see cref="HopperSbcV2"/>.
/// The card holds a disk image of 512-byte sectors addressed by 28-bit LBA.
/// Supported commands: IDENTIFY DEVICE, READ SECTORS, WRITE SECTORS, SET FEATURES
/// (0x01 enables 8-bit transfers, 0x81 disables them) and a few that just succeed.
/// Until 8-bit mode is enabled the data register moves 16-bit words of which an 8-bit host
/// sees only the low byte, as on the real bus, so a BIOS that forgets SET FEATURES loses data.
/// </summary>
public sealed class CompactFlash
{
    /// <summary>Bytes per sector.</summary>
    public const int SectorSize = 512;

    /// <summary>Register offsets (A2-A0).</summary>
    public const int RegData = 0, RegError = 1, RegFeature = 1, RegCount = 2,
        RegLba0 = 3, RegLba1 = 4, RegLba2 = 5, RegDevice = 6, RegStatus = 7, RegCommand = 7;

    /// <summary>Status register bits.</summary>
    public const byte StatusBusy = 0x80, StatusReady = 0x40, StatusSeek = 0x10, StatusDrq = 0x08, StatusError = 0x01;

    /// <summary>Error register bits.</summary>
    public const byte ErrorAbort = 0x04, ErrorIdNotFound = 0x10;

    /// <summary>Commands.</summary>
    public const byte CmdReadSectors = 0x20, CmdWriteSectors = 0x30, CmdIdentify = 0xEC, CmdSetFeatures = 0xEF;

    private enum Transfer { None, Read, Write }

    private readonly byte[] buffer = new byte[SectorSize];
    private Transfer transfer;
    private int position;
    private int sectorsLeft;
    private uint lba;
    private long busyCycles;
    private long lateCycles;
    private bool pendingRead;

    /// <summary>Creates a card of a number of sectors (default 32 MB), erased to zero.</summary>
    public CompactFlash(int sectors = 65536)
    {
        if (sectors <= 0) throw new ArgumentOutOfRangeException(nameof(sectors));
        Image = new byte[(long)sectors * SectorSize];
        Reset();
    }

    /// <summary>The disk image: sector n is bytes n * 512 to n * 512 + 511.</summary>
    public byte[] Image { get; private set; }

    /// <summary>Number of sectors on the card.</summary>
    public int Sectors => Image.Length / SectorSize;

    /// <summary>True when 8-bit transfers have been enabled with SET FEATURES 0x01.</summary>
    public bool EightBit { get; private set; }

    /// <summary>
    /// CPU cycles the card stays busy after a command, and before each further sector of a
    /// multi-sector read or after each sector written (default 0 = instant).
    /// </summary>
    public long BusyCyclesPerSector { get; set; }

    /// <summary>Sectors read and written since creation (for tests and benchmarks).</summary>
    public int SectorsRead { get; private set; }

    /// <summary>Sectors written since creation.</summary>
    public int SectorsWritten { get; private set; }

    /// <summary>Feature register (as last written).</summary>
    public byte Feature { get; private set; }

    /// <summary>Sector count register (0 means 256).</summary>
    public byte Count { get; private set; }

    /// <summary>LBA bits 0-7.</summary>
    public byte Lba0 { get; private set; }

    /// <summary>LBA bits 8-15.</summary>
    public byte Lba1 { get; private set; }

    /// <summary>LBA bits 16-23.</summary>
    public byte Lba2 { get; private set; }

    /// <summary>Device / head register: bit 6 = LBA mode, bits 0-3 = LBA bits 24-27.</summary>
    public byte Device { get; private set; }

    /// <summary>Error register.</summary>
    public byte Error { get; private set; }

    private byte status;

    /// <summary>The status register (without side effects).</summary>
    public byte Status => lateCycles > 0 ? (byte)(StatusReady | StatusSeek) : busyCycles > 0 || StuckBusy ? StatusBusy : status;

    /// <summary>
    /// For tests of timing: after a read, write or identify command, and after a written sector,
    /// the card goes on showing a plain "ready" status (no BSY, no DRQ) for this many cycles
    /// before it shows what it does, as a real card may (ATA allows 400 ns). 0: at once.
    /// </summary>
    public long LateCycles { get; set; }

    /// <summary>
    /// For tests of failures: the next READ or WRITE SECTORS fails with this error register
    /// value (and the status's error bit), then the card works again. 0: none.
    /// </summary>
    public byte FailNext { get; set; }

    /// <summary>For tests of failures: the card reports busy for as long as this is set.</summary>
    public bool StuckBusy { get; set; }

    /// <summary>Hardware reset (/RESET): registers to their power-on values, 16-bit transfers.</summary>
    public void Reset()
    {
        transfer = Transfer.None;
        pendingRead = false;
        busyCycles = 0;
        lateCycles = 0;
        EightBit = false;
        Feature = 0; Count = 1; Lba0 = 1; Lba1 = 0; Lba2 = 0; Device = 0; Error = 1;
        status = StatusReady | StatusSeek;
    }

    /// <summary>Loads a disk image (its length is rounded up to whole sectors).</summary>
    public void Load(string path) => Load(File.ReadAllBytes(path));

    /// <summary>Loads a disk image from its bytes (rounded up to whole sectors).</summary>
    public void Load(byte[] bytes) => Image = Pad(bytes);

    /// <summary>Saves the disk image.</summary>
    public void Save(string path) => File.WriteAllBytes(path, Image);

    private static byte[] Pad(byte[] bytes)
    {
        int sectors = Math.Max(1, (bytes.Length + SectorSize - 1) / SectorSize);
        if (bytes.Length == sectors * SectorSize) return bytes;
        var image = new byte[sectors * SectorSize];
        bytes.CopyTo(image, 0);
        return image;
    }

    /// <summary>Cycles until a busy card finishes. A <see cref="Tick"/> of fewer cycles only counts.</summary>
    public long CyclesToNextEvent => lateCycles > 0 ? lateCycles : busyCycles > 0 ? busyCycles : long.MaxValue;

    /// <summary>Advances time, to end a busy period.</summary>
    public void Tick(int cycles)
    {
        if (lateCycles > 0)
        {
            lateCycles -= cycles;
            if (lateCycles >= 0) return;
            cycles = (int)-lateCycles;
            lateCycles = 0;
        }
        if (busyCycles <= 0) return;
        busyCycles -= cycles;
        if (busyCycles > 0) return;
        busyCycles = 0;
        if (pendingRead)
        {
            pendingRead = false;
            LoadSector();
        }
    }

    /// <summary>Reads a register (offset 0-7). Reading the data register moves the transfer on.</summary>
    public byte Read(int register)
    {
        switch (register & 7)
        {
            case RegData: return ReadData();
            case RegError: return Error;
            case RegCount: return Count;
            case RegLba0: return Lba0;
            case RegLba1: return Lba1;
            case RegLba2: return Lba2;
            case RegDevice: return Device;
            default: return Status;
        }
    }

    /// <summary>Writes a register (offset 0-7). Writing the command register starts a command.</summary>
    public void Write(int register, byte value)
    {
        switch (register & 7)
        {
            case RegData: WriteData(value); break;
            case RegFeature: Feature = value; break;
            case RegCount: Count = value; break;
            case RegLba0: Lba0 = value; break;
            case RegLba1: Lba1 = value; break;
            case RegLba2: Lba2 = value; break;
            case RegDevice: Device = value; break;
            default: Command(value); break;
        }
    }

    private void Command(byte command)
    {
        if (busyCycles > 0 || lateCycles > 0) return;   // ignored while busy, as on a real drive
        transfer = Transfer.None;
        if (command is CmdReadSectors or CmdReadSectors + 1 or CmdWriteSectors or CmdWriteSectors + 1 or CmdIdentify)
            lateCycles = LateCycles;
        Error = 0;
        status = StatusReady | StatusSeek;
        lba = (uint)(Lba0 | Lba1 << 8 | Lba2 << 16 | (Device & 0x0F) << 24);
        sectorsLeft = Count == 0 ? 256 : Count;
        switch (command)
        {
            case CmdIdentify:
                Identify();
                StartRead();
                break;
            case CmdReadSectors:
            case CmdReadSectors + 1:
                if (!InRange() || Failed()) return;
                if (BusyCyclesPerSector > 0) { pendingRead = true; busyCycles = BusyCyclesPerSector; }
                else LoadSector();
                break;
            case CmdWriteSectors:
            case CmdWriteSectors + 1:
                if (!InRange() || Failed()) return;
                transfer = Transfer.Write;
                position = 0;
                status |= StatusDrq;
                break;
            case CmdSetFeatures:
                if (Feature == 0x01) EightBit = true;
                else if (Feature == 0x81) EightBit = false;
                else if (Feature != 0x02 && Feature != 0x82 && Feature != 0x55 && Feature != 0xAA) Abort();
                break;
            case 0x91:                           // INITIALIZE DEVICE PARAMETERS
            case 0xE0: case 0xE1: case 0xE5:     // STANDBY IMMEDIATE, IDLE IMMEDIATE, CHECK POWER MODE
            case 0xE7:                           // FLUSH CACHE
                break;
            default:
                Abort();
                break;
        }
    }

    private bool InRange()
    {
        if ((Device & 0x40) != 0 && lba + (uint)sectorsLeft <= (uint)Sectors) return true;
        Error = ErrorIdNotFound;                 // CHS addressing is not modelled
        status = StatusReady | StatusSeek | StatusError;
        return false;
    }

    private bool Failed()
    {
        if (FailNext == 0) return false;
        Error = FailNext;
        FailNext = 0;
        status = StatusReady | StatusSeek | StatusError;
        return true;
    }

    private void Abort()
    {
        Error = ErrorAbort;
        status = StatusReady | StatusSeek | StatusError;
    }

    private void LoadSector()
    {
        Array.Copy(Image, lba * SectorSize, buffer, 0, SectorSize);
        SectorsRead++;
        StartRead();
    }

    private void StartRead()
    {
        transfer = Transfer.Read;
        position = 0;
        status = StatusReady | StatusSeek | StatusDrq;
    }

    private byte ReadData()
    {
        if (transfer != Transfer.Read) return 0xFF;
        byte value = buffer[position];
        position += EightBit ? 1 : 2;            // 16-bit mode: the high byte is on D8-D15, unseen
        if (position < SectorSize) return value;
        transfer = Transfer.None;
        status = StatusReady | StatusSeek;
        if (--sectorsLeft > 0)
        {
            lba++;
            if (BusyCyclesPerSector > 0) { pendingRead = true; busyCycles = BusyCyclesPerSector; }
            else LoadSector();
        }
        return value;
    }

    private void WriteData(byte value)
    {
        if (transfer != Transfer.Write) return;
        buffer[position] = value;
        if (!EightBit && position + 1 < SectorSize) buffer[position + 1] = 0;   // D8-D15 float; model as 0
        position += EightBit ? 1 : 2;
        if (position < SectorSize) return;
        Array.Copy(buffer, 0, Image, lba * SectorSize, SectorSize);
        SectorsWritten++;
        position = 0;
        if (--sectorsLeft > 0)
        {
            lba++;
            status = StatusReady | StatusSeek | StatusDrq;
        }
        else
        {
            transfer = Transfer.None;
            status = StatusReady | StatusSeek;
        }
        busyCycles = BusyCyclesPerSector;
        lateCycles = LateCycles;
    }

    private void Identify()
    {
        Array.Clear(buffer);
        void Word(int index, int value) { buffer[index * 2] = (byte)value; buffer[index * 2 + 1] = (byte)(value >> 8); }
        void Text(int index, int words, string text)
        {
            text = text.PadRight(words * 2);
            for (int i = 0; i < words; i++) { buffer[(index + i) * 2] = (byte)text[i * 2 + 1]; buffer[(index + i) * 2 + 1] = (byte)text[i * 2]; }
        }
        int total = Sectors;
        Word(0, 0x848A);                         // CompactFlash signature
        Word(1, Math.Min(16383, total / (16 * 63)));
        Word(3, 16);
        Word(6, 63);
        Word(7, total >> 16);                    // sectors per card (CF words 7-8, high word first)
        Word(8, total & 0xFFFF);
        Text(10, 10, "HOPPER0001");
        Text(23, 4, "1.0");
        Text(27, 20, "HOPPER EMULATED CF");
        Word(49, 0x0200);                        // LBA supported
        Word(60, total & 0xFFFF);                // total addressable sectors (LBA)
        Word(61, total >> 16);
    }
}
