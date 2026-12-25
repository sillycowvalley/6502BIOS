using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>
/// The programs for the board (<c>/bin</c>, Hopper's VMs) as they were last built, so that one is built again only when
/// something it is made from has changed: packing one (<c>SMALLCODE</c>, Docs/Assembler.md) takes seconds. The IDE in the
/// browser starts with those that were built when it was published (<see cref="Load"/>). UI-free, and safe on any thread.
/// </summary>
public static class BuiltPrograms
{
    private const string Header = "BUILT1";

    /// <summary>A build, and each file it asked for with a hash of the text it got (null if it was not there).</summary>
    private sealed record Kept(List<(string Path, string? Hash)> Read, AssemblyResult Result);

    private static readonly ConcurrentDictionary<string, Kept> kept = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>
    /// The program built for the v2 board. One kept by <see cref="Load"/> has its image and overlays, but no lines, methods or symbols.
    /// </summary>
    public static AssemblyResult Build(string source, Func<string, string?> textOf)
    {
        if (kept.TryGetValue(source, out var last) && last.Read.All(f => HashOf(textOf(f.Path)) == f.Hash)) return last.Result;
        return BuildNew(source, textOf).Result;
    }

    private static Kept BuildNew(string source, Func<string, string?> textOf)
    {
        var read = new Dictionary<string, string?>(StringComparer.Ordinal);
        var result = BuildService.Build(source, path =>
        {
            string? text = textOf(path);
            read[path] = HashOf(text);
            return text;
        });
        var build = new Kept(read.Select(r => (r.Key, r.Value)).ToList(), result);
        if (result.Success) kept[source] = build;
        return build;
    }

    /// <summary>The line ends do not count: they differ between a checkout on Windows and one on Linux.</summary>
    private static string? HashOf(string? text) =>
        text == null ? null : Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text.Replace("\r", ""))));

    /// <summary>Forgets every build.</summary>
    public static void Clear() => kept.Clear();

    /// <summary>
    /// What the builds of these programs leave for <see cref="Load"/>, their paths from the repository's root; null if one does not build.
    /// </summary>
    public static byte[]? Save(string root, IEnumerable<string> sources, Func<string, string?> textOf)
    {
        string Short(string path) => Path.GetRelativePath(root, path).Replace('\\', '/');
        var bytes = new MemoryStream();
        using var to = new BinaryWriter(bytes);
        to.Write(Header);
        var builds = sources.Select(s => (Source: s, Built: Make(s))).ToList();
        if (builds.Any(b => !b.Built.Result.Success)) return null;
        to.Write(builds.Count);
        foreach (var (source, (read, result)) in builds)
        {
            to.Write(Short(source));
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

        Kept Make(string source)
        {
            var result = Build(source, textOf);
            return result.Success ? kept[source] : new Kept(new(), result);
        }
        void Write(AssemblyResult r)
        {
            to.Write(r.Origin);
            to.Write(r.End);
            to.Write(r.IsApplet);
            to.Write(r.IsAt);
            to.Write(r.Memory, r.Origin, r.End - r.Origin);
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
            var read = new List<(string, string?)>();
            for (int files = from.ReadInt32(); files > 0; files--)
            {
                string path = Full(from.ReadString()), hash = from.ReadString();
                read.Add((path, hash.Length == 0 ? null : hash));
            }
            var result = Read();
            for (int overlays = from.ReadInt32(); overlays > 0; overlays--) result.Overlays.Add(Read());
            kept[source] = new Kept(read, result);
        }

        AssemblyResult Read()
        {
            var r = new AssemblyResult { Origin = from.ReadInt32(), End = from.ReadInt32(), IsApplet = from.ReadBoolean(), IsAt = from.ReadBoolean() };
            from.ReadBytes(r.End - r.Origin).CopyTo(r.Memory, r.Origin);
            return r;
        }
    }
}
