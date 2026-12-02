using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>
/// Bit-bangs I2C through the machine's VIA registers the way the BIOS does (Kernel/Devices/I2C.asm,
/// ZEROPAGE_IO build): SCL = PB0, SDA = PB1, a line is pulled low by setting its DDRB bit with
/// the PORTB bit 0 and released by clearing the DDRB bit. RMB/SMB/BBR/BBS are read-modify-write
/// accesses to the registers, just as the CPU performs them.
/// </summary>
internal sealed class FirmwareI2c
{
    private const ushort PortB = 0xF0;
    private const ushort DdrB = 0xF2;
    private readonly HopperSbc sbc;

    public FirmwareI2c(HopperSbc sbc)
    {
        this.sbc = sbc;
    }

    private void Rmb(ushort address, int bit) => sbc.Write(address, (byte)(sbc.Read(address) & ~(1 << bit)));

    private void Smb(ushort address, int bit) => sbc.Write(address, (byte)(sbc.Read(address) | (1 << bit)));

    private bool Bbs(ushort address, int bit) => (sbc.Read(address) & (1 << bit)) != 0;

    /// <summary>I2C.Start(): START, then the address byte. Returns true on ACK.</summary>
    public bool Start(byte addressByte)
    {
        Rmb(DdrB, 0);  // SCL input (high)
        Smb(DdrB, 1);  // SDA output
        Rmb(PortB, 1); // SDA low: START
        Rmb(PortB, 0); // SCL low when it turns to output
        Smb(DdrB, 0);  // SCL output low
        return ByteOut(addressByte);
    }

    /// <summary>I2C.ByteOut(): eight bits MSB first, then sample the ACK. Returns true on ACK.</summary>
    public bool ByteOut(byte value)
    {
        Rmb(PortB, 1);
        for (int i = 0; i < 8; i++)
        {
            Smb(DdrB, 0); // clock low
            if ((value & 0x80) != 0) Rmb(DdrB, 1); // SDA released: 1
            else Smb(DdrB, 1);                     // SDA low: 0
            value <<= 1;
            Rmb(DdrB, 0); // clock high
        }
        Smb(DdrB, 0); // clock low
        Rmb(DdrB, 1); // release SDA
        Rmb(DdrB, 0); // clock high
        bool ack = !Bbs(PortB, 1);
        Smb(DdrB, 0); // clock low
        return ack;
    }

    /// <summary>I2C.Stop().</summary>
    public void Stop()
    {
        Smb(DdrB, 1); // SDA low
        Rmb(DdrB, 0); // SCL high
        Rmb(DdrB, 1); // SDA high: STOP
    }

    /// <summary>I2C.RequestFromTOPA(): read count bytes from a device, ACK all but the last.</summary>
    public byte[] RequestFrom(byte address, int count)
    {
        var result = new List<byte>();
        if (!Start((byte)((address << 1) | 1))) count = 0; // the firmware reads 0xFF bytes from a missing device; skip
        for (int n = count; n > 0; n--)
        {
            Rmb(DdrB, 1); // SDA input
            int value = 0;
            for (int i = 0; i < 8; i++)
            {
                Rmb(DdrB, 0); // SCL high
                value = (value << 1) | (Bbs(PortB, 1) ? 1 : 0);
                Smb(DdrB, 0); // SCL low
            }
            result.Add((byte)value);
            Rmb(PortB, 1);
            if (n == 1)
            {
                Rmb(DdrB, 1); // NACK
                Rmb(DdrB, 0);
                Smb(DdrB, 0);
            }
            else
            {
                Smb(DdrB, 1); // ACK
                Rmb(DdrB, 0);
                Smb(DdrB, 0);
            }
        }
        Stop();
        return result.ToArray();
    }

    /// <summary>EEPROM.copyPageToEEPROM-style write: address high, low, then data, then STOP.</summary>
    public bool WriteBytes(ushort eepromAddress, byte[] data)
    {
        bool ok = Start(0x50 << 1);
        ok &= ByteOut((byte)(eepromAddress >> 8));
        ok &= ByteOut((byte)eepromAddress);
        foreach (byte b in data) ok &= ByteOut(b);
        Stop();
        return ok;
    }

    /// <summary>EEPROM.copyProgramPage-style read: set the address (write, STOP), then RequestFrom.</summary>
    public byte[] ReadBytes(ushort eepromAddress, int count)
    {
        Start(0x50 << 1);
        ByteOut((byte)(eepromAddress >> 8));
        ByteOut((byte)eepromAddress);
        Stop();
        return RequestFrom(0x50, count);
    }

