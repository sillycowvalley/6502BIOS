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
/// (<c>Applets/Pascal/Samples/*.pas</c>) in <c>/usr/src/pas</c>, the GIBL programs
/// (<c>Applets/GIBL/Samples/*.bas</c>), GIBL in Pascal (<c>Applets/GIBL/giblp.pas</c> and its
/// <c>.inc</c> files), GIBL's licence and manual in <c>/usr/src/gibl</c>, Pascal-P4 in <c>/usr/src/p4</c> (pint, prun and pasm's
/// sources in <c>Applets/Pascal/P4</c>, the samples and their P-code in
/// <c>Applets/Pascal/P4/Samples</c>, P4's licence, and pcom's code file in the pieces join takes, made from
/// <c>Applets/Pascal/P4/pcom.p4</c> by <see cref="P4Code"/>: pcom.pas and pcom.p4 are too big to
/// send), the Folio programs
/// (<c>Applets/Folio/Samples/*.fol</c>) in <c>/usr/src/folio</c>, and the units asm's programs use:
/// <c>Applets/System</c> in <c>/usr/include/system</c>, <c>Interface</c> in
/// <c>/usr/include/interface</c> (asm looks there for a unit its path does not lead to) and the C
/// runtime (<c>Applets/C/Runtime</c>, for cc's programs) in <c>/usr/include/c</c>, the Pascal runtime
/// (<c>Applets/Pascal/Runtime</c>, for pas's programs) in <c>/usr/include/pas</c>, the pre-built
/// image (<see cref="UnitImage"/>, Docs/AsmUnits.md) of each unit that can have one in the same
/// folder of <c>/usr/lib</c> (<c>/usr/lib/system/float.u</c>) and their list (<c>/usr/lib/images</c>), play's
/// music (<c>Applets/Sound/*.snd</c>) in <c>/usr/lib/music</c>, paint's
/// pictures (<c>Applets/Paint/*.pic</c>) in <c>/usr/lib/pictures</c>, and the
/// manual's pages (<c>Docs/Man/man1/*.1</c>) in <c>/usr/man/man1</c>, for <c>man</c>. Names are
/// in lower case (but pcom's pieces, named as pasm names them) and line ends are LF alone; a file over 32767 bytes (the most a BIOS file holds) is left out. Read from the
/// repository when asked, so new files come along. UI-free.
/// </summary>
public static class UsrFiles
{
    /// <summary>The largest file the BIOS takes (larger ones are left out).</summary>
    public const int MaxFileSize = 0x7FFF;

    /// <summary>
    /// The widest line a source in /usr/src may have: 79 columns, so <c>cat</c> or <c>more</c>
    /// shows it on the board's 80-column console without wrapping. A line of exactly 80 leaves
    /// the cursor past the last column: the IDE's console waits for the next character to wrap,
    /// as a VT100 does, but many terminals wrap at once, and <c>more</c> counts such a line as two. Tabs count to the next multiple of 8, as the console shows them
    /// (<see cref="Columns"/>).
    /// </summary>
    public const int MaxSourceColumns = 79;

    /// <summary>The columns a line takes on the console, a tab moving to the next multiple of 8.</summary>
    public static int Columns(string line)
    {
        int column = 0;
        foreach (char c in line) column = c == '\t' ? (column / 8 + 1) * 8 : c == '\r' ? column : column + 1;
        return column;
    }

    /// <summary>The folders, each after the one it goes in.</summary>
    public static readonly string[] Folders =
    {
        "/usr", "/usr/include", "/usr/include/system", "/usr/include/interface", "/usr/include/c", "/usr/include/pas",
        "/usr/lib", "/usr/lib/system", "/usr/lib/interface", "/usr/lib/c", "/usr/lib/pas", "/usr/lib/music", "/usr/lib/pictures",
        "/usr/src", "/usr/src/c", "/usr/src/vasm", "/usr/src/asm", "/usr/src/int", "/usr/src/pas", "/usr/src/gibl", "/usr/src/p4", "/usr/src/folio",
        "/usr/man", "/usr/man/man1",
    };

    /// <summary>The extension of play's sound files: words, not text, so a 0x0D in one stays.</summary>
    private const string Music = ".snd";

