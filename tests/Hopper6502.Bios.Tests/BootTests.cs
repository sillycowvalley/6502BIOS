using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

public class BootTests
{
    private readonly ITestOutputHelper log;

    public BootTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void BiosFitsTheEightKRom()
    {
        var bios = Builds.Bios;
        log.WriteLine($"BIOS: 0x{bios.Origin:X4}-0x{bios.End - 1:X4}, {bios.Size} bytes");
        Assert.Equal(0xE000, bios.Origin);
        Assert.True(bios.End <= 0xFFFA);
    }

    [Fact]
    public void BootShowsBannerMemoryAndPrompt()
    {
        var m = new BiosMachine(boot: false);
        string text = m.Boot();
        log.WriteLine(text);
        Assert.StartsWith("\x1b[2J\x1b[H", text);
        Assert.Contains("SYSTEM READY\n", text);
        Assert.Contains("MEMORY 54526 BYTES FREE\n", text);   // 0x0B00-0xDFFF, one 2-byte header
        Assert.Contains("EEPROM 64768 BYTES FREE\n", text);   // 253 data sectors
        Assert.EndsWith("> ", text);
    }
}
