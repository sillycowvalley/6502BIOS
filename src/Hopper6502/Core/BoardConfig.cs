namespace Hopper6502;

/// <summary>What the emulated board is set up with, for the status bar. UI-free.</summary>
public static class BoardConfig
{
    /// <summary>The v2 board for the status bar: "64K RAM, ROM 0xE000-0xFFFF, CF card".</summary>
    public static string DescribeV2() => "64K RAM, ROM 0xE000-0xFFFF, CF card";

    /// <summary>What the v3 board is running with.</summary>
    public static string DescribeV3() => "512K RAM (8K window at 0xC000), BIOS and files in flash";
}
