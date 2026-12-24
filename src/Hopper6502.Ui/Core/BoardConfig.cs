namespace Hopper6502;

/// <summary>What the emulated board is set up with, for the status bar. UI-free.</summary>
public static class BoardConfig
{
    /// <summary>The board for the status bar: "64K RAM, ROM 0xE000-0xFFFF, CF card".</summary>
    public static string Describe() => "64K RAM, ROM 0xE000-0xFFFF, CF card";
}
