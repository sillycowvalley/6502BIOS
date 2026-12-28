using Avalonia.Controls;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// What differs between the IDE on Windows (src/Hopper6502) and in the browser
/// (src/Hopper6502.Browser): where files and settings are kept, how the other windows and the
/// file dialogs open, whether a real board can be reached over a COM port, and how the emulator
/// is driven. The screens in this library (MainView, the dialogs and the other windows' content)
/// are the same in both and reach the rest only through this.
/// </summary>
public interface IHopperPlatform
{
    /// <summary>The files the IDE opens, builds and saves (also <see cref="HostFiles.Current"/>).</summary>
    IFileStore Files { get; }

    /// <summary>Reads the settings (the defaults when there are none or they cannot be read).</summary>
    AppSettings LoadSettings();

    /// <summary>Keeps the settings. Never throws.</summary>
    void SaveSettings(AppSettings settings);

    /// <summary>How the other windows and the dialogs open.</summary>
    IWindows Windows { get; }

    /// <summary>Asks for files to open; their paths in <see cref="Files"/>, none when cancelled.</summary>
    Task<IReadOnlyList<string>> PickToOpenAsync(TopLevel from, FilePick pick);

    /// <summary>Asks where to save; a path in <see cref="Files"/>, or null when cancelled.</summary>
    Task<string?> PickToSaveAsync(TopLevel from, FilePick pick);

    /// <summary>Asks for a folder; a path in <see cref="Files"/>, or null when cancelled.</summary>
    Task<string?> PickFolderAsync(TopLevel from, string title, string? start);

    /// <summary>
    /// Saves bytes as a file on this computer, asking where (Windows: a save dialog; the browser:
    /// a download). What was done, for the user, or null when cancelled.
    /// </summary>
    Task<string?> SaveToComputerAsync(TopLevel from, string title, string name, byte[] bytes);

    /// <summary>
    /// True: the emulator runs on its own thread (Windows). False: the main view runs it from
    /// its timer, as much emulated time as real time passed (the browser has one thread).
    /// </summary>
    bool EmulatorThread { get; }

    /// <summary>
    /// The mode the IDE starts in: true for Hopper mode (the browser opened at /Hopper), false for
    /// Hopper Assembly's, null for the one it was in last (View → Hopper Mode).
    /// </summary>
    bool? StartsInHopperMode => null;

    /// <summary>True when a real board can be reached through a serial port (Tools → Real Board Console): a COM port on Windows, Web Serial in Chrome and Edge.</summary>
    bool HasSerial { get; }

    /// <summary>The serial ports present now, sorted (none where there is no serial).</summary>
    string[] SerialPortNames();

    /// <summary>
    /// Opens a serial port (in the browser, the browser asks which). Throws IOException or
    /// UnauthorizedAccessException (in use) if it cannot, OperationCanceledException if none was chosen.
    /// </summary>
    Task<ISerialLink> OpenSerialAsync(string portName, int baudRate = 115200);

    /// <summary>Plays a sound card on this computer's speakers until disposed.</summary>
    ISoundOutput OpenSound(SoundStream stream);

    /// <summary>File → Exit is offered (Windows); a browser tab is closed by the browser.</summary>
    bool CanExit { get; }

    /// <summary>
    /// Tools → Music Folder is offered (Windows): the tunes in a folder on this PC go on the emulated card
    /// (<see cref="MusicFolder"/>), and nowhere else.
    /// </summary>
    bool HasMusicFolder => false;

    /// <summary>Tools → Open Settings Folder is offered (Windows).</summary>
    bool HasSettingsFolder { get; }

    void OpenSettingsFolder();

    /// <summary>Opens a page of the repository's Docs folder (IDE.md); the reason it could not, or null.</summary>
    Task<string?> OpenDocumentAsync(TopLevel from, string name);

    /// <summary>Adds what only this platform's File menu has (the browser's examples, upload and download).</summary>
    void ExtendFileMenu(MenuItem file, MainView view);
}

/// <summary>What a file dialog asks for: its title, the kinds of file, and where it starts.</summary>
public sealed record FilePick(string Title)
{
    /// <summary>The kinds of file offered: a name and its patterns ("Hopper Assembly", "*.asm").</summary>
    public IReadOnlyList<(string Name, string[] Patterns)> Kinds { get; init; } = new[] { ("All files", new[] { "*" }) };

    /// <summary>The folder it opens in, if any.</summary>
    public string? StartFolder { get; init; }

    /// <summary>The name offered when saving.</summary>
    public string? SuggestedName { get; init; }

    /// <summary>The extension added when saving a name without one ("asm").</summary>
    public string? DefaultExtension { get; init; }

    public bool AllowMultiple { get; init; }

    /// <summary>Saving over a file asks first.</summary>
    public bool OverwritePrompt { get; init; } = true;

