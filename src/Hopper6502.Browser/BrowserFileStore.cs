using System.Reflection;
using System.Runtime.InteropServices.JavaScript;
using System.Text;

namespace Hopper6502;

/// <summary>The browser's local storage for this site: text by key, kept between visits.</summary>
public static partial class LocalStorage
{
    [JSImport("globalThis.localStorage.getItem")] private static partial string? GetItem(string key);
    [JSImport("globalThis.localStorage.setItem")] private static partial void SetItem(string key, string value);
    [JSImport("globalThis.localStorage.removeItem")] private static partial void RemoveItem(string key);
    [JSImport("globalThis.localStorage.key")] private static partial string? KeyAt(int index);

    /// <summary>The text kept under the key, or null (none, or the browser refuses storage).</summary>
    public static string? Get(string key)
    {
        try
        {
            return GetItem(key);
        }
        catch (JSException)
        {
            return null;
        }
    }

    /// <summary>Keeps the text under the key; the reason it could not, or null.</summary>
    public static string? Set(string key, string value)
    {
        try
        {
            SetItem(key, value);
            return null;
        }
        catch (JSException ex)
        {
            return ex.Message.Split('\n')[0];
        }
    }

    public static void Remove(string key)
    {
        try
        {
            RemoveItem(key);
        }
        catch (JSException)
        {
        }
    }

    /// <summary>Every key kept (none if the browser refuses storage).</summary>
    public static List<string> Keys()
    {
        var keys = new List<string>();
        try
        {
            int count = JSHost.GlobalThis.GetPropertyAsJSObject("localStorage")?.GetPropertyAsInt32("length") ?? 0;
            for (int i = 0; i < count; i++)
                if (KeyAt(i) is { } key) keys.Add(key);
        }
        catch (JSException)
        {
        }
        return keys;
    }
}

/// <summary>
/// The IDE's files in the browser, shaped like the repository: /BIOS, /Interface, /Applets,
/// /Benchmarks and /Docs are carried inside the IDE and read only; the user's own files and
/// folders (anywhere else, /Projects to start with) are kept in this browser's local storage,
/// so they are there on the next visit. The board's card and flash images (in /.hopper) are kept
/// in the browser's IndexedDB (<see cref="ImageStore"/>), being too big for local storage.
/// Letter case is ignored, as on Windows.
/// </summary>
public sealed class BrowserFileStore : IFileStore
{
    private const string FilePrefix = "hopper6502.file:";
    private const string FolderPrefix = "hopper6502.folder:";

    /// <summary>The folders the IDE carries, read only.</summary>
    public static readonly string[] BuiltInFolders = { "BIOS", "Interface", "Applets", "Benchmarks", "Docs" };

    /// <summary>Where the user's files start.</summary>
    public const string ProjectsFolder = "/Projects";

    /// <summary>The board's images, kept in IndexedDB.</summary>
    public const string SessionFolder = "/.hopper";