    /// <summary>The extension of paint's pictures, bytes too.</summary>
    private const string Pictures = ".pic";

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
        ("Applets/GIBL/Samples", ".bas", "/usr/src/gibl"),
        ("Applets/GIBL", ".pas", "/usr/src/gibl"),
        ("Applets/GIBL", ".inc", "/usr/src/gibl"),
        ("Applets/Pascal/P4", ".pas", P4Folder),
        ("Applets/Pascal/P4", ".inc", P4Folder),
        ("Applets/Pascal/P4/Samples", ".pas", P4Folder),
        ("Applets/Pascal/P4/Samples", ".p4", P4Folder),
        ("Applets/Folio/Samples", ".fol", "/usr/src/folio"),
        ("Applets/Sound", Music, "/usr/lib/music"),
        ("Applets/Paint", Pictures, "/usr/lib/pictures"),
        ("Docs/Man/man1", ".1", "/usr/man/man1"),          // a new section: a line here and its folder above
    };

    // single files, beside the files they cover: each licence goes with its program's sources
    private static readonly (string From, string To)[] Singles =
    {
        ("Applets/GIBL/LICENSE", "/usr/src/gibl"),
        ("Applets/GIBL/MANUAL.TXT", "/usr/src/gibl"),
        ("Applets/Pascal/P4/LICENSE", "/usr/src/p4"),
    };

    /// <summary>Where Pascal-P4 goes (Applets/Pascal/Docs/P4.md).</summary>
    public const string P4Folder = "/usr/src/p4";

    /// <summary>
    /// Sources not sent (from the repository's root): pcom.pas (167 KB) is too big for a BIOS
    /// file, and pcom runs on the board as its code file, sent in pieces.
    /// </summary>
    private static readonly string[] NotSent = { "Applets/Pascal/P4/pcom.pas" };

    /// <summary>pcom's P-code (pcom.pas compiled by itself), which its code file's pieces are made of.</summary>
    private const string PcomCode = "Applets/Pascal/P4/pcom.p4";

    /// <summary>Where the C runtime goes: every program cc makes uses it.</summary>
    public const string CRuntimeFolder = "/usr/include/c";

    /// <summary>Where the C runtime's pre-built images go.</summary>
    public const string CRuntimeImageFolder = "/usr/lib/c";

    /// <summary>
    /// The C runtime's files (in <see cref="CRuntimeFolder"/>) and their images (in
    /// <see cref="CRuntimeImageFolder"/>, listed first in <see cref="UnitImage.IndexPath"/>),
    /// found as <see cref="Find"/> finds them.
    /// </summary>
    public static List<UsrFile> CRuntime(string? startFolder = null)
    {
        var files = Find(startFolder).Where(f => f.Path.StartsWith(CRuntimeFolder + "/", StringComparison.Ordinal)
            || f.Path.StartsWith(CRuntimeImageFolder + "/", StringComparison.Ordinal)).ToList();
        var images = files.Where(f => f.Path.EndsWith(".u", StringComparison.Ordinal)).Select(f => f.Path).ToHashSet();
        var listed = files.Where(f => UnitImage.ImagePath(f.Path) is { } i && images.Contains(i)).Select(f => f.Path).ToList();
        if (listed.Count > 0) files.Insert(0, new UsrFile(UnitImage.IndexPath, UnitImage.Index(listed)));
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
                if (NotSent.Contains(from + "/" + Path.GetFileName(path), StringComparer.OrdinalIgnoreCase)) continue;
                string name = BoardName(Path.GetFileName(path));
                if (name.Length == 0 || files.Any(f => f.Path == to + "/" + name)) continue;
                byte[] data = store.ReadBytes(path);
                if (extension is not (Music or Pictures)) data = WithoutCarriageReturns(data);
                if (data.Length > MaxFileSize)                    // too big for a BIOS file
                {
                    leftOut?.Add($"{from}/{Path.GetFileName(path)} ({data.Length:N0} bytes)");
                    continue;
                }
                files.Add(new UsrFile(to + "/" + name, data));
                if (to.StartsWith("/usr/include/", StringComparison.Ordinal)) units.Add((files[^1], path));
            }
        }
        foreach (var (from, to) in Singles)
        {
            string path = Path.Combine(root, from.Replace('/', Path.DirectorySeparatorChar));
            if (!store.FileExists(path)) continue;
            byte[] data = WithoutCarriageReturns(store.ReadBytes(path));
            if (data.Length > MaxFileSize) { leftOut?.Add($"{from} ({data.Length:N0} bytes)"); continue; }
            files.Add(new UsrFile(to + "/" + BoardName(Path.GetFileName(path)), data));
        }
        // pcom's code file in the pieces join takes (pcom.j-, pcom.j0 ... pcom.jF), beside P4's
        // sources, named as pasm names them (names are case-sensitive on the card)
        string pcom = Path.Combine(root, PcomCode.Replace('/', Path.DirectorySeparatorChar));
        if (store.FileExists(pcom))
        {
            string code = Encoding.ASCII.GetString(WithoutCarriageReturns(store.ReadBytes(pcom)));
            foreach (var (piece, data) in P4Code.Assemble("pcom", code, P4Code.PrunStore).OrderBy(p => p.Key, StringComparer.Ordinal))
                files.Add(new UsrFile(P4Folder + "/" + piece, data));
        }
        // each unit's pre-built image in /usr/lib (Docs/AsmUnits.md), for a unit that can have one
        string Text(string p) => Encoding.ASCII.GetString(WithoutCarriageReturns(store.ReadBytes(p)));
        var listed = new List<string>();
        foreach (var (unit, path) in units)
        {
            if (!UnitImage.WantsImage(unit.Path, unit.Data.Length)) continue;   // quicker read from its source
            if (UnitImage.ImagePath(unit.Path) is not { } imagePath) continue;   // (a name that lost its .asm)
            var context = Context(root, path.Contains(Path.Combine("C", "Runtime"), StringComparison.Ordinal) ? "Applets/C/Runtime" : "Applets/System");
            byte[]? image = UnitImage.Build(path, unit.Data, context, out _, p => store.FileExists(p) ? Text(p) : null);
            if (image == null) continue;
            if (image.Length > MaxFileSize)                         // too big for a BIOS file
            {
                leftOut?.Add($"{imagePath} ({image.Length:N0} bytes)");
                continue;
            }
            files.Insert(files.IndexOf(unit) + 1, new UsrFile(imagePath, image));
            listed.Add(unit.Path);
        }
        if (listed.Count > 0) files.Insert(0, new UsrFile(UnitImage.IndexPath, UnitImage.Index(listed)));
        return files;
    }

    /// <summary>
    /// The unit an image of a unit in a folder is built with (<see cref="UnitImage.Build"/>), as
    /// the board's mku builds it: Definitions (or the C runtime's CZP).
    /// </summary>
    private static List<string> Context(string root, string from)
    {
        string folder = Path.Combine(root, from.Replace('/', Path.DirectorySeparatorChar));
        return new List<string> { Path.Combine(folder, from.EndsWith("Runtime", StringComparison.Ordinal) ? "CZP.asm" : "Definitions.asm") };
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
