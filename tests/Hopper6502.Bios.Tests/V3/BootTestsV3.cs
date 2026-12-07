using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V3;

/// <summary>The BIOS built for the v3 board, booting on the emulated v3 board, and its serial line.</summary>
public class BootTestsV3
{
    private readonly ITestOutputHelper log;

    public BootTestsV3(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void BiosFitsTheEightKRomAndItsBank()
    {
        var bios = Builds.BiosV3;
        log.WriteLine($"v3 BIOS: fixed 0x{bios.FixedOrigin:X4}-0x{bios.End - 1:X4}, {0xFFFA - bios.End} free; " +
                      $"bank 0xC000-0x{bios.BankEnd - 1:X4}, {0xD6F0 - bios.BankEnd} free below the metadata");
        Assert.Equal(0xC000, bios.Origin);
        Assert.Equal(0xE000, bios.FixedOrigin);
        Assert.True(bios.End <= 0xFFFA);
        Assert.True(bios.BankEnd <= 0xD6F0);
        Assert.InRange(bios.Symbols["Disk.Entries"], 0xC000, 0xD6EF);
        Assert.InRange(bios.Symbols["Xmodem.Receive"], 0xC000, 0xD6EF);
    }

    [Fact]
    public void BootShowsBannerMemoryDiskAndPrompt()
    {
        var m = new BiosMachineV3(boot: false);
        string text = m.Boot();
        log.WriteLine(text);
        Assert.Contains("SYSTEM READY\n", text);
        Assert.Contains("MEMORY 54526 BYTES FREE\n", text);   // 0x0B00-0xDFFF: the window shows bank 6
        Assert.Contains("DISK 491520 BYTES FREE\n", text);    // 120 clusters of 4K
        Assert.EndsWith("> ", text);
        Assert.False(m.Sbc.RomEnabled);
        Assert.Equal(115200, m.Sbc.Uart.BaudRate);              // divisor 4 from the 7.3728 MHz crystal
        Assert.Equal(4, m.Sbc.Uart.Divisor);
    }

    [Fact]
    public void ShellCommandsRun()
    {
        var m = new BiosMachineV3(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Boot();                       // the BIOS reads the metadata at boot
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
