namespace Hopper6502;

// Ported from TTLSim's Ida/Source/Reggie16.Core/TerminalKeys.cs (TerminalKeys, PointerMoves,
// HeldKeys, ClickTracker): the Reggie terminal's encoders, `Reggie16_Console.md` §4.5, version 7.
// Keep the bytes the same as there, so a program reads one terminal as the other.

/// <summary>The modifiers held, as Hopper's Key has them: Alt 0x0100, Control 0x0200, Shift 0x0400.</summary>
[Flags]
public enum TerminalModifiers
{
    None = 0,
    Alt = 0x0100,
    Control = 0x0200,
    Shift = 0x0400,
}

/// <summary>
/// What the terminal sends for a key, a press, a release or the wheel while a program has the
/// Reggie terminal's extensions on (<see cref="TerminalModel.Extended"/>): Hopper's key values with
/// every modifier as `CSI = n k`, its pointer keys as `CSI = n ; x ; y ; u ; d ; s p`, and releases
/// as `CSI = n u`. With them off the VT100's sequences go (<see cref="Vt100"/>). Pure functions.
/// </summary>
public static class ReggieKeys
{
    // Hopper's Mod values for A to Z and 0 to 9, the keys' scan codes, ModE 0xE024.
    private static readonly int[] ModLetters =
    {
        0xE01C, 0xE032, 0xE021, 0xE023, 0xE024, 0xE02B, 0xE034, 0xE033, 0xE043,
        0xE03B, 0xE042, 0xE04B, 0xE03A, 0xE031, 0xE044, 0xE04D, 0xE015, 0xE02D,
        0xE01B, 0xE02C, 0xE03C, 0xE02A, 0xE01D, 0xE022, 0xE035, 0xE01A,
    };

    private static readonly int[] ModDigits =
    {
        0xE045, 0xE016, 0xE01E, 0xE026, 0xE025, 0xE02E, 0xE036, 0xE03D, 0xE03E, 0xE046,
    };

    // Hopper's F1 to F12.
    private static readonly int[] Functions =
    {
        0xE005, 0xE006, 0xE004, 0xE00C, 0xE003, 0xE00B, 0xE083, 0xE00A, 0xE001, 0xE009, 0xE078, 0xE007,
    };

    /// <summary>Hopper's pointer keys.</summary>
    public const int Click = 0xE0FF, ClickRight = 0xE0FD, Scroll = 0xE0FE, Move = 0xE0FC;

    /// <summary>
    /// The Hopper Key value of a key that is not a printable character, modifiers and all, or 0 for
    /// one that is, which the window sends as its character (<see cref="SendsTyped"/>).
    /// </summary>
    public static int Hopper(TerminalKey key, TerminalModifiers modifiers)
    {
        int m = (int)modifiers;
        bool altOrControl = (m & 0x0300) != 0;
        bool none = m == 0;

        if (key == TerminalKey.Space) return none ? 0 : 0xE029 | m;
        if (key >= TerminalKey.A && key <= TerminalKey.Z) return altOrControl ? ModLetters[key - TerminalKey.A] | m : 0;
        if (key >= TerminalKey.D0 && key <= TerminalKey.D9) return altOrControl ? ModDigits[key - TerminalKey.D0] | m : 0;
        if (key >= TerminalKey.F1 && key <= TerminalKey.F12) return Functions[key - TerminalKey.F1] | m;
        return key switch
        {
            TerminalKey.Backspace => none ? 0x0008 : 0xE066 | m,
            TerminalKey.Tab => 0xE00D | m,
            TerminalKey.Enter => none ? 0x000D : 0xE05A | m,
            TerminalKey.Escape => none ? 0x001B : 0xE076 | m,
            TerminalKey.Delete => 0xE071 | m,
            TerminalKey.Insert => 0xE070 | m,
            TerminalKey.End => 0xE069 | m,
            TerminalKey.Home => 0xE06C | m,
            TerminalKey.Left => 0xE06B | m,
            TerminalKey.Right => 0xE074 | m,
            TerminalKey.Up => 0xE075 | m,
            TerminalKey.Down => 0xE072 | m,
            TerminalKey.PageUp => 0xE07D | m,
            TerminalKey.PageDown => 0xE07A | m,
            _ => 0,
        };
    }

