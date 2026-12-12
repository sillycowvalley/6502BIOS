namespace Hopper6502;

/// <summary>
/// The files the IDE reads and writes: on Windows the disk (<see cref="LocalFileStore"/>), in the
/// browser files kept in the browser with the repository's folders built in. Paths are full paths
/// of the store (C:\... on Windows, /BIOS/BIOS.asm in the browser). UI-free.
/// </summary>
public interface IFileStore
{
    bool FileExists(string path);

    bool FolderExists(string path);

    /// <summary>The files and folders in a folder, as full paths (none when it is not there).</summary>
    IEnumerable<string> Entries(string folder);

    string ReadText(string path);

    void WriteText(string path, string text);

    byte[] ReadBytes(string path);

    /// <summary>The first bytes of a file, at most <paramref name="count"/>.</summary>
    byte[] ReadBytes(string path, int count);

    void WriteBytes(string path, byte[] bytes);

    void Delete(string path);

    void CreateFolder(string path);

    DateTime LastWriteUtc(string path);

    long Length(string path);

    /// <summary>True when the file cannot be written (the browser's built-in folders).</summary>
    bool IsReadOnly(string path);

    /// <summary>Calls changed (on any thread) when another program changes the file; null where nothing is watched.</summary>
    IDisposable? Watch(string path, Action changed);

    /// <summary>Where the IDE's own files are searched from, upwards (the repository's BIOS, Applets, Docs).</summary>
    string AppFolder { get; }

    /// <summary>The folder of the settings, the card and flash images and other per-user files.</summary>
    string SettingsFolder { get; }

    /// <summary>Where a read-only program's build outputs (.hex, .bin, .lst) go; null where every program's folder can be written.</summary>
    string? ReadOnlyOutputFolder { get; }
}

/// <summary>The store in use: the disk, unless the app's platform sets another.</summary>
public static class HostFiles
{
    public static IFileStore Current { get; set; } = new LocalFileStore();

    /// <summary>The file's text, or null when it is not there.</summary>
    public static string? TryReadText(string path) => Current.FileExists(path) ? Current.ReadText(path) : null;

    /// <summary>The entries of a folder, or null when it is not one (for the assembler's case matching).</summary>
    public static IEnumerable<string>? ListFolder(string folder) => Current.FolderExists(folder) ? Current.Entries(folder) : null;
}

/// <summary>The computer's own disk, through System.IO.</summary>
public sealed class LocalFileStore : IFileStore
{
    public bool FileExists(string path) => File.Exists(path);

    public bool FolderExists(string path) => Directory.Exists(path);

    public IEnumerable<string> Entries(string folder) =>
        Directory.Exists(folder) ? Directory.EnumerateFileSystemEntries(folder) : Enumerable.Empty<string>();

    public string ReadText(string path) => File.ReadAllText(path);

    public void WriteText(string path, string text) => File.WriteAllText(path, text);

    public byte[] ReadBytes(string path) => File.ReadAllBytes(path);

    public byte[] ReadBytes(string path, int count)
    {
        using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        var bytes = new byte[(int)Math.Min(file.Length, count)];
        file.ReadExactly(bytes);
        return bytes;
    }

    public void WriteBytes(string path, byte[] bytes) => File.WriteAllBytes(path, bytes);

    public void Delete(string path) => File.Delete(path);

    public void CreateFolder(string path) => Directory.CreateDirectory(path);

    public DateTime LastWriteUtc(string path) => File.GetLastWriteTimeUtc(path);

    public long Length(string path) => new FileInfo(path).Length;

    public bool IsReadOnly(string path) => false;

    public IDisposable? Watch(string path, Action changed)
    {
        string? directory = Path.GetDirectoryName(path);
        if (directory == null || !Directory.Exists(directory)) return null;
        try
        {
            var watcher = new FileSystemWatcher(directory, Path.GetFileName(path))
            {
                NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size,
            };
            watcher.Changed += (_, _) => changed();
            watcher.Created += (_, _) => changed();
            watcher.Renamed += (_, _) => changed();
            watcher.EnableRaisingEvents = true;
            return watcher;
        }
        catch (Exception ex) when (ex is IOException or ArgumentException or PlatformNotSupportedException)
        {
            return null; // no watching on this file system: Reload still works
        }
    }

    public string AppFolder => AppContext.BaseDirectory;

    public string? ReadOnlyOutputFolder => null;

    public string SettingsFolder
    {
        get
        {
            string folder = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            if (string.IsNullOrEmpty(folder)) folder = AppContext.BaseDirectory;
            return Path.Combine(folder, "Hopper6502");
        }
    }
}
