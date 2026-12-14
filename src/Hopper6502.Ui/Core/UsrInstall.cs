using System.Text;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>A file for the board's /usr: its path there and its bytes.</summary>
public sealed record UsrFile(string Path, byte[] Data);

/// <summary>
/// The sources that go in the v2 board's <c>/usr</c>: every C file in <c>Applets/C/Samples</c> and
/// <c>Applets/C/Tools</c> in <c>/usr/src/c</c>, every VM assembly file (<c>.vma</c>) in
/// <c>Applets/VM/Samples</c> and <c>Applets/VM/Tools</c> in <c>/usr/src/vasm</c>, the benchmarks
/// (<c>Benchmarks/*.asm</c>) and the assembly samples (<c>Applets/Asm/Samples</c>) in <c>/usr/src/asm</c>, the Integer BASIC
/// benchmarks (<c>Applets/Int/Samples/*.int</c>) in <c>/usr/src/int</c>, the Pascal benchmarks
/// (<c>Applets/Pascal/Samples/*.pas</c>) in <c>/usr/src/pas</c>, and the units asm's programs use:
/// <c>Applets/System</c> in <c>/usr/include/system</c>, <c>Interface</c> in
/// <c>/usr/include/interface</c> (asm looks there for a unit its path does not lead to) and the C
/// runtime (<c>Applets/C/Runtime</c>, for cc's programs) in <c>/usr/include/c</c>, the Pascal runtime
/// (<c>Applets/Pascal/Runtime</c>, for pas's programs) in <c>/usr/include/pas</c>, each unit
/// with its pre-built image (<see cref="UnitImage"/>, Docs/AsmUnits.md) next to it if it can have one. Names are
/// in lower case and line ends are LF alone; a file over 32767 bytes (the most a BIOS file holds) is left out. Read from the
/// repository when asked, so new files come along. UI-free.
/// </summary>
public static class UsrFiles
{
    /// <summary>The folders, each after the one it goes in.</summary>
    /// <summary>The largest file the BIOS takes (larger ones are left out).</summary>
    public const int MaxFileSize = 0x7FFF;

    public static readonly string[] Folders =
    {
        "/usr", "/usr/include", "/usr/include/system", "/usr/include/interface", "/usr/include/c", "/usr/include/pas",
        "/usr/src", "/usr/src/c", "/usr/src/vasm", "/usr/src/asm", "/usr/src/int", "/usr/src/pas",
    };

    // folders relative to the repository's root; /usr/include first, so asm's lookups find its
    // files early in the card's directory
    private static readonly (string From, string Extension, string To)[] Sources =
    {
        ("Applets/System", ".asm", "/usr/include/system"),
        ("Interface", ".asm", "/usr/include/interface"),
        ("Applets/C/Runtime", ".asm", "/usr/include/c"),
        ("Applets/Pascal/Runtime", ".asm", "/usr/include/pas"),
        ("Applets/C/Samples", ".c", "/usr/src/c"),
        ("Applets/C/Tools", ".c", "/usr/src/c"),
        ("Applets/VM/Samples", ".vma", "/usr/src/vasm"),
        ("Applets/VM/Tools", ".vma", "/usr/src/vasm"),
        ("Benchmarks", ".asm", "/usr/src/asm"),
        ("Applets/Asm/Samples", ".asm", "/usr/src/asm"),
        ("Applets/Int/Samples", ".int", "/usr/src/int"),
        ("Applets/Pascal/Samples", ".pas", "/usr/src/pas"),
    };

    /// <summary>Where the C runtime goes: every program cc makes uses it.</summary>
    public const string CRuntimeFolder = "/usr/include/c";

    /// <summary>The C runtime's files (in <see cref="CRuntimeFolder"/>), found as <see cref="Find"/> finds them.</summary>
    public static List<UsrFile> CRuntime(string? startFolder = null)
    {
        var files = Find(startFolder).Where(f => f.Path.StartsWith(CRuntimeFolder + "/", StringComparison.Ordinal)).ToList();
        var images = files.Where(f => f.Path.EndsWith(".u", StringComparison.Ordinal)).Select(f => f.Path).ToList();
        if (images.Count > 0) files.Insert(0, new UsrFile(UnitImage.IndexPath, UnitImage.Index(images)));
        return files;
    }


