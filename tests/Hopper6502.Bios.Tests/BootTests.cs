using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>The BIOS built for the v2 board, booting on the emulated v2 board.</summary>
public class BootTests
{
    private readonly ITestOutputHelper log;

    public BootTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void BiosFitsTheEightKRom()
    {
        foreach (long clock in new[] { HopperSbcV2.OverclockHz, HopperSbcV2.FastClockHz, 10_000_000L, 8_000_000L })
        {
            var bios = Builds.Bios(clock);
            log.WriteLine($"v2 BIOS ({clock / 1_000_000} MHz): 0x{bios.Origin:X4}-0x{bios.End - 1:X4}, {bios.Size} bytes, {0xFFFA - bios.End} free");
            Assert.Equal(0xE000, bios.Origin);
            Assert.True(bios.End <= 0xFFFA);
        }
    }

    [Fact]
    public void BootShowsBannerMemoryDiskAndPrompt()
    {
        var m = new BiosMachine(boot: false);
        string text = m.Boot();
        log.WriteLine(text);
        Assert.StartsWith("\x1b[2J\x1b[H", text);
        Assert.Contains("system ready 1.17\n", text);
        Assert.Contains("memory 54526 bytes free\n", text);   // 0x0B00-0xDFFF, one 2-byte header
        Assert.Contains("disk 33389568 bytes free\n", text);  // 65214 data sectors of 512 bytes
        Assert.EndsWith("\n/ $ ", text);                    // the root, then Ken's "$"
        Assert.False(m.Sbc.RomEnabled);                       // running from the RAM copy
    }

    [Fact]
    public void TheRamCopyIsWriteProtected()
    {
        var m = new BiosMachine();
        byte before = m.Sbc.PeekRam(0xE020);
        m.Sbc.Write(0xE020, (byte)~before);
        Assert.Equal(before, m.Sbc.PeekRam(0xE020));
        Assert.Equal(Builds.Bios().Image[0x20], before);
    }

    [Fact]
    public void BootsAtTheEightMegahertzBringUpClock()
    {
        var m = new BiosMachine(clockHz: 8_000_000, boot: false);
        string text = m.Boot();
        Assert.Contains("disk 33389568 bytes free\n", text);
    }

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.OverclockHz)]
    [InlineData(10_000_000)]
    [InlineData(8_000_000)]
    public void EachClocksBuildTicksOnceAMillisecond(long clockHz)
    {
        // the build for the clock (CPU_16MHZ, CPU_14MHZ, CPU_10MHZ, CPU_8MHZ) sets VIA timer 1 to 1 ms
        var m = new BiosMachine(clockHz: clockHz, boot: false);
        Assert.Contains("disk 33389568 bytes free\n", m.Boot());
        uint Ticks() => (uint)(m.Sbc.PeekRam(0x24) | m.Sbc.PeekRam(0x25) << 8 | m.Sbc.PeekRam(0x26) << 16 | m.Sbc.PeekRam(0x27) << 24);
        uint before = Ticks();
        m.Sbc.RunCycles(clockHz);                             // one second
        Assert.InRange(Ticks() - before, 999u, 1001u);
    }

    [Fact]
    public void WithoutACardTheDiskIsNotFound()
    {
        var m = new BiosMachine(boot: false);
        m.Sbc.CardInserted = false;
        string text = m.Boot();
        Assert.Contains("disk not found\n", text);
        Assert.Contains("disk not found", m.Command("mem"));
    }

    [Fact]
    public void AnUnformattedCardSaysSo()
    {
        var m = new BiosMachine(format: false, boot: false);
        string text = m.Boot();
        Assert.Contains("disk not formatted\n", text);
        Assert.EndsWith("\n $ ", text);                     // no folder: nothing before the $

        // a program name typed meanwhile (it goes through the shell's name buffer) leaves no trace
        m.Mark();
        m.Type("abc\r");
        string after = m.WaitFor("$ ");
        Assert.EndsWith("\n $ ", after);
    }
}
