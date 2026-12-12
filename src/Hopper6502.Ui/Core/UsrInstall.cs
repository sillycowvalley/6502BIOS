using System.Text;

namespace Hopper6502;

/// <summary>A file for the board's /usr: its path there and its bytes.</summary>
public sealed record UsrFile(string Path, byte[] Data);

/// <summary>
/// The sample sources that go in the v2 board's <c>/usr</c>: every C file in
/// <c>Applets/C/Samples</c> and <c>Applets/C/Tools</c> in <c>/usr/src/c</c>, every VM assembly file
/// (<c>.vma</c>) in <c>Applets/VM/Samples</c> and <c>Applets/VM/Tools</c> in <c>/usr/src/vasm</c>.
/// Read from the repository's Applets folder when asked, so new samples come along. UI-free.
/// </summary>
public static class UsrFiles
{
    /// <summary>The folders, each after the one it goes in.</summary>
    public static readonly string[] Folders = { "/usr", "/usr/src", "/usr/src/c", "/usr/src/vasm" };

    private static readonly (string From, string Extension, string To)[] Sources =
    {
        ("C/Samples", ".c", "/usr/src/c"),
        ("C/Tools", ".c", "/usr/src/c"),
        ("VM/Samples", ".vma", "/usr/src/vasm"),
        ("VM/Tools", ".vma", "/usr/src/vasm"),
    };

    /// <summary>The files, found above a folder (the IDE's by default); empty if Applets is not there.</summary>
    public static List<UsrFile> Find(string? startFolder = null)
    {
        var files = new List<UsrFile>();
        var store = HostFiles.Current;
        string? applets = RomImage.FindApplet(Path.Combine("C", "CC.asm"), startFolder) is { } cc
            ? Path.GetDirectoryName(Path.GetDirectoryName(cc)) : null;
        if (applets == null) return files;
        foreach (var (from, extension, to) in Sources)
        {
            string folder = Path.Combine(applets, from.Replace('/', Path.DirectorySeparatorChar));
            if (!store.FolderExists(folder)) continue;
            foreach (string path in store.Entries(folder)
                .Where(p => store.FileExists(p) && p.EndsWith(extension, StringComparison.OrdinalIgnoreCase))
                .OrderBy(p => p, StringComparer.Ordinal))
            {
                string name = BoardName(Path.GetFileName(path), extension);
                if (name.Length == 0 || files.Any(f => f.Path == to + "/" + name)) continue;
                files.Add(new UsrFile(to + "/" + name, store.ReadBytes(path)));
            }
        }
        return files;
    }

    /// <summary>The name on the board: the extension in lower case, at most 15 of a-z, A-Z, 0-9, '.' and '-'; "" if it cannot be.</summary>
    public static string BoardName(string fileName, string extension)
    {
        string stem = fileName[..^extension.Length];
        string name = stem + extension.ToLowerInvariant();
        bool ok = name.Length <= 15 && name.All(c => c is >= 'a' and <= 'z' or >= 'A' and <= 'Z' or >= '0' and <= '9' or '.' or '-');
        return ok ? name : "";
    }
}

/// <summary>
/// Puts the sample sources in /usr on the v2 board (Install /usr), as a person would at a terminal:
/// <c>mkdir</c> the folders (one that exists is fine), then for each file <c>receive path</c> and
/// the file as hex when the board says READY. Needs <c>/bin/mkdir</c> and <c>/bin/receive</c>
/// (Install /bin). Stops at the first error. Board text passes through. UI-free.
/// </summary>
public sealed class UsrInstall
{
    private enum Step { Folders, Command, Payload }

    private readonly IReadOnlyList<UsrFile> files;
    private readonly StringBuilder seen = new();
    private Step step;
    private int index;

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
    public string Progress => step == Step.Folders ? "Making /usr/src/c and /usr/src/vasm"
        : Done ? $"Installed {files.Count} files in /usr." : $"Installing {files[index].Path} ({index + 1} of {files.Count})";

    /// <summary>The bytes that start it: mkdir for the folders.</summary>
    public byte[] Start()
    {
        step = Step.Folders;
        seen.Clear();
        return Encoding.ASCII.GetBytes("mkdir " + string.Join(" ", UsrFiles.Folders) + "\r");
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
                return files.Count == 0 ? Array.Empty<byte>() : Command();     // "file exists" is fine
            case Step.Command:
                if (text.EndsWith("READY\n", StringComparison.Ordinal))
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
                if (!text.Contains("SAVED", StringComparison.Ordinal) || BiosShell.HasError(text))
                {
                    Error = $"receive {files[index].Path}: {text.Trim()}";
                    return Array.Empty<byte>();
                }
                index++;
                return Done ? Array.Empty<byte>() : Command();
        }
    }
}