    /// <summary>Whether a key goes as a BREAK on the line: Ctrl+C alone, while a program has asked with `CSI ? 83 h`, in either mode.</summary>
    public static bool SendsBreak(TerminalKey key, TerminalModifiers modifiers, TerminalModel terminal) =>
        terminal.BreakForInterrupt && key == TerminalKey.C && modifiers == TerminalModifiers.Control;

    /// <summary>A key as the Reggie terminal sends it, `CSI = n k`, or null for one Hopper gives no value.</summary>
    public static string? HopperSequence(TerminalKey key, TerminalModifiers modifiers)
    {
        int value = Hopper(key, modifiers);
        return value == 0 ? null : $"\x1B[={value}k";
    }

    /// <summary>
    /// Whether a typed character goes as itself with the extensions on: a printable one with no
    /// modifier but Shift, or with AltGr, which is Alt and Control together.
    /// </summary>
    public static bool SendsTyped(char c, TerminalModifiers modifiers)
    {
        bool alt = (modifiers & TerminalModifiers.Alt) != 0;
        bool control = (modifiers & TerminalModifiers.Control) != 0;
        return c >= ' ' && c <= '~' && alt == control;
    }

    /// <summary>
    /// A key with the extensions off, as a VT100 sends it: <see cref="TerminalModel.KeySequence"/>,
    /// but Left and Right with Control `CSI 1;5D` and `CSI 1;5C` (word left and right) and
    /// Backspace with Control DEL. Empty for a key whose character the window's text input gives.
    /// </summary>
    public static string Vt100(TerminalKey key, bool control) => key switch
    {
        TerminalKey.Right when control => "\x1B[1;5C",
        TerminalKey.Left when control => "\x1B[1;5D",
        TerminalKey.Backspace when control => "\x7F",
        _ => TerminalModel.KeySequence(key),
    };

    /// <summary>
    /// The value a key's release carries (`CSI ? 84 h`): the key alone, whatever was held with it.
    /// A key with a Hopper value of its own carries that; a letter, a digit, Space and the '/' key
    /// the character they type alone. 0 for a key that has no release.
    /// </summary>
    public static int ReleaseValue(TerminalKey key)
    {
        if (key >= TerminalKey.A && key <= TerminalKey.Z) return 'a' + (key - TerminalKey.A);
        if (key >= TerminalKey.D0 && key <= TerminalKey.D9) return '0' + (key - TerminalKey.D0);
        if (key == TerminalKey.Space) return ' ';
        if (key == TerminalKey.Slash) return '/';
        return Hopper(key, TerminalModifiers.None);
    }

    /// <summary>A key's release, `CSI = n u`, or null for a key that has none.</summary>
    public static string? Release(TerminalKey key)
    {
        int value = ReleaseValue(key);
        return value == 0 ? null : $"\x1B[={value}u";
    }

    /// <summary>A press or a release as Click or ClickRight with the modifiers held, at cell (x, y) from 0.</summary>
    public static string Pointer(bool right, TerminalModifiers modifiers, int x, int y, bool up, bool second)
    {
        int key = (right ? ClickRight : Click) | (int)modifiers;
        return $"\x1B[={key};{x};{y};{(up ? 1 : 0)};{(second && !up ? 1 : 0)};128p";
    }

    /// <summary>The pointer entering cell (x, y) as Hopper's Move key, with the modifiers held.</summary>
    public static string Moved(TerminalModifiers modifiers, int x, int y) =>
        $"\x1B[={Move | (int)modifiers};{x};{y};0;0;128p";

    /// <summary>The wheel as Hopper's Scroll key: its notches, one away from the user positive, plus 128; null for none.</summary>
    public static string? Wheel(int notches, TerminalModifiers modifiers, int x, int y)
    {
        notches = Math.Clamp(notches, -127, 127);
        if (notches == 0) return null;
        return $"\x1B[={Scroll | (int)modifiers};{x};{y};0;0;{notches + 128}p";
    }
}

