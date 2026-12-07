using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>The Hopper 6502 SBC v2 running the new BIOS (CompactFlash file system, 16550 UART).</summary>
public sealed class BiosMachineV2 : BoardConsole
{
    /// <summary>Boots a v2 board (8 MHz) with a card of a number of sectors (default 32 MB).</summary>
    /// <param name="format">Writes an empty file system to the card before reset.</param>
    public BiosMachineV2(bool format = true, int cardSectors = 65536, bool boot = true)
        : base(new HopperSbcV2(HopperSbcV2.ClockHzRated, cardSectors))
    {
        var bios = Builds.BiosV2();
        Sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        if (format) Disk.Format();
        if (boot) Boot();
    }

    /// <summary>The emulated board.</summary>
    public HopperSbcV2 Sbc => (HopperSbcV2)Board;

    /// <summary>The card's file system, read and written directly.</summary>
    public CfDisk Disk => new(Sbc.Card.Image);
}
