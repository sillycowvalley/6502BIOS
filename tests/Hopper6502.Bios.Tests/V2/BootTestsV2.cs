using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>The BIOS built for the v2 board, booting on the emulated v2 board.</summary>
public class BootTestsV2
{
    private readonly ITestOutputHelper log;

    public BootTestsV2(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void BiosFitsTheEightKRom()
    {
        foreach (long clock in new[] { 14_000_000L, 8_000_000L })
        {
            var bios = Builds.BiosV2(clock);
            log.WriteLine($"v2 BIOS ({clock / 1_000_000} MHz): 0x{bios.Origin:X4}-0x{bios.End - 1:X4}, {bios.Size} bytes, {0xFFFA - bios.End} free");
            Assert.Equal(0xE000, bios.Origin);
            Assert.True(bios.End <= 0xFFFA);
        }
        var v1 = Builds.Bios;
        log.WriteLine($"v1 BIOS: {v1.Size} bytes, {0xFFFA - v1.End} free");
    }

    [Fact]
    public void BootShowsBannerMemoryDiskAndPrompt()
    {
        var m = new BiosMachineV2(boot: false);
        string text = m.Boot();
        log.WriteLine(text);
        Assert.StartsWith("\x1b[2J\x1b[H", text);
        Assert.Contains("SYSTEM READY\n", text);
        Assert.Contains("MEMORY 54526 BYTES FREE\n", text);   // 0x0B00-0xDFFF, one 2-byte header
        Assert.Contains("DISK 33414144 BYTES FREE\n", text);  // 65262 data sectors of 512 bytes
        Assert.EndsWith("> ", text);
        Assert.False(m.Sbc.RomEnabled);                       // running from the RAM copy
    }

    [Fact]
    public void TheRamCopyIsWriteProtected()
    {
        var m = new BiosMachineV2();
        byte before = m.Sbc.PeekRam(0xE000);
        m.Sbc.Write(0xE000, (byte)~before);
        Assert.Equal(before, m.Sbc.PeekRam(0xE000));
        Assert.Equal(Builds.BiosV2().Image[0], before);
    }

    [Fact]
    public void BootsAtTheEightMegahertzBringUpClock()
    {
        var m = new BiosMachineV2(clockHz: 8_000_000, boot: false);
        string text = m.Boot();
        Assert.Contains("DISK 33414144 BYTES FREE\n", text);
    }

    [Fact]
    public void WithoutACardTheDiskIsNotFound()
    {
        var m = new BiosMachineV2(boot: false);
        m.Sbc.CardInserted = false;
        string text = m.Boot();
        Assert.Contains("DISK NOT FOUND\n", text);
        Assert.Contains("DISK ERROR", m.Command("DIR"));
    }

    [Fact]
    public void AnUnformattedCardSaysSo()
    {
        var m = new BiosMachineV2(format: false, boot: false);
        string text = m.Boot();
        Assert.Contains("DISK NOT FORMATTED\n", text);
    }
}