    public static readonly (string, string[]) AllFiles = ("All files", new[] { "*" });
    public static readonly (string, string[]) AsmFiles = ("Hopper Assembly", new[] { "*.asm" });
    public static readonly (string, string[]) HopperFiles = ("Hopper", new[] { "*.hs" });
}

/// <summary>A real board's serial line (on Windows a COM port).</summary>
public interface ISerialLink : IDisposable
{
    /// <summary>The port's name (COM3).</summary>
    string PortName { get; }

    /// <summary>Bytes from the board (on a background thread).</summary>
    event Action<byte[]>? Received;

    /// <summary>True while the port is open.</summary>
    bool IsOpen { get; }

    /// <summary>Sends bytes to the board.</summary>
    void Write(byte[] bytes);

    /// <summary>
    /// A serial BREAK: the line held at space for 5 ms, at once, ahead of anything queued (the Reggie
    /// terminal's Ctrl+C while a program asked with `CSI ? 83 h`). A link that cannot sends 0x03.
    /// </summary>
    void SendBreak() => Write(new byte[] { 0x03 });
}

/// <summary>This computer's speakers, playing a <see cref="SoundStream"/>.</summary>
public interface ISoundOutput : IDisposable
{
    /// <summary>Why there is no sound, or null when there is.</summary>
    string? Problem { get; }

    /// <summary>The main view's timer: plays what the board has run since the last call, where the output has no thread of its own.</summary>
    void Pump();
}

/// <summary>
/// The other windows and the dialogs: real windows on Windows, panels over the page in the
/// browser, with the same content.
/// </summary>
public interface IWindows
{
    /// <summary>Shows content in a modal dialog with its title, until the content asks to close.</summary>
    Task ShowDialogAsync(HostedView content);

    /// <summary>Shows content in a window that stays open beside the main one.</summary>
    void Show(HostedView content);
}

/// <summary>
/// A screen that a window or a panel hosts: its title, the size it opens at, and a request to
/// close. Closed is raised once the host has closed it.
/// </summary>
public abstract class HostedView : UserControl
{
    public string Title { get; protected set; } = "Hopper 6502 IDE";

    /// <summary>The size it opens at; a height of NaN fits the content.</summary>
    public Avalonia.Size OpenSize { get; protected set; } = new(640, 480);

    /// <summary>The smallest size it may be made.</summary>
    public Avalonia.Size MinimumSize { get; protected set; } = new(320, 200);

    public bool Resizable { get; protected set; } = true;

    /// <summary>It has its own border and no caption bar (About).</summary>
    public bool Borderless { get; protected set; }

    /// <summary>The content asks its host to close it.</summary>
    public event Action? CloseRequested;

    /// <summary>The host closed it.</summary>
    public event Action? Closed;

    /// <summary>The host asks to bring it to the front.</summary>
    public event Action? ActivateRequested;

    /// <summary>True from the moment its host shows it until it closes.</summary>
    public bool IsOpen { get; private set; }

    protected void RequestClose() => CloseRequested?.Invoke();

    public void Close() => CloseRequested?.Invoke();

    public void Activate() => ActivateRequested?.Invoke();

    /// <summary>Called by the host as it shows.</summary>
    public void OnHostOpened()
    {
        IsOpen = true;
        Opened();
    }

    /// <summary>Called by the host once it has closed.</summary>
    public void OnHostClosed()
    {
        IsOpen = false;
        Closing();
        Closed?.Invoke();
    }

    /// <summary>First work once shown (starting a timer).</summary>
    protected virtual void Opened() { }

    /// <summary>Last work before closing (stopping a timer).</summary>
    protected virtual void Closing() { }
}

/// <summary>The platform for this run, set by the app before the first screen opens.</summary>
public static class Host
{
    private static IHopperPlatform? platform;

    public static IHopperPlatform Platform
    {
        get => platform ?? throw new InvalidOperationException("The app has not set its platform");
        set
        {
            platform = value;
            HostFiles.Current = value.Files;
        }
    }

    /// <summary>True once the app has set its platform.</summary>
    public static bool HasPlatform => platform != null;
}

/// <summary>The settings for this run: read once at start, saved through the platform.</summary>
public static class SavedSettings
{
    private static AppSettings? current;

    /// <summary>The settings in use (read the first time).</summary>
    public static AppSettings Current
    {
        get => current ??= Detached || !Host.HasPlatform ? new AppSettings() : Host.Platform.LoadSettings();
        set => current = value;
    }

    /// <summary>True in tests: settings are neither read nor kept.</summary>
    public static bool Detached { get; set; }

    public static void Save()
    {
        if (!Detached && Host.HasPlatform) Host.Platform.SaveSettings(Current);
    }
}