    /// <summary>
    /// The files, found above a folder (the IDE's by default); empty if Applets is not there.
    /// A source over <see cref="MaxFileSize"/> is left out, and named (from the repository's
    /// root) in <paramref name="leftOut"/> if given, for the IDE to say so.
    /// </summary>
    public static List<UsrFile> Find(string? startFolder = null, List<string>? leftOut = null)
    {
        var files = new List<UsrFile>();
        var store = HostFiles.Current;
        string? root = RomImage.FindApplet(Path.Combine("C", "CC.asm"), startFolder) is { } cc
            ? Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(cc))) : null;
        if (root == null) return files;
        var units = new List<(UsrFile File, string Path)>();
        foreach (var (from, extension, to) in Sources)
        {
            string folder = Path.Combine(root, from.Replace('/', Path.DirectorySeparatorChar));
            if (!store.FolderExists(folder)) continue;
            foreach (string path in store.Entries(folder)
                .Where(p => store.FileExists(p) && p.EndsWith(extension, StringComparison.OrdinalIgnoreCase))
                .OrderBy(p => p, StringComparer.Ordinal))
            {
                string name = BoardName(Path.GetFileName(path));
                if (name.Length == 0 || files.Any(f => f.Path == to + "/" + name)) continue;
                byte[] data = WithoutCarriageReturns(store.ReadBytes(path));
                if (data.Length > MaxFileSize)                    // too big for a BIOS file
                {
                    leftOut?.Add($"{from}/{Path.GetFileName(path)} ({data.Length:N0} bytes)");
                    continue;
                }
                files.Add(new UsrFile(to + "/" + name, data));
                if (to.StartsWith("/usr/include/", StringComparison.Ordinal)) units.Add((files[^1], path));
            }
        }
        // each unit's pre-built image beside it (Docs/AsmUnits.md), for a unit that can have one
        string Text(string p) => Encoding.ASCII.GetString(WithoutCarriageReturns(store.ReadBytes(p)));
        var listed = new List<string>();
        foreach (var (unit, path) in units)
        {
            if (unit.Data.Length < UnitImage.MinSource) continue;   // quicker read from its source
            var context = Context(root, path.Contains(Path.Combine("C", "Runtime"), StringComparison.Ordinal) ? "Applets/C/Runtime" : "Applets/System");
            byte[]? image = UnitImage.Build(path, unit.Data, context, out _, p => store.FileExists(p) ? Text(p) : null);
            if (image == null) continue;
            string imagePath = unit.Path[..(unit.Path.LastIndexOf('/') + 1)] + UnitImage.FileName(unit.Path[(unit.Path.LastIndexOf('/') + 1)..]);
            if (image.Length > MaxFileSize)                         // too big for a BIOS file
            {
                leftOut?.Add($"{imagePath} ({image.Length:N0} bytes)");
                continue;
            }
            files.Insert(files.IndexOf(unit) + 1, new UsrFile(imagePath, image));   // next to it: found soon after it
            listed.Add(imagePath);
        }
        if (listed.Count > 0) files.Insert(0, new UsrFile(UnitImage.IndexPath, UnitImage.Index(listed)));
        return files;
    }

    /// <summary>
    /// The units an image of a unit in a folder is built with (<see cref="UnitImage.Build"/>):
    /// the folder's units, Definitions (or the C runtime's CZP) first.
    /// </summary>
    private static List<string> Context(string root, string from)
    {
        var store = HostFiles.Current;
        string folder = Path.Combine(root, from.Replace('/', Path.DirectorySeparatorChar));
        string first = Path.Combine(folder, from.EndsWith("Runtime", StringComparison.Ordinal) ? "CZP.asm" : "Definitions.asm");
        return new[] { first }.Concat(store.Entries(folder)
            .Where(p => p != first && p.EndsWith(".asm", StringComparison.OrdinalIgnoreCase) && store.FileExists(p))
            .OrderBy(p => p, StringComparer.Ordinal)).ToList();
    }

    /// <summary>
    /// A source with Windows line ends (CR LF) as the board keeps it, with LF alone: the board's
    /// tools need no CR, the card is spared a byte a line, and a file's size is the same
    /// whichever way git checked it out.
    /// </summary>
    public static byte[] WithoutCarriageReturns(byte[] data) =>
        Array.IndexOf(data, (byte)'\r') < 0 ? data : data.Where(b => b != (byte)'\r').ToArray();

    /// <summary>The message for files <see cref="Find"/> left out, or null if none were.</summary>
    public static string? LeftOutMessage(IReadOnlyList<string> leftOut) => leftOut.Count == 0 ? null
        : $"Left out of /usr, larger than {MaxFileSize:N0} bytes (the most a BIOS file holds): {string.Join(", ", leftOut)}.";

    /// <summary>
    /// The name on the board: in lower case, at most 15 of a-z, 0-9, '.' and '-' ("" if it cannot
    /// be). An assembly source too long for that loses its ".asm" (asm finds "biosinterface").
    /// </summary>
    public static string BoardName(string fileName)
    {
        string name = fileName.ToLowerInvariant();
        if (name.Length > 15 && name.EndsWith(".asm", StringComparison.Ordinal)) name = name[..^4];
        bool ok = name.Length <= 15 && name.All(c => c is >= 'a' and <= 'z' or >= '0' and <= '9' or '.' or '-');
        return ok ? name : "";
    }
}

