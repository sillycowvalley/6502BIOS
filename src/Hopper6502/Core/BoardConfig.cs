namespace Hopper6502;

/// <summary>How the emulated board is set up for a ROM: its RAM size, as the board's CPLD images do it. UI-free.</summary>
public static class BoardConfig
{
    /// <summary>
    /// The RAM for a ROM starting at an address (Docs/Hardware.md): an 8K ROM at 0xE000 runs with
    /// the 56K CPLD image, a 16K ROM at 0xC000 with the 48K one, anything else with 32K. A chosen
    /// size (32, 48 or 56; 0 = automatic) is used when the ROM fits above it, else the largest
    /// that fits.
    /// </summary>
    public static int RamFor(int romOrigin, int chosen = 0)
    {
        int ram = chosen is 32 or 48 or 56 ? chosen
            : romOrigin >= 0xE000 ? 56
            : romOrigin >= 0xC000 ? 48
            : 32;
        while (ram > 32 && ram * 1024 > romOrigin) ram = ram == 56 ? 48 : 32;
        return ram;
    }

    /// <summary>A short description for the status bar: "48K RAM, ROM 0xC000-0xFFFF".</summary>
    public static string Describe(int ramKilobytes, int romOrigin) => $"{ramKilobytes}K RAM, ROM 0x{romOrigin:X4}-0xFFFF";

    /// <summary>The v2 board for the status bar: "64K RAM, ROM 0xE000-0xFFFF, CF card".</summary>
    public static string DescribeV2() => "64K RAM, ROM 0xE000-0xFFFF, CF card";

    /// <summary>What the v3 board is running with.</summary>
    public static string DescribeV3() => "512K RAM (8K window at 0xC000), flash BIOS at 0xE000, CF card";
}
