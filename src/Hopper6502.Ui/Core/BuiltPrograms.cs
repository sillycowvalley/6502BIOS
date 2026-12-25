using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>
/// The programs for the board (<c>/bin</c>, Hopper's VMs) and its BIOS as they were last built, so that one is built again only when
/// something it is made from has changed: packing one (<c>SMALLCODE</c>, Docs/Assembler.md) takes seconds. The IDE in the
/// browser starts with those that were built when it was published (<see cref="Load"/>). UI-free, and safe on any thread.
/// </summary>
public static class BuiltPrograms
{
    private const string Header = "BUILT2";

    /// <summary>A build, and each file it asked for with a hash of the text it got (null if it was not there).</summary>
    private sealed record Kept(List<(string Path, string? Hash)> Read, AssemblyResult Result);

    /// <summary>What a build is kept under: its source and the symbols it was built with.</summary>
    private static string KeyOf(string source, IEnumerable<string>? defines) => source + "\n" + string.Join(" ", defines ?? AssemblerOptions.HopperSbcV2Defines);

    private static readonly ConcurrentDictionary<string, Kept> kept = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>
    /// The program built with a board's symbols (v2's when null). An applet kept by <see cref="Load"/> has its image and overlays, but no
    /// lines, methods or symbols; a ROM has what the debugger needs.
    /// </summary>
    public static AssemblyResult Build(string source, Func<string, string?> textOf, IEnumerable<string>? defines = null)
    {
        if (kept.TryGetValue(KeyOf(source, defines), out var last) && last.Read.All(f => HashOf(textOf(f.Path)) == f.Hash)) return last.Result;
        return BuildNew(source, textOf, defines).Result;
    }

    private static Kept BuildNew(string source, Func<string, string?> textOf, IEnumerable<string>? defines)
    {
        var read = new Dictionary<string, string?>(StringComparer.Ordinal);
        var result = BuildService.Build(source, path =>
        {
            string? text = textOf(path);
            read[path] = HashOf(text);
            return text;
        }, defines);
        var build = new Kept(read.Select(r => (r.Key, r.Value)).ToList(), result);
        if (result.Success) kept[KeyOf(source, defines)] = build;
        return build;
    }

