using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The SST39VF040 model: commands, programming, erasing, status while busy, software ID.</summary>
public class Sst39FlashTests
{
    private static void Command(Sst39Flash flash, byte command)
    {
        flash.Write(0x5555, 0xAA);
        flash.Write(0x2AAA, 0x55);
        flash.Write(0x5555, command);
    }

    private static void Finish(Sst39Flash flash)
    {
        while (flash.Busy) flash.Tick(1000);
    }

    [Fact]
    public void ErasedAtFirst()
    {
        var flash = new Sst39Flash(8_000_000);
        Assert.All(flash.Data, b => Assert.Equal(0xFF, b));
        Assert.Equal(0xFF, flash.Read(0x7FFFF));
    }

    [Fact]
    public void ProgramClearsBitsAndTakesTwentyMicroseconds()
    {
        var flash = new Sst39Flash(8_000_000);
        Command(flash, 0xA0);
        flash.Write(0x12345, 0x3C);
        Assert.True(flash.Busy);
        flash.Tick(159);
        Assert.True(flash.Busy);
        flash.Tick(1);                                               // 20 us at 8 MHz
        Assert.False(flash.Busy);
        Assert.Equal(0x3C, flash.Read(0x12345));
        Command(flash, 0xA0);
        flash.Write(0x12345, 0xF0);                                  // only 1s become 0s
        Finish(flash);
        Assert.Equal(0x30, flash.Read(0x12345));
    }

    [Fact]
    public void WritesWithoutTheSequenceDoNothing()
    {
        var flash = new Sst39Flash(8_000_000);
        flash.Write(0x100, 0x00);
        flash.Write(0x5555, 0xAA);
        flash.Write(0x2AAB, 0x55);                                   // wrong address: back to idle
        flash.Write(0x5555, 0xA0);
        flash.Write(0x100, 0x00);
        Assert.False(flash.Busy);
        Assert.Equal(0xFF, flash.Read(0x100));
    }

    [Fact]
    public void CommandAddressesUseA14ToA0()
    {
        var flash = new Sst39Flash(8_000_000);
        flash.Write(0x45555, 0xAA);                                  // A18-A15 do not matter
        flash.Write(0x7AAAA, 0x55);
        flash.Write(0x0D555, 0xA0);
        flash.Write(0x00042, 0x00);
        Finish(flash);
        Assert.Equal(0x00, flash.Read(0x00042));
    }

    [Fact]
    public void StatusWhileBusyTogglesDq6AndInvertsDq7()
    {
        var flash = new Sst39Flash(8_000_000);
        Command(flash, 0xA0);
        flash.Write(0x10, 0x80);
        byte first = flash.Read(0x10), second = flash.Read(0x10);
        Assert.Equal(0x40, (first ^ second) & 0x40);
        Assert.Equal(0x00, first & 0x80);                            // the complement of bit 7 (1)
        Command(flash, 0xA0);                                        // ignored while busy
        Finish(flash);
        Assert.Equal(0x80, flash.Read(0x10));
    }

    [Fact]
    public void SectorEraseClearsFourK()
    {
        var flash = new Sst39Flash(8_000_000);
        Array.Fill(flash.Data, (byte)0x00, 0x2000, 0x3000);
        Command(flash, 0x80);
        flash.Write(0x5555, 0xAA);
        flash.Write(0x2AAA, 0x55);
        flash.Write(0x3456, 0x30);
        Assert.True(flash.Busy);
        Assert.Equal(0x00, flash.Read(0x3456) & 0x80);               // DQ7 = 0 during an erase
        Finish(flash);
        Assert.Equal(0x00, flash.Read(0x2FFF));
        Assert.Equal(0xFF, flash.Read(0x3000));
        Assert.Equal(0xFF, flash.Read(0x3FFF));
        Assert.Equal(0x00, flash.Read(0x4000));
    }

    [Fact]
    public void ChipEraseClearsEverything()
    {
        var flash = new Sst39Flash(8_000_000);
        Array.Fill(flash.Data, (byte)0x00);
        Command(flash, 0x80);
        Command(flash, 0x10);
        Finish(flash);
        Assert.All(flash.Data, b => Assert.Equal(0xFF, b));
    }

    [Fact]
    public void SoftwareIdAndExit()
    {
        var flash = new Sst39Flash(8_000_000);
        Command(flash, 0x90);
        Assert.Equal(Sst39Flash.MakerId, flash.Read(0));
        Assert.Equal(Sst39Flash.DeviceId, flash.Read(1));
        flash.Write(0x0, 0xF0);
        Assert.Equal(0xFF, flash.Read(0));
    }
}
