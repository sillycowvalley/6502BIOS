using System.Diagnostics;
using Avalonia.Controls;
using Avalonia.Platform.Storage;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The IDE on Windows: files on the disk, settings in %AppData%\Hopper6502, Windows' own file
/// dialogs, real windows, the emulator on a thread of its own, and the real board on a COM port.
/// </summary>
public sealed class DesktopPlatform : IHopperPlatform
{
    public IFileStore Files { get; } = new LocalFileStore();

    public AppSettings LoadSettings() => AppSettings.Load(AppSettings.DefaultPath);

    public void SaveSettings(AppSettings settings) => settings.Save(AppSettings.DefaultPath);

    public IWindows Windows { get; } = new DesktopWindows();

    private static FilePickerFileType[] Types(FilePick pick) =>
        pick.Kinds.Select(k => new FilePickerFileType(k.Name) { Patterns = k.Patterns }).ToArray();

    private static async Task<IStorageFolder?> Folder(TopLevel from, string? path) =>
        path != null && Directory.Exists(path) ? await from.StorageProvider.TryGetFolderFromPathAsync(path) : null;

    public async Task<IReadOnlyList<string>> PickToOpenAsync(TopLevel from, FilePick pick)
    {
        var files = await from.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions
        {
            Title = pick.Title,
            SuggestedStartLocation = await Folder(from, pick.StartFolder),
            AllowMultiple = pick.AllowMultiple,
            FileTypeFilter = Types(pick),
        });
        return files.Select(f => f.TryGetLocalPath()).OfType<string>().ToList();
    }

    public async Task<string?> PickToSaveAsync(TopLevel from, FilePick pick)
    {
        var file = await from.StorageProvider.SaveFilePickerAsync(new FilePickerSaveOptions
        {
            Title = pick.Title,
            SuggestedStartLocation = await Folder(from, pick.StartFolder),
            SuggestedFileName = pick.SuggestedName,
            DefaultExtension = pick.DefaultExtension,
            ShowOverwritePrompt = pick.OverwritePrompt,
            FileTypeChoices = Types(pick),
        });
        return file?.TryGetLocalPath();
    }

    public async Task<string?> PickFolderAsync(TopLevel from, string title, string? start)
    {
        var folders = await from.StorageProvider.OpenFolderPickerAsync(new FolderPickerOpenOptions
        {
            Title = title,
            SuggestedStartLocation = await Folder(from, start),
            AllowMultiple = false,
        });
        return folders.Count > 0 ? folders[0].TryGetLocalPath() : null;
    }

    public async Task<string?> SaveToComputerAsync(TopLevel from, string title, string name, byte[] bytes)
    {
        string? path = await PickToSaveAsync(from, new FilePick(title) { SuggestedName = name });
        if (path == null) return null;
        try
        {
            File.WriteAllBytes(path, bytes);
            return $"Saved {name} ({bytes.Length} bytes) to {path}.";
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return $"Could not save {name}: {ex.Message}";
        }
    }

    public bool EmulatorThread => true;

    public bool HasSerial => true;

    public string[] SerialPortNames() => ComPortLink.PortNames();

    public Task<ISerialLink> OpenSerialAsync(string portName, int baudRate = 115200) => Task.FromResult<ISerialLink>(new ComPortLink(portName, baudRate));

    public ISoundOutput OpenSound(SoundStream stream) => new WaveOutput(stream);

    public bool CanExit => true;

    public bool HasMusicFolder => true;

    public bool HasSettingsFolder => true;

    public void OpenSettingsFolder()
    {
        Directory.CreateDirectory(AppSettings.Folder);
        Shell(AppSettings.Folder);
    }

    public Task<string?> OpenDocumentAsync(TopLevel from, string name)
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null && !File.Exists(Path.Combine(dir.FullName, "Docs", name))) dir = dir.Parent;
        if (dir == null) return Task.FromResult<string?>($"Docs/{name} was not found above the IDE's folder.");
        return Task.FromResult(Shell(Path.Combine(dir.FullName, "Docs", name)));
    }

    /// <summary>Opens a file or folder in the program Windows has for it; the reason it could not, or null.</summary>
    private static string? Shell(string target)
    {
        try
        {
            Process.Start(new ProcessStartInfo(target) { UseShellExecute = true });
            return null;
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            return $"Could not open {target}: {ex.Message}";
        }
    }

    public void ExtendFileMenu(MenuItem file, MainView view) { }
}