/// <summary>
/// Puts the sources in /usr on the v2 board (Install /usr), as a person would at a terminal:
/// <c>mkdir</c> each folder (one that exists is fine), then for each file <c>receive path</c> and
/// the file as hex when the board says ready. Needs <c>/bin/mkdir</c> and <c>/bin/receive</c>
/// (Install /bin). Stops at the first error. Board text passes through. UI-free.
/// </summary>
public sealed class UsrInstall
{
    private enum Step { Folders, Command, Payload }

    private readonly IReadOnlyList<UsrFile> files;
    private readonly StringBuilder seen = new();
    private Step step;
    private int index;
    private int folder;

    public UsrInstall(IReadOnlyList<UsrFile> files) => this.files = files;

    /// <summary>True once every file is on the board.</summary>
    public bool Done => index >= files.Count;

    /// <summary>Why it stopped, or null.</summary>
    public string? Error { get; private set; }

    /// <summary>True while it is still installing.</summary>
    public bool Running => !Done && Error == null;

    /// <summary>Files installed so far.</summary>
    public int Installed => index;

    /// <summary>For the status line: "Installing /usr/src/c/hello.c (1 of 20)".</summary>
    public string Progress => step == Step.Folders ? $"Making {UsrFiles.Folders[folder]}"
        : Done ? $"Installed {files.Count} files in /usr." : $"Installing {files[index].Path} ({index + 1} of {files.Count})";

    /// <summary>The bytes that start it: mkdir for the first folder.</summary>
    public byte[] Start()
    {
        folder = 0;
        return MakeFolder();
    }

    private byte[] MakeFolder()
    {
        step = Step.Folders;
        seen.Clear();
        return Encoding.ASCII.GetBytes("mkdir " + UsrFiles.Folders[folder] + "\r");
    }

    private byte[] Command()
    {
        step = Step.Command;
        seen.Clear();
        return Encoding.ASCII.GetBytes("receive " + files[index].Path + "\r");
    }

    /// <summary>A byte from the board (show it). Returns what to send back, if anything.</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        seen.Append((char)b);
        string text = seen.ToString().Replace("\r", "");
        switch (step)
        {
            case Step.Folders:
                if (!text.Contains('\n') || !BiosShell.Unix.EndsWithPrompt(text)) return Array.Empty<byte>();
                if (text.Contains("not found", StringComparison.OrdinalIgnoreCase))
                {
                    Error = "mkdir is not in /bin: Install /bin first.";
                    return Array.Empty<byte>();
                }
                folder++;                                                       // "file exists" is fine
                if (folder < UsrFiles.Folders.Length) return MakeFolder();
                return files.Count == 0 ? Array.Empty<byte>() : Command();
            case Step.Command:
                if (text.EndsWith("ready\n", StringComparison.OrdinalIgnoreCase))
                {
                    step = Step.Payload;
                    seen.Clear();
                    return Encoding.ASCII.GetBytes(AppletUploader.ReceivePayload(files[index].Data));
                }
                if (text.Contains('\n') && BiosShell.Unix.EndsWithPrompt(text))
                {
                    Error = text.Contains("not found", StringComparison.OrdinalIgnoreCase)
                        ? "receive is not in /bin: Install /bin first."
                        : $"receive {files[index].Path}: {text.Trim()}";
                    return Array.Empty<byte>();
                }
                return Array.Empty<byte>();
            default:
                if (!BiosShell.Unix.EndsWithPrompt(text)) return Array.Empty<byte>();
                if (!text.Contains("saved", StringComparison.OrdinalIgnoreCase) || BiosShell.HasError(text))
                {
                    Error = $"receive {files[index].Path}: {text.Trim()}";
                    return Array.Empty<byte>();
                }
                index++;
                return Done ? Array.Empty<byte>() : Command();
        }
    }
}
