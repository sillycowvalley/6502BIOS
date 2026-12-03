using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Emu.Tests;

/// <summary>
/// The CompactFlash register model (research prototype, Docs/Research/NextBoard.md):
/// the commands a BIOS needs, 8-bit mode, errors, and what a tight 65C02 sector loop costs.
/// </summary>
public class CompactFlashTests
{
    private readonly ITestOutputHelper log;

    public CompactFlashTests(ITestOutputHelper log) { this.log = log; }

    private static CompactFlash EightBitCard(int sectors = 1024)
    {
        var cf = new CompactFlash(sectors);
        cf.Write(CompactFlash.RegFeature, 0x01);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdSetFeatures);
        return cf;
    }

    private static void Select(CompactFlash cf, uint lba, byte count)
    {
        cf.Write(CompactFlash.RegCount, count);
        cf.Write(CompactFlash.RegLba0, (byte)lba);
        cf.Write(CompactFlash.RegLba1, (byte)(lba >> 8));
        cf.Write(CompactFlash.RegLba2, (byte)(lba >> 16));
        cf.Write(CompactFlash.RegDevice, (byte)(0xE0 | (lba >> 24) & 0x0F));
    }

    private static byte[] ReadData(CompactFlash cf, int count)
    {
        var bytes = new byte[count];
        for (int i = 0; i < count; i++) bytes[i] = cf.Read(CompactFlash.RegData);
        return bytes;
    }

    [Fact]
    public void ResetGivesReadyCardInSixteenBitMode()
    {
        var cf = new CompactFlash(64);
        Assert.Equal(CompactFlash.StatusReady | CompactFlash.StatusSeek, cf.Read(CompactFlash.RegStatus));
        Assert.False(cf.EightBit);
        Assert.True(EightBitCard().EightBit);
    }

    [Fact]
    public void IdentifyReportsSignatureAndSize()
    {
        var cf = EightBitCard(20000);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdIdentify);
        Assert.True((cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusDrq) != 0);
        byte[] id = ReadData(cf, 512);
        Assert.Equal(0x848A, id[0] | id[1] << 8);
        Assert.Equal(20000, id[120] | id[121] << 8 | id[122] << 16 | id[123] << 24);
        Assert.Equal(0, cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusDrq);
    }

    [Fact]
    public void ReadsSectorsInSequence()
    {
        var cf = EightBitCard();
        for (int i = 0; i < 1024; i++) cf.Image[i + 5 * 512] = (byte)(i * 7);
        Select(cf, 5, 2);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdReadSectors);
        byte[] data = ReadData(cf, 1024);
        Assert.Equal(cf.Image.Skip(5 * 512).Take(1024), data);
        Assert.Equal(2, cf.SectorsRead);
        Assert.Equal(CompactFlash.StatusReady | CompactFlash.StatusSeek, cf.Read(CompactFlash.RegStatus));
    }

    [Fact]
    public void WritesSectors()
    {
        var cf = EightBitCard();
        Select(cf, 300, 3);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdWriteSectors);
        for (int i = 0; i < 3 * 512; i++) cf.Write(CompactFlash.RegData, (byte)(i ^ 0x5A));
        Assert.Equal(3, cf.SectorsWritten);
        for (int i = 0; i < 3 * 512; i++) Assert.Equal((byte)(i ^ 0x5A), cf.Image[300 * 512 + i]);
        Assert.Equal(0, cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusDrq);
    }

    [Fact]
    public void WithoutEightBitModeAnEightBitHostLosesHalfTheBytes()
    {
        var cf = new CompactFlash(16);
        for (int i = 0; i < 512; i++) cf.Image[i] = (byte)i;
        Select(cf, 0, 1);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdReadSectors);
        byte[] data = ReadData(cf, 256);
        Assert.Equal(Enumerable.Range(0, 256).Select(i => (byte)(i * 2)), data);
    }

    [Fact]
    public void SectorBeyondTheCardIsAnError()
    {
        var cf = EightBitCard(100);
        Select(cf, 99, 2);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdReadSectors);
        Assert.True((cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusError) != 0);
        Assert.Equal(CompactFlash.ErrorIdNotFound, cf.Read(CompactFlash.RegError));
    }

    [Fact]
    public void UnknownCommandAborts()
    {
        var cf = EightBitCard();
        cf.Write(CompactFlash.RegCommand, 0x42);
        Assert.True((cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusError) != 0);
        Assert.Equal(CompactFlash.ErrorAbort, cf.Read(CompactFlash.RegError));
    }

    [Fact]
    public void BusyUntilTheCardIsReady()
    {
        var cf = EightBitCard();
        cf.BusyCyclesPerSector = 1000;
        Select(cf, 1, 1);
        cf.Write(CompactFlash.RegCommand, CompactFlash.CmdReadSectors);
        Assert.Equal(CompactFlash.StatusBusy, cf.Read(CompactFlash.RegStatus));
        cf.Tick(999);
        Assert.Equal(CompactFlash.StatusBusy, cf.Read(CompactFlash.RegStatus));
        cf.Tick(1);
        Assert.True((cf.Read(CompactFlash.RegStatus) & CompactFlash.StatusDrq) != 0);
    }

    [Fact]
    public void SaveAndLoadImage()
    {
        string path = Path.Combine(Path.GetTempPath(), $"cf-{Guid.NewGuid():N}.img");
        try
        {
            var cf = new CompactFlash(4);
            cf.Image[2047] = 0x77;
            cf.Save(path);
            var other = new CompactFlash(1);
            other.Load(path);
            Assert.Equal(4, other.Sectors);
            Assert.Equal(0x77, other.Image[2047]);
        }
        finally
        {
            File.Delete(path);
        }
    }

    /// <summary>RAM with the card's registers at 0x00E0-0x00E7 (the proposed zero-page slot).</summary>
    private sealed class CfBus : IBus
    {
        public readonly byte[] Memory = new byte[0x10000];
        public readonly CompactFlash Card;

        public CfBus(CompactFlash card) { Card = card; }

        public byte Read(ushort address) => address is >= 0xE0 and <= 0xE7 ? Card.Read(address - 0xE0) : Memory[address];

        public void Write(ushort address, byte value)
        {
            if (address is >= 0xE0 and <= 0xE7) Card.Write(address - 0xE0, value);
            else Memory[address] = value;
        }
    }

    /// <summary>
    /// A BIOS-style transfer of <paramref name="sectors"/> sectors between the card and 0x2000:
    /// one READ SECTORS / WRITE SECTORS command, then per sector a status check and two
    /// 256-byte loops of LDA CFDATA / STA (ptr),Y (or LDA (ptr),Y / STA CFDATA).
    /// </summary>
    private static byte[] TransferProgram(byte sectors, bool write)
    {
        byte[] move = write
            ? new byte[] { 0xB1, 0x10, 0x85, 0xE0 }     // LDA (0x10),Y : STA 0xE0
            : new byte[] { 0xA5, 0xE0, 0x91, 0x10 };    // LDA 0xE0 : STA (0x10),Y
        var p = new List<byte>
        {
            0xA9, 0x00, 0x85, 0x10,                     // 0200 LDA #0 : STA 0x10      ptr = 0x2000
            0xA9, 0x20, 0x85, 0x11,                     // 0204 LDA #0x20 : STA 0x11
            0xA9, sectors, 0x85, 0xE2,                  // 0208 LDA #n : STA COUNT
            0x64, 0xE3, 0x64, 0xE4, 0x64, 0xE5,         // 020C STZ LBA0, LBA1, LBA2
            0xA9, 0xE0, 0x85, 0xE6,                     // 0212 LDA #0xE0 : STA DEVICE  LBA mode
            0xA9, write ? (byte)0x30 : (byte)0x20,      // 0216 LDA #command
            0x85, 0xE7,                                 // 0218 STA COMMAND
            0xA2, sectors,                              // 021A LDX #n
            0xA5, 0xE7,                                 // 021C sector: LDA STATUS
            0x30, 0xFC,                                 // 021E BMI sector (busy)
            0x29, 0x09, 0xC9, 0x08,                     // 0220 AND #DRQ|ERR : CMP #DRQ
            0xD0, 0x18,                                 // 0224 BNE error (0x023E)
            0xA0, 0x00,                                 // 0226 LDY #0
        };
        p.AddRange(move);                               // 0228 first 256 bytes
        p.AddRange(new byte[] { 0xC8, 0xD0, 0xF9 });    // 022C INY : BNE 0228
        p.AddRange(new byte[] { 0xE6, 0x11 });          // 022F INC ptr+1
        p.AddRange(move);                               // 0231 second 256 bytes
        p.AddRange(new byte[] { 0xC8, 0xD0, 0xF9 });    // 0235 INY : BNE 0231
        p.AddRange(new byte[] { 0xE6, 0x11 });          // 0238 INC ptr+1
        p.AddRange(new byte[] { 0xCA, 0xD0, 0xDF });    // 023A DEX : BNE sector (0x021C)
        p.Add(0xDB);                                    // 023D STP  done
        p.Add(0xDB);                                    // 023E STP  error
        return p.ToArray();
    }

    private static (long Cycles, ushort StopPc) Run(CfBus bus, byte[] program)
    {
        program.CopyTo(bus.Memory, 0x0200);
        bus.Memory[0xFFFC] = 0x00;
        bus.Memory[0xFFFD] = 0x02;
        var cpu = new Cpu65C02(bus);
        cpu.Reset();
        long start = cpu.Cycles;
        while (!cpu.Stopped)
        {
            int cycles = cpu.Step();
            bus.Card.Tick(cycles);
        }
        return (cpu.Cycles - start, (ushort)(cpu.PC - 1));
    }

    [Fact]
    public void SectorLoopCostsAboutFourteenCyclesPerByte()
    {
        const byte sectors = 46;                        // CC.COM (23106 bytes) in 512-byte sectors
        var card = EightBitCard(1024);
        new Random(1).NextBytes(card.Image);
        var bus = new CfBus(card);
        var (cycles, stop) = Run(bus, TransferProgram(sectors, write: false));
        Assert.Equal(0x023D, stop);
        Assert.Equal(card.Image.Take(sectors * 512), bus.Memory.Skip(0x2000).Take(sectors * 512));
        double perSector = cycles / (double)sectors;
        log.WriteLine($"Read {sectors} sectors: {cycles:N0} cycles, {perSector:F0} per sector, {cycles / (sectors * 512.0):F2} per byte, {cycles / 8000.0:F1} ms at 8 MHz");
        Assert.InRange(perSector, 7100, 7300);

        var writeCard = EightBitCard(1024);
        var writeBus = new CfBus(writeCard);
        new Random(2).NextBytes(writeBus.Memory.AsSpan(0x2000, sectors * 512));
        var (writeCycles, writeStop) = Run(writeBus, TransferProgram(sectors, write: true));
        Assert.Equal(0x023D, writeStop);
        Assert.Equal(writeBus.Memory.Skip(0x2000).Take(sectors * 512), writeCard.Image.Take(sectors * 512));
        log.WriteLine($"Write {sectors} sectors: {writeCycles:N0} cycles, {writeCycles / (double)sectors:F0} per sector (card write time not included)");
        Assert.InRange(writeCycles / (double)sectors, 6600, 6800);
    }
}
