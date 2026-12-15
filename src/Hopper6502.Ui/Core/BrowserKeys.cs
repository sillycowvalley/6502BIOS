namespace Hopper6502;

/// <summary>
/// Which keys a page in the browser leaves to the browser (the board page and the IDE in the
/// browser, through their wwwroot/pagekeys.js). Avalonia in the browser keeps every key it is
/// sent, so a key the browser needs (reload, full screen, the developer tools, zoom, tabs, back)
/// must not be sent to it. Keys are named as the browser names them (KeyboardEvent.code: "F5",
/// "KeyR", "Equal", "ArrowLeft"); modifiers are <see cref="Ctrl"/> | <see cref="Shift"/> | <see cref="Alt"/>.
/// The board's programs read only F1 to F3 of the function keys (EDIT's). UI-free.
/// </summary>
public static class BrowserKeys
{
    /// <summary>Ctrl (or Cmd on a Mac).</summary>
    public const int Ctrl = 1;
    public const int Shift = 2;
    public const int Alt = 4;

    /// <summary>
    /// A key the browser keeps: F4 to F12 (F5 and Ctrl+F5 reload, F11 full screen, F12 the
    /// developer tools), Ctrl+R (reload), Ctrl+L (the address bar), Ctrl+T, Ctrl+W, Ctrl+N and
    /// Ctrl+Tab (tabs and windows), Ctrl+Shift+I and Ctrl+Shift+J (the developer tools), Ctrl with
    /// plus, minus or 0 (zoom), Alt+Left and Alt+Right (back and forward).
    /// </summary>
    public static bool IsBrowsers(string code, int modifiers)
    {
        bool ctrl = (modifiers & Ctrl) != 0, shift = (modifiers & Shift) != 0, alt = (modifiers & Alt) != 0;
        if (code is "F4" or "F5" or "F6" or "F7" or "F8" or "F9" or "F10" or "F11" or "F12") return true;
        if (alt && !ctrl && code is "ArrowLeft" or "ArrowRight") return true;
        if (!ctrl) return false;
        if (shift && code is "KeyI" or "KeyJ") return true;
        return code is "KeyR" or "KeyL" or "KeyT" or "KeyW" or "KeyN" or "Tab"
            or "Equal" or "Minus" or "Digit0" or "NumpadAdd" or "NumpadSubtract" or "Numpad0";
    }

    /// <summary>
    /// Of the browser's keys, the ones the IDE takes for itself (MainView.OnWindowKeyDown): F5,
    /// F7, F9, F10, F11 and F12 with any modifiers (run, build, breakpoints, step, Go To
    /// Definition), Ctrl+F4, Ctrl+N, Ctrl+R, Ctrl+L and Ctrl+Tab.
    /// </summary>
    public static bool IsIdeShortcut(string code, int modifiers)
    {
        if (code is "F5" or "F7" or "F9" or "F10" or "F11" or "F12") return true;
        return (modifiers & Ctrl) != 0 && code is "F4" or "KeyN" or "KeyR" or "KeyL" or "Tab";
    }

    /// <summary>
    /// The board page: every key passes while the console does not have the focus; while it has,
    /// the browser's keys but for Ctrl+R and Ctrl+L, which EDIT keeps (page up, find again).
    /// Ctrl+Shift+R and F5 still reload.
    /// </summary>
    public static bool BoardPagePasses(string code, int modifiers, bool consoleFocused) =>
        !consoleFocused || IsBrowsers(code, modifiers) && !(modifiers == Ctrl && code is "KeyR" or "KeyL");

    /// <summary>The IDE in the browser: the browser's keys, but for those the IDE takes.</summary>
    public static bool IdePasses(string code, int modifiers) => IsBrowsers(code, modifiers) && !IsIdeShortcut(code, modifiers);
}
