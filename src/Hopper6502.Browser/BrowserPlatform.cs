using System.Runtime.InteropServices.JavaScript;
using Avalonia.Controls;
using Avalonia.Platform.Storage;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The IDE in the browser: files and settings kept in the browser (the repository's folders
/// carried inside, read only; the board's card and flash in IndexedDB), its own file dialogs over those files, the other windows drawn
/// as panels over the page, the emulator run from the page's timer, and the real board through
/// Web Serial (Chrome and Edge).
/// </summary>
public sealed partial class BrowserPlatform : IHopperPlatform
{
    private const string SettingsKey = "hopper6502.settings";
    private readonly BrowserFileStore store;
    private readonly OverlayWindows windows = new();
    private string? savedJson;

    /// <param name="images">The board's images IndexedDB kept, read before the IDE starts.</param>
    public BrowserPlatform(IReadOnlyDictionary<string, byte[]> images) => store = new BrowserFileStore(images);

    public IFileStore Files => store;

    public BrowserFileStore Store => store;

    public OverlayWindows Overlays => windows;

    /// <summary>True when this browser had no settings kept: the first visit.</summary>
    public bool FirstVisit { get; private set; }

    public AppSettings LoadSettings()
    {
        string? json = LocalStorage.Get(SettingsKey);
        FirstVisit = json == null;
        savedJson = json;
        return json == null ? new AppSettings() : AppSettings.FromJson(json);
    }

    public void SaveSettings(AppSettings settings)
    {
        string json = settings.ToJson();
        if (json == savedJson) return;
        if (LocalStorage.Set(SettingsKey, json) == null) savedJson = json;
    }

    /// <summary>
    /// A browser tab is never closed the way a window is (Windows saves the settings, and the
    /// card when the board stops), so the settings (and which files are open) are kept within a
    /// second of any change, and the running board's card or flash within five.
    /// </summary>
    public void KeepSettingsSaved(MainView view)
    {
        int ticks = 0;
        new Avalonia.Threading.DispatcherTimer(TimeSpan.FromSeconds(1), Avalonia.Threading.DispatcherPriority.Background, (_, _) =>
        {
            view.RememberOpenFiles();
            SavedSettings.Save();
            if (++ticks % 5 == 0) view.KeepDiskImage();
        }).Start();
    }

    public IWindows Windows => windows;

    public Task<IReadOnlyList<string>> PickToOpenAsync(TopLevel from, FilePick pick) => FileDialogView.OpenAsync(store, pick);

    public Task<string?> PickToSaveAsync(TopLevel from, FilePick pick) => FileDialogView.SaveAsync(store, pick);

    public Task<string?> PickFolderAsync(TopLevel from, string title, string? start) => FileDialogView.FolderAsync(store, title, start);

    /// <summary>Saves bytes to this computer: the browser downloads them (Chrome and Edge ask where).</summary>
    public async Task<string?> SaveToComputerAsync(TopLevel from, string title, string name, byte[] bytes)
    {
        if (!from.StorageProvider.CanSave) return "This browser cannot save files to this computer: open the IDE in Chrome or Edge to download.";
        var file = await from.StorageProvider.SaveFilePickerAsync(new FilePickerSaveOptions { Title = title, SuggestedFileName = name });
        if (file == null) return null;
        await using (var stream = await file.OpenWriteAsync()) await stream.WriteAsync(bytes);
        return $"Saved {file.Name} ({bytes.Length} bytes) to this computer.";
    }

    public bool EmulatorThread => false;

    /// <summary>A real board through Web Serial: Chrome and Edge have it, Firefox and Safari do not.</summary>
    public bool HasSerial => WebSerialLink.Available;

    /// <summary>Opened at the site's /Hopper/ (the same build as /ide/): Hopper mode; elsewhere the mode it was in last.</summary>
    public bool? StartsInHopperMode =>
        (JSHost.GlobalThis.GetPropertyAsJSObject("location")?.GetPropertyAsString("pathname") ?? "").Contains("/Hopper", StringComparison.OrdinalIgnoreCase) ? true : null;

    public string[] SerialPortNames() => HasSerial ? new[] { WebSerialLink.Name } : Array.Empty<string>();

    public Task<ISerialLink> OpenSerialAsync(string portName, int baudRate = 115200) => WebSerialLink.OpenAsync(baudRate);

    public ISoundOutput OpenSound(SoundStream stream) => new WebSoundOutput(stream);

    public bool CanExit => false;

    public bool HasSettingsFolder => false;

    public void OpenSettingsFolder() { }

    /// <summary>Opens the page of the Docs folder on GitHub, in a new tab.</summary>
    public async Task<string?> OpenDocumentAsync(TopLevel from, string name)
    {
        var uri = new Uri($"https://github.com/sillycowvalley/6502BIOS/blob/main/Docs/{name}");
        return await from.Launcher.LaunchUriAsync(uri) ? null : $"The browser would not open {uri}.";
    }

    public void ExtendFileMenu(MenuItem file, MainView view) => BrowserFileMenu.Extend(file, view, store);
}

/// <summary>The page itself: its title, and whether closing the tab would lose unsaved edits (main.js asks).</summary>
public static partial class BrowserPage
{
    /// <summary>The view whose unsaved edits the page asks about before the tab closes.</summary>
    public static MainView? View { get; set; }

    /// <summary>True when an open file has edits not saved (main.js asks before the tab closes or reloads).</summary>
    [JSExport]
    public static bool HasUnsavedChanges() => View?.HasChanges == true;

    public static void SetTitle(string title)
    {
        try
        {
            JSHost.GlobalThis.GetPropertyAsJSObject("document")?.SetProperty("title", title);
        }
        catch (JSException)
        {
        }
    }
}
