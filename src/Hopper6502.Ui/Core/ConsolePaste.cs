namespace Hopper6502;

/// <summary>
/// Pasting into a console. In the browser, reading the clipboard is the browser's to allow: a
/// site it has not been allowed (or a prompt dismissed) gets a refusal, which must be caught, or
/// .NET in the page stops and the whole page with it. UI-free: the clipboard is the reader given.
/// </summary>
public static class ConsolePaste
{
    /// <summary>What a console says when the clipboard could not be read.</summary>
    public const string Refused = "The browser would not let this page read the clipboard: allow Clipboard in the site's settings (the icon left of the address), then paste again.";

    /// <summary>The clipboard's text (null when it is empty), or null with <see cref="Refused"/> when it could not be read.</summary>
    public static async Task<(string? Text, string? Problem)> ReadAsync(Func<Task<string?>>? read)
    {
        if (read == null) return (null, null);
        try
        {
            return (await read(), null);
        }
        catch (Exception)
        {
            return (null, Refused);
        }
    }
}

/// <summary>
/// The board page's two consoles, the emulated board's and your own board's over Web Serial:
/// keys and pastes go to the board the console shows (none to your board while an install types
/// for it). UI-free.
/// </summary>
public sealed class BoardConsoles
{
    private readonly Action<byte[]> toEmulator, toRealBoard;
    private readonly Func<bool> showingReal, installing;

    /// <summary>The two boards' lines, and whether the console shows your own board and an install is typing for it.</summary>
    public BoardConsoles(Action<byte[]> toEmulator, Action<byte[]> toRealBoard, Func<bool> showingReal, Func<bool> installing)
    {
        this.toEmulator = toEmulator;
        this.toRealBoard = toRealBoard;
        this.showingReal = showingReal;
        this.installing = installing;
    }

    /// <summary>Sends keys to the board the console shows.</summary>
    public void Send(byte[] bytes)
    {
        if (!showingReal()) toEmulator(bytes);
        else if (!installing()) toRealBoard(bytes);
    }

    /// <summary>Pastes the clipboard into the board the console shows; the problem to show, or null.</summary>
    public async Task<string?> PasteAsync(Func<Task<string?>>? read, bool extended)
    {
        var (text, problem) = await ConsolePaste.ReadAsync(read);
        if (!string.IsNullOrEmpty(text)) Send(TerminalModel.PasteBytes(text, extended));
        return problem;
    }
}