    /// <summary>The line ends do not count: they differ between a checkout on Windows and one on Linux.</summary>
    private static string? HashOf(string? text) =>
        text == null ? null : Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text.Replace("\r", ""))));

    /// <summary>Forgets every build.</summary>
    public static void Clear() => kept.Clear();

    /// <summary>
    /// What the builds of these programs, each with its symbols (v2's when null), leave for <see cref="Load"/>, their paths from the
    /// repository's root; null if one does not build.
    /// </summary>
    public static byte[]? Save(string root, IEnumerable<(string Source, string[]? Defines)> programs, Func<string, string?> textOf)
    {
        string Short(string path) => Path.GetRelativePath(root, path).Replace('\\', '/');
        var bytes = new MemoryStream();
        using var to = new BinaryWriter(bytes);
        to.Write(Header);
        var builds = programs.Select(p => (p.Source, p.Defines, Built: Make(p.Source, p.Defines))).ToList();
        if (builds.Any(b => !b.Built.Result.Success)) return null;
        to.Write(builds.Count);
        foreach (var (source, defines, (read, result)) in builds)
        {
            to.Write(Short(source));
            to.Write(string.Join(" ", defines ?? AssemblerOptions.HopperSbcV2Defines));
            to.Write(read.Count);
            foreach (var (path, hash) in read)
            {
                to.Write(Short(path));
                to.Write(hash ?? "");
            }
            Write(result);
            to.Write(result.Overlays.Count);
            foreach (var overlay in result.Overlays) Write(overlay);
        }
        to.Flush();
        return bytes.ToArray();

        Kept Make(string source, string[]? defines)
        {
            var result = Build(source, textOf, defines);
            return result.Success ? kept[KeyOf(source, defines)] : new Kept(new(), result);
        }
        void Write(AssemblyResult r)
        {
            to.Write(r.Origin);
            to.Write(r.End);
            to.Write(r.IsApplet);
            to.Write(r.IsAt);
            to.Write(r.HasVectors);
            to.Write(r.Memory, r.Origin, r.Image.Length);
            if (!r.IsApplet) WriteDetails(r);
        }
        void WriteDetails(AssemblyResult r)
        {
            // the paths once, then by number
            var paths = r.Files.Concat(r.Lines.Select(l => l.Path)).Concat(r.Methods.SelectMany(m => new[] { m.Path, m.CallPath ?? "" })).Concat(r.Data.Select(d => d.Path)).Append("").Distinct().ToList();
            var number = paths.Select((path, i) => (path, i)).ToDictionary(x => x.path, x => x.i);
            All(paths, path => to.Write(path.Length == 0 ? "" : Short(path)));
            All(r.Files, f => to.Write(number[f]));
            All(r.Lines, l => { to.Write(l.Address); to.Write(l.Length); to.Write(number[l.Path]); to.Write(l.Line); });
            All(r.Methods, m =>
            {
                to.Write(m.Name); to.Write(m.Address); to.Write(m.Size); to.Write(number[m.Path]); to.Write(m.Line);
                to.Write(m.InlinedInto ?? ""); to.Write(number[m.CallPath ?? ""]); to.Write(m.CallLine);
            });
            All(r.Data, d => { to.Write(d.Name); to.Write(d.Address); to.Write(d.Size); to.Write(number[d.Path]); to.Write(d.Line); });
            All(r.Symbols, s => { to.Write(s.Key); to.Write(s.Value); });
            All(r.Constants, c => { to.Write(c.Key); to.Write(c.Value); to.Write(r.ConstantTypes[c.Key]); });
        }
        void All<T>(ICollection<T> items, Action<T> write)
        {
            to.Write(items.Count);
            foreach (var item in items) write(item);
        }
    }

    /// <summary>Keeps the builds that <see cref="Save"/> wrote, for the repository at a root. Each is used only while the files it was made from are the same.</summary>
    public static void Load(byte[] saved, string root)
    {
        using var from = new BinaryReader(new MemoryStream(saved));
        if (from.ReadString() != Header) throw new InvalidDataException("Not the builds of the board's programs.");
        string Full(string path) => Path.GetFullPath(Path.Combine(root, path));
        for (int programs = from.ReadInt32(); programs > 0; programs--)
        {
            string source = Full(from.ReadString());
            string[] defines = from.ReadString().Split(' ');
            var read = new List<(string, string?)>();
            for (int files = from.ReadInt32(); files > 0; files--)
            {
                string path = Full(from.ReadString()), hash = from.ReadString();
                read.Add((path, hash.Length == 0 ? null : hash));
            }
            var result = Read();
            for (int overlays = from.ReadInt32(); overlays > 0; overlays--) result.Overlays.Add(Read());
            kept[KeyOf(source, defines)] = new Kept(read, result);
        }

        AssemblyResult Read()
        {
            var r = new AssemblyResult { Origin = from.ReadInt32(), End = from.ReadInt32(), IsApplet = from.ReadBoolean(), IsAt = from.ReadBoolean(), HasVectors = from.ReadBoolean() };
            from.ReadBytes(r.Image.Length).CopyTo(r.Memory, r.Origin);
            if (!r.IsApplet) ReadDetails(r);
            return r;
        }
        void ReadDetails(AssemblyResult r)
        {
            var paths = new List<string>();
            All(() => { string path = from.ReadString(); paths.Add(path.Length == 0 ? "" : Full(path)); });
            string NextPath() => paths[from.ReadInt32()];
            string? OrNull(string text) => text.Length == 0 ? null : text;
            All(() => r.Files.Add(NextPath()));
            All(() => r.Lines.Add(new LineInfo(from.ReadInt32(), from.ReadInt32(), NextPath(), from.ReadInt32())));
            All(() => r.Methods.Add(new MethodSpan(from.ReadString(), from.ReadInt32(), from.ReadInt32(), NextPath(), from.ReadInt32(), OrNull(from.ReadString()), OrNull(NextPath()), from.ReadInt32())));
            All(() => r.Data.Add(new DataSpan(from.ReadString(), from.ReadInt32(), from.ReadInt32(), NextPath(), from.ReadInt32())));
            All(() => r.Symbols.Add(from.ReadString(), from.ReadInt32()));
            All(() =>
            {
                string name = from.ReadString();
                r.Constants.Add(name, from.ReadInt64());
                r.ConstantTypes.Add(name, from.ReadString());
            });
        }
        void All(Action read)
        {
            for (int count = from.ReadInt32(); count > 0; count--) read();
        }
    }
}
