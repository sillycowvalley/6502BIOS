using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V3;

/// <summary>The BIOS built for the v3 board, booting on the emulated v3 board, and its serial line.</summary>
public class BootTestsV3
{
    private readonly ITestOutputHelper log;

    public BootTestsV3(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void BiosFitsTheEightKRom()
    {
        var bios = Builds.BiosV3;
        log.WriteLine($"v3 BIOS: 0x{bios.Origin:X4}-0x{bios.End - 1:X4}, {bios.Size} bytes, {0xFFFA - bios.End} free");
        Assert.Equal(0xE000, bios.Origin);
        Assert.True(bios.End <= 0xFFFA);
    }

    [Fact]
    public void BootShowsBannerMemoryDiskAndPrompt()
    {
        var m = new BiosMachineV3(boot: false);
        string text = m.Boot();
        log.WriteLine(text);
        Assert.Contains("SYSTEM READY\n", text);
        Assert.Contains("MEMORY 54526 BYTES FREE\n", text);   // 0x0B00-0xDFFF: the window shows bank 6
        Assert.Contains("DISK 33414144 BYTES FREE\n", text);
        Assert.EndsWith("> ", text);
        Assert.False(m.Sbc.RomEnabled);
        Assert.Equal(115200, m.Sbc.Uart.BaudRate);              // divisor 4 from the 7.3728 MHz crystal
        Assert.Equal(4, m.Sbc.Uart.Divisor);
    }

    [Fact]
    public void ShellCommandsRun()
    {
        var m = new BiosMachineV3();
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        Assert.Matches("^I OK\\n", m.Command("SYSTEST INVALID", 2_000_000_000));
        Assert.Contains("SYSTEST.COM", m.Command("DIR"));
    }

    [Fact]
    public void TheV2BuildIsUnchanged()
    {
        // the ordered v2 board's BIOS: divisor 1 (1.8432 MHz crystal), no bank register, no flash calls
        var v2 = new BiosMachineV2();
        Assert.Equal(1, v2.Sbc.Uart.Divisor);
        Assert.Equal(115200, v2.Sbc.Uart.BaudRate);
        Assert.DoesNotContain(Builds.BiosV2().Symbols.Keys, k => k.StartsWith("Flash.", StringComparison.Ordinal));
    }
}
