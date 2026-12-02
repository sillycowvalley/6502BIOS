namespace Hopper6502.Emu;

/// <summary>
/// A Microchip 24AA512: 64 KB serial EEPROM with a 16-bit address (high byte first),
/// 128-byte page writes that wrap within the page, and sequential reads that run on through
/// the whole array. A write is committed at the STOP that ends it; while the write cycle
/// lasts (<see cref="WriteCycleCycles"/>, default 0 = instant) the chip does not acknowledge
/// its address, as the real part does during its 5 ms write.
/// </summary>
public sealed class Eeprom24AA512 : II2cDevice
{
    /// <summary>Size of the array in bytes.</summary>
    public const int Size = 0x10000;

    /// <summary>Size of a write page in bytes.</summary>
    public const int PageSize = 128;

    private readonly byte[] pageBuffer = new byte[PageSize];
    private readonly bool[] pageWritten = new bool[PageSize];
    private int addressBytesReceived;
    private bool dataReceived;
    private long busyCycles;

    /// <summary>Creates an erased chip (all bytes 0xFF) at a 7-bit address (0x50 with A0-A2 low).</summary>
    public Eeprom24AA512(byte address = 0x50)
    {
        Address = address;
        Array.Fill(Data, (byte)0xFF);
    }

    /// <inheritdoc/>
    public byte Address { get; }

    /// <summary>The array's contents.</summary>
    public byte[] Data { get; } = new byte[Size];

    /// <summary>The internal address pointer: where the next read or write goes.</summary>
    public ushort AddressPointer { get; private set; }

    /// <summary>How long a write cycle lasts, in CPU cycles (5 ms at 8 MHz is 40000). 0 = instant.</summary>
    public long WriteCycleCycles { get; set; }

    /// <summary>True while a write cycle is in progress.</summary>
    public bool Busy => busyCycles > 0;

    /// <summary>The number of write cycles (page writes) committed since creation.</summary>
    public int WriteCycles { get; private set; }

    /// <summary>Advances time, to end a write cycle.</summary>
    public void Tick(int cycles)
    {
        if (busyCycles > 0) busyCycles = Math.Max(0, busyCycles - cycles);
    }

    /// <summary>Loads contents from a file (up to 64 KB; bytes beyond the file stay 0xFF).</summary>
    public void Load(string path)
    {
        byte[] bytes = File.ReadAllBytes(path);
        Array.Fill(Data, (byte)0xFF);
        Array.Copy(bytes, Data, Math.Min(bytes.Length, Size));
    }

    /// <summary>Saves the 64 KB contents to a file.</summary>
    public void Save(string path) => File.WriteAllBytes(path, Data);

    /// <summary>Erases the chip to 0xFF.</summary>
    public void Erase() => Array.Fill(Data, (byte)0xFF);

    /// <inheritdoc/>
    public bool Start(bool read)
    {
        if (Busy) return false;
        // A START (even a repeated one) abandons any write not yet ended by STOP.
        addressBytesReceived = read ? 2 : 0;
        dataReceived = false;
        Array.Clear(pageWritten);
        return true;
    }

    /// <inheritdoc/>
    public bool Write(byte value)
    {
        if (addressBytesReceived == 0)
        {
            AddressPointer = (ushort)((value << 8) | (AddressPointer & 0xFF));
            addressBytesReceived = 1;
        }
        else if (addressBytesReceived == 1)
        {
            AddressPointer = (ushort)((AddressPointer & 0xFF00) | value);
            addressBytesReceived = 2;
        }
        else
        {
            int offset = AddressPointer % PageSize;
            pageBuffer[offset] = value;
            pageWritten[offset] = true;
            dataReceived = true;
            AddressPointer = (ushort)((AddressPointer & ~(PageSize - 1)) | ((offset + 1) % PageSize));
        }
        return true;
    }

    /// <inheritdoc/>
    public byte Read()
    {
        byte value = Data[AddressPointer];
        AddressPointer++;
        return value;
    }

    /// <inheritdoc/>
    public void Stop()
    {
        if (!dataReceived) return;
        int pageStart = AddressPointer & ~(PageSize - 1);
        for (int i = 0; i < PageSize; i++)
        {
            if (pageWritten[i]) Data[pageStart + i] = pageBuffer[i];
        }
        Array.Clear(pageWritten);
        dataReceived = false;
        WriteCycles++;
        busyCycles = WriteCycleCycles;
    }
}
