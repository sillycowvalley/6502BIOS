using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>The Hopper 6502 SBC v3 (3.3 V: banked RAM, the BIOS and the HF3 file system in flash) running the new BIOS.</summary>
public sealed class BiosMachineV3 : BoardConsole
{
    /// <summary>Boots a v3 board with the BIOS (banked part and fixed 8K) in its flash.</summary>
    /// <param name="format">Writes an empty file system to the flash before reset.</param>
    public BiosMachineV3(bool format = true, bool boot = true)
        : base(new HopperSbcV3(HopperSbcV3.ClockHzRated))
    {
        var bios = Builds.BiosV3;
        Sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        if (format) Disk.Format();
        if (boot) Boot();
    }

    /// <summary>The emulated board.</summary>
    public HopperSbcV3 Sbc => (HopperSbcV3)Board;

    /// <summary>The flash's file system, read and written directly (a new view of the flash each time).</summary>
    public Hf3Volume Disk => new(Sbc.Flash.Data);
}
