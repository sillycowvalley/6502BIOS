namespace Hopper6502;

/// <summary>What the emulated board is set up with, for the status bar. UI-free.</summary>
public static class BoardConfig
{
    /// <summary>The board for the status bar: "64K RAM, ROM 0xE000-0xFFFF, CF card", and the cards in v3's slots.</summary>
    public static string Describe(bool v3 = false) => "64K RAM, ROM 0xE000-0xFFFF, CF card" + (v3 ? ", clock, sound, video, keyboard and GPIO cards" : "");
}
