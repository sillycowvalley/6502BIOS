using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>The Hopper 6502 SBC v1 running the new BIOS (8 MHz, EEPROM file system).</summary>
public sealed class BiosMachine : BoardConsole
{
    /// <summary>Boots a 56K machine (8K ROM). The EEPROM's 5 ms write cycle is emulated.</summary>
    /// <param name="format">Writes an empty file system to the EEPROM before reset.</param>
    public BiosMachine(bool format = true, int ramKilobytes = 56, bool boot = true)
        : base(new HopperSbc(ramKilobytes))
    {
        var bios = Builds.Bios;
        Sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        Sbc.Eeprom.WriteCycleCycles = 40_000;
        if (format) Disk.Format();
        if (boot) Boot();
    }

    /// <summary>The emulated board.</summary>
    public HopperSbc Sbc => (HopperSbc)Board;

    /// <summary>The EEPROM file system, read and written directly.</summary>
    public BiosDisk Disk => new(Sbc.Eeprom.Data);
}