    private static readonly Assembly Me = typeof(BrowserFileStore).Assembly;
    private static readonly DateTime BuiltInTime = new(2000, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    private readonly Dictionary<string, string> builtIn = new(StringComparer.OrdinalIgnoreCase);     // path → resource
    private readonly Dictionary<string, byte[]> files = new(StringComparer.OrdinalIgnoreCase);       // the user's and the session's
    private readonly Dictionary<string, DateTime> written = new(StringComparer.OrdinalIgnoreCase);
    private readonly HashSet<string> folders = new(StringComparer.OrdinalIgnoreCase) { "/" };
    private readonly Dictionary<string, string> spelling = new(StringComparer.OrdinalIgnoreCase);    // path → as first written

    private readonly HashSet<string> saving = new(StringComparer.OrdinalIgnoreCase);     // images being written to IndexedDB
    private readonly HashSet<string> saveAgain = new(StringComparer.OrdinalIgnoreCase);  // changed again meanwhile

    /// <param name="images">The images IndexedDB kept (path → bytes), read before the IDE starts.</param>
    public BrowserFileStore(IReadOnlyDictionary<string, byte[]>? images = null)
    {
        foreach (string resource in Me.GetManifestResourceNames())
        {
            if (!resource.StartsWith("files/", StringComparison.Ordinal)) continue;
            string path = "/" + resource["files/".Length..].Replace('\\', '/');
            builtIn[path] = resource;
            Remember(path);
            AddFolders(path);
        }
        foreach (string key in LocalStorage.Keys())
        {
            if (key.StartsWith(FolderPrefix, StringComparison.Ordinal))
            {
                string path = key[FolderPrefix.Length..];
                Remember(path);
                folders.Add(path);
                AddFolders(path);
            }
            else if (key.StartsWith(FilePrefix, StringComparison.Ordinal) && LocalStorage.Get(key) is { } kept)
            {
                string path = key[FilePrefix.Length..];
                files[path] = Decode(kept);
                written[path] = DateTime.UtcNow;
                Remember(path);
                AddFolders(path);
            }
        }
        folders.Add(ProjectsFolder);
        Remember(ProjectsFolder);
        folders.Add(SessionFolder);
        Remember(SessionFolder);
        foreach (var (path, bytes) in images ?? new Dictionary<string, byte[]>())
        {
            string p = Normal(path);
            if (!IsSession(p)) continue;
            files[p] = bytes;
            written[p] = DateTime.UtcNow;
            Remember(p);
            AddFolders(p);
        }
    }

    /// <summary>A path of this store: absolute, with / between names and no . or .. in it.</summary>
    public static string Normal(string path)
    {
        string full = Path.GetFullPath(path.Replace('\\', '/'));
        return full.Length > 1 ? full.TrimEnd('/') : full;
    }

    private void Remember(string path)
    {
        spelling.TryAdd(path, path);
        // the folders above too, as first seen
        for (string? up = Path.GetDirectoryName(path); !string.IsNullOrEmpty(up) && up != "/"; up = Path.GetDirectoryName(up))
            spelling.TryAdd(up, up);
    }

    private void AddFolders(string path)
    {
        for (string? up = Path.GetDirectoryName(path); !string.IsNullOrEmpty(up); up = Path.GetDirectoryName(up))
            folders.Add(up);
    }

    /// <summary>True for a path in a built-in folder (or the folder itself).</summary>
    public static bool IsBuiltIn(string path)
    {
        string normal = Normal(path);
        return BuiltInFolders.Any(f => normal.Equals("/" + f, StringComparison.OrdinalIgnoreCase)
            || normal.StartsWith("/" + f + "/", StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>True for a path whose files are kept for this visit only.</summary>
    private static bool IsSession(string path) =>
        path.Equals(SessionFolder, StringComparison.OrdinalIgnoreCase) || path.StartsWith(SessionFolder + "/", StringComparison.OrdinalIgnoreCase);

    public bool FileExists(string path)
    {
        string p = Normal(path);
        return builtIn.ContainsKey(p) || files.ContainsKey(p);
    }

    public bool FolderExists(string path) => folders.Contains(Normal(path));

    public IEnumerable<string> Entries(string folder)
    {
        string f = Normal(folder);
        if (!folders.Contains(f)) return Enumerable.Empty<string>();
        string prefix = f == "/" ? "/" : f + "/";
        bool Inside(string p) => p.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) && p.Length > prefix.Length && p.IndexOf('/', prefix.Length) < 0;
        return folders.Where(Inside).Concat(builtIn.Keys.Where(Inside)).Concat(files.Keys.Where(Inside))
            .Select(p => spelling.TryGetValue(p, out var s) ? s : p)
            .Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(p => p, StringComparer.OrdinalIgnoreCase).ToList();
    }

    public string ReadText(string path) => Encoding.UTF8.GetString(ReadBytes(path));

    public void WriteText(string path, string text) => WriteBytes(path, Encoding.UTF8.GetBytes(text));

    public byte[] ReadBytes(string path)
    {
        string p = Normal(path);
        if (files.TryGetValue(p, out var bytes)) return bytes;
        if (builtIn.TryGetValue(p, out var resource)) return Resource(resource);
        throw new FileNotFoundException($"{path} is not there.");
    }

    /// <summary>Something the IDE carries, by its resource name.</summary>
    internal static byte[] Resource(string name)
    {
        using var stream = Me.GetManifestResourceStream(name)!;
        using var memory = new MemoryStream();
        stream.CopyTo(memory);
        return memory.ToArray();
    }

    public byte[] ReadBytes(string path, int count)
    {
        byte[] all = ReadBytes(path);
        return all.Length <= count ? all : all.AsSpan(0, count).ToArray();
    }

    public void WriteBytes(string path, byte[] bytes)
    {
        string p = Normal(path);
        if (IsReadOnly(p)) throw new UnauthorizedAccessException($"{p} is one of the IDE's own files, which stay as they are.");
        string? folder = Path.GetDirectoryName(p);
        if (folder != null && !folders.Contains(folder)) throw new DirectoryNotFoundException($"There is no folder {folder}.");
        if (!IsSession(p) && LocalStorage.Set(FilePrefix + Spelled(p), Encode(bytes)) is { } problem)
            throw new IOException($"this browser would not keep it ({problem}). Download your files with File → Download All My Files, then delete some.");
        if (IsSession(p)) bytes = (byte[])bytes.Clone();   // the board's live image: keep it as it is now
        files[p] = bytes;
        written[p] = DateTime.UtcNow;
        Remember(p);
        if (IsSession(p)) Keep(p);
    }

    /// <summary>Writes an image to IndexedDB in the background, once at a time; a change meanwhile is written after.</summary>
    private async void Keep(string path)
    {
        if (!saving.Add(path))
        {
            saveAgain.Add(path);
            return;
        }
        try
        {
            do
            {
                saveAgain.Remove(path);
                if (!files.TryGetValue(path, out var bytes)) break;
                if (await ImageStore.SaveAsync(path, bytes) is { } problem)
                {
                    ImageProblem?.Invoke($"The browser would not keep {Path.GetFileName(path)}: {problem}. It is kept for this visit only.");
                    break;
                }
            }
            while (saveAgain.Contains(path));
        }
        finally
        {
            saving.Remove(path);
        }
    }

    /// <summary>Raised when an image could not be kept between visits.</summary>
    public event Action<string>? ImageProblem;

    /// <summary>The path as first written (the key it is kept under).</summary>
    private string Spelled(string path) => spelling.TryGetValue(path, out var s) ? s : path;

    public void Delete(string path)
    {
        string p = Normal(path);
        if (IsReadOnly(p)) throw new UnauthorizedAccessException($"{p} is one of the IDE's own files, which stay as they are.");
        if (files.Remove(p))
        {
            if (IsSession(p)) _ = ImageStore.RemoveAsync(p);
            else LocalStorage.Remove(FilePrefix + Spelled(p));
            written.Remove(p);
        }
    }

    public void CreateFolder(string path)
    {
        string p = Normal(path);
        if (folders.Contains(p)) return;
        if (IsReadOnly(p)) throw new UnauthorizedAccessException($"The IDE's own folders ({string.Join(", ", BuiltInFolders)}) stay as they are.");
        string? up = Path.GetDirectoryName(p);
        if (up != null && !folders.Contains(up)) CreateFolder(up);
        folders.Add(p);
        Remember(p);
        if (!IsSession(p)) LocalStorage.Set(FolderPrefix + Spelled(p), "");
    }

    public DateTime LastWriteUtc(string path) => written.TryGetValue(Normal(path), out var when) ? when : BuiltInTime;

    public long Length(string path) => ReadBytes(path).LongLength;

    public bool IsReadOnly(string path) => IsBuiltIn(path);

    public IDisposable? Watch(string path, Action changed) => null;

    public string AppFolder => "/";

    public string SettingsFolder => SessionFolder;

    /// <summary>A built-in program's .hex (to send to the real board, say) goes in /Projects.</summary>
    public string? ReadOnlyOutputFolder => ProjectsFolder;

    /// <summary>The user's own files (not the built-in ones, not the session's), by path.</summary>
    public IEnumerable<string> UserFiles() => files.Keys.Where(p => !IsSession(p)).Select(Spelled).OrderBy(p => p, StringComparer.OrdinalIgnoreCase);

    // Text that is valid UTF-8 is kept as it is ("t:"), anything else in base 64 ("b:").
    private static string Encode(byte[] bytes)
    {
        try
        {
            string text = new UTF8Encoding(false, true).GetString(bytes);
            if (!text.Contains('\0')) return "t:" + text;
        }
        catch (DecoderFallbackException)
        {
        }
        return "b:" + Convert.ToBase64String(bytes);
    }

    private static byte[] Decode(string kept)
    {
        if (kept.StartsWith("b:", StringComparison.Ordinal))
        {
            try
            {
                return Convert.FromBase64String(kept[2..]);
            }
            catch (FormatException)
            {
                return Array.Empty<byte>();
            }
        }
        return Encoding.UTF8.GetBytes(kept.StartsWith("t:", StringComparison.Ordinal) ? kept[2..] : kept);
    }
}
