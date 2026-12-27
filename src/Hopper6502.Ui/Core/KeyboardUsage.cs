using Avalonia.Input;

namespace Hopper6502;

/// <summary>What a USB keyboard calls the PC's keys: their HID usages, by where they are and not what they type.</summary>
public static class KeyboardUsage
{
    private static readonly PhysicalKey[] From1E =
    {
        PhysicalKey.Digit1, PhysicalKey.Digit2, PhysicalKey.Digit3, PhysicalKey.Digit4, PhysicalKey.Digit5,
        PhysicalKey.Digit6, PhysicalKey.Digit7, PhysicalKey.Digit8, PhysicalKey.Digit9, PhysicalKey.Digit0,
        PhysicalKey.Enter, PhysicalKey.Escape, PhysicalKey.Backspace, PhysicalKey.Tab, PhysicalKey.Space,
        PhysicalKey.Minus, PhysicalKey.Equal, PhysicalKey.BracketLeft, PhysicalKey.BracketRight, PhysicalKey.Backslash,
        PhysicalKey.None, PhysicalKey.Semicolon, PhysicalKey.Quote, PhysicalKey.Backquote, PhysicalKey.Comma,
        PhysicalKey.Period, PhysicalKey.Slash, PhysicalKey.CapsLock,
        PhysicalKey.F1, PhysicalKey.F2, PhysicalKey.F3, PhysicalKey.F4, PhysicalKey.F5, PhysicalKey.F6,
        PhysicalKey.F7, PhysicalKey.F8, PhysicalKey.F9, PhysicalKey.F10, PhysicalKey.F11, PhysicalKey.F12,
        PhysicalKey.PrintScreen, PhysicalKey.ScrollLock, PhysicalKey.Pause,
        PhysicalKey.Insert, PhysicalKey.Home, PhysicalKey.PageUp, PhysicalKey.Delete, PhysicalKey.End, PhysicalKey.PageDown,
        PhysicalKey.ArrowRight, PhysicalKey.ArrowLeft, PhysicalKey.ArrowDown, PhysicalKey.ArrowUp, PhysicalKey.NumLock,
        PhysicalKey.NumPadDivide, PhysicalKey.NumPadMultiply, PhysicalKey.NumPadSubtract, PhysicalKey.NumPadAdd, PhysicalKey.NumPadEnter,
        PhysicalKey.NumPad1, PhysicalKey.NumPad2, PhysicalKey.NumPad3, PhysicalKey.NumPad4, PhysicalKey.NumPad5,
        PhysicalKey.NumPad6, PhysicalKey.NumPad7, PhysicalKey.NumPad8, PhysicalKey.NumPad9, PhysicalKey.NumPad0,
        PhysicalKey.NumPadDecimal, PhysicalKey.IntlBackslash,
    };

    private static readonly PhysicalKey[] FromE0 =
    {
        PhysicalKey.ControlLeft, PhysicalKey.ShiftLeft, PhysicalKey.AltLeft, PhysicalKey.MetaLeft,
        PhysicalKey.ControlRight, PhysicalKey.ShiftRight, PhysicalKey.AltRight, PhysicalKey.MetaRight,
    };

    /// <summary>The key's usage, or 0 for a key the board's keyboard has not.</summary>
    public static int Of(PhysicalKey key)
    {
        if (key == PhysicalKey.None) return 0;
        if (key is >= PhysicalKey.A and <= PhysicalKey.Z) return 0x04 + (key - PhysicalKey.A);
        int at = Array.IndexOf(From1E, key);
        if (at >= 0) return 0x1E + at;
        at = Array.IndexOf(FromE0, key);
        return at >= 0 ? 0xE0 + at : 0;
    }
}