    /// <summary>I2C.Scan(): START, address, STOP. Returns true when a device acknowledges.</summary>
    public bool Scan(byte address)
    {
        bool ack = Start((byte)(address << 1));
        Stop();
        return ack;
    }
}

public class I2cEepromTests
{
    private static (HopperSbc Sbc, FirmwareI2c I2c) Make()
    {
        var sbc = new HopperSbc();
        sbc.Reset();
        return (sbc, new FirmwareI2c(sbc));
    }

    [Fact]
    public void ScanFindsOnlyTheEeprom()
    {
        var (sbc, i2c) = Make();
        Assert.True(i2c.Scan(0x50));
        Assert.False(i2c.Scan(0x51));
        Assert.False(i2c.Scan(0x3C));
        Assert.True(sbc.I2c.Scl);
        Assert.True(sbc.I2c.Sda);
    }

    [Fact]
    public void PageWriteAndRandomRead()
    {
        var (sbc, i2c) = Make();
        byte[] page = Enumerable.Range(0, 128).Select(i => (byte)(i * 3)).ToArray();
        Assert.True(i2c.WriteBytes(0x1280, page));
        Assert.Equal(page, sbc.Eeprom.Data[0x1280..0x1300]);
        Assert.Equal(0xFF, sbc.Eeprom.Data[0x1300]);
        Assert.Equal(1, sbc.Eeprom.WriteCycles);

        Assert.Equal(new byte[] { (byte)(5 * 3) }, i2c.ReadBytes(0x1285, 1));
        Assert.Equal(new[] { page[100] }, i2c.ReadBytes(0x12E4, 1));
    }

    [Fact]
    public void PageWriteWrapsWithinThePage()
    {
        var (sbc, i2c) = Make();
        Assert.True(i2c.WriteBytes(0x017E, new byte[] { 1, 2, 3, 4 }));
        Assert.Equal(1, sbc.Eeprom.Data[0x017E]);
        Assert.Equal(2, sbc.Eeprom.Data[0x017F]);
        Assert.Equal(3, sbc.Eeprom.Data[0x0100]);
        Assert.Equal(4, sbc.Eeprom.Data[0x0101]);
        Assert.Equal(0xFF, sbc.Eeprom.Data[0x0180]);
    }

    [Fact]
    public void SequentialReadCrossesPagesAndWrapsAtTheEnd()
    {
        var (sbc, i2c) = Make();
        for (int i = 0; i < Eeprom24AA512.Size; i++) sbc.Eeprom.Data[i] = (byte)(i ^ (i >> 8));

        byte[] read = i2c.ReadBytes(0x00F0, 200);
        Assert.Equal(sbc.Eeprom.Data[0x00F0..0x01B8], read);

        byte[] wrapped = i2c.ReadBytes(0xFFFE, 4);
        Assert.Equal(new[] { sbc.Eeprom.Data[0xFFFE], sbc.Eeprom.Data[0xFFFF], sbc.Eeprom.Data[0], sbc.Eeprom.Data[1] }, wrapped);
    }

    [Fact]
    public void AddressOnlyWriteDoesNotStartAWriteCycle()
    {
        var (sbc, i2c) = Make();
        i2c.ReadBytes(0x4000, 1);
        Assert.Equal(0, sbc.Eeprom.WriteCycles);
    }

    [Fact]
    public void BusyEepromNacksUntilWriteCycleEnds()
    {
        var (sbc, i2c) = Make();
        sbc.Eeprom.WriteCycleCycles = 40_000;
        Assert.True(i2c.WriteBytes(0x0000, new byte[] { 0xAA }));
        Assert.False(i2c.Scan(0x50));
        sbc.Eeprom.Tick(40_000);
        Assert.True(i2c.Scan(0x50));
        Assert.Equal(new byte[] { 0xAA }, i2c.ReadBytes(0x0000, 1));
    }

    [Fact]
    public void SaveAndLoad()
    {
        var eeprom = new Eeprom24AA512();
        eeprom.Data[0x1234] = 0x56;
        string path = Path.GetTempFileName();
        try
        {
            eeprom.Save(path);
            var other = new Eeprom24AA512();
            other.Load(path);
            Assert.Equal(eeprom.Data, other.Data);
        }
        finally
        {
            File.Delete(path);
        }
    }
}