/// <summary>
/// The pointer's moves (`CSI ? 85 h`), paced as Reggie's input card driver keeps them: a move is
/// sent when the mouse enters another cell, at most one each <see cref="Interval"/> ms; a cell
/// entered sooner is held, the newest replacing it, and sent when the interval ends (<see cref="Due"/>).
/// </summary>
public sealed class PointerMoves
{
    /// <summary>The least time between two moves sent, in milliseconds.</summary>
    public const int Interval = 50;

    private int x = -1, y = -1;
    private long sentAt = long.MinValue / 2;
    private string? held;
    private int heldX, heldY;

    /// <summary>The mouse over cell (col, row) at <paramref name="now"/> ms: the move to send now, or null.</summary>
    public string? Moved(TerminalModel terminal, TerminalModifiers modifiers, int col, int row, long now)
    {
        if (!terminal.SendsMoves)
        {
            x = y = -1;
            held = null;
            return null;
        }
        if (col == x && row == y)
        {
            held = null;
            return null;
        }
        if (now - sentAt >= Interval)
        {
            held = null;
            x = col;
            y = row;
            sentAt = now;
            return ReggieKeys.Moved(modifiers, col, row);
        }
        held = ReggieKeys.Moved(modifiers, col, row);
        heldX = col;
        heldY = row;
        return null;
    }

    /// <summary>Milliseconds until a held move is due, or null when none is held.</summary>
    public int? Wait(long now) => held is null ? null : (int)Math.Max(0, Interval - (now - sentAt));

    /// <summary>The held move once its interval has ended, or null.</summary>
    public string? Due(TerminalModel terminal, long now)
    {
        if (held is null) return null;
        if (!terminal.SendsMoves)
        {
            held = null;
            return null;
        }
        if (now - sentAt < Interval) return null;
        string move = held;
        held = null;
        x = heldX;
        y = heldY;
        sentAt = now;
        return move;
    }
}

/// <summary>
/// The keys gone down and not yet up, so each release is sent once (`CSI ? 84 h`): repeats are
/// one press, and when the window loses the keyboard every key still down is released.
/// </summary>
public sealed class HeldKeys
{
    private readonly List<TerminalKey> down = new();

    /// <summary>A key went down, or repeated.</summary>
    public void Press(TerminalKey key)
    {
        if (ReggieKeys.ReleaseValue(key) != 0 && !down.Contains(key)) down.Add(key);
    }

    /// <summary>A key went up: its release to send, or null.</summary>
    public string? Release(TerminalKey key, TerminalModel terminal)
    {
        bool was = down.Remove(key);
        return was && terminal.SendsReleases ? ReggieKeys.Release(key) : null;
    }

    /// <summary>The window lost the keyboard: every key still down released, in order, or null for none to send.</summary>
    public string? ReleaseAll(TerminalModel terminal)
    {
        var text = new System.Text.StringBuilder();
        foreach (TerminalKey key in down) text.Append(ReggieKeys.Release(key));
        down.Clear();
        return terminal.SendsReleases && text.Length > 0 ? text.ToString() : null;
    }
}

/// <summary>Which press is the second of a double click: at the cell of the press before it, within half a second, when that was not itself a second.</summary>
public sealed class ClickTracker
{
    public const long Window = 500;

    private long lastTime = long.MinValue;
    private int lastX = -1, lastY = -1;
    private bool lastSecond;

    /// <summary>A press at (x, y) at <paramref name="milliseconds"/>: whether it is the second of a double click.</summary>
    public bool Press(int x, int y, long milliseconds)
    {
        bool second = !lastSecond && x == lastX && y == lastY
            && lastTime != long.MinValue && milliseconds - lastTime <= Window;
        lastTime = milliseconds;
        lastX = x;
        lastY = y;
        lastSecond = second;
        return second;
    }
}
