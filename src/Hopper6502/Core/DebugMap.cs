using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>A source line, as a key: file (full path) and line from 1.</summary>
public readonly record struct LineKey(string Path, int Line)
{
    public bool SameAs(LineKey other) =>
        Line == other.Line && string.Equals(Path, other.Path, StringComparison.OrdinalIgnoreCase);
}

/// <summary>One frame of the call stack: where it is, which method, and the source line if known.</summary>
public sealed record StackFrame(ushort Address, string Method, LineKey? Line);

/// <summary>
/// What the debugger knows about the code in the emulated machine: the line map, methods and
/// constants of one or more builds (the program, and the BIOS when an applet runs on it).
/// Maps addresses to source lines and back, finds methods, walks the 6502 stack and names zero
/// page locations. UI-free.
/// </summary>
public sealed class DebugMap
{
    private readonly List<AssemblyResult> builds = new();
    private readonly Dictionary<ushort, LineKey> lineStarts = new();
    private readonly Dictionary<int, List<string>> zeroPageNames = new();

    public DebugMap(params AssemblyResult?[] results)
    {
        foreach (var r in results)
        {
            if (r == null) continue;
            builds.Add(r);
            foreach (var l in r.Lines)
                lineStarts.TryAdd((ushort)l.Address, new LineKey(l.Path, l.Line));
            foreach (var (name, value) in r.Constants)
            {
                if (value is < 0 or > 0xFF) continue;
                if (!r.ConstantTypes.TryGetValue(name, out string? type) || type != "byte") continue;
                if (!zeroPageNames.TryGetValue((int)value, out var list)) zeroPageNames[(int)value] = list = new();
                if (!list.Contains(name)) list.Add(name);
            }
        }
        foreach (var list in zeroPageNames.Values)
            list.Sort((a, b) => Rank(a).CompareTo(Rank(b)) is int c && c != 0 ? c : string.CompareOrdinal(a, b));
    }

    /// <summary>The builds the map was made from.</summary>
    public IReadOnlyList<AssemblyResult> Builds => builds;

    /// <summary>True when an address is the start of the code for a source line.</summary>
    public bool IsLineStart(ushort address) => lineStarts.ContainsKey(address);

    /// <summary>The line whose code starts at an address, if any.</summary>
    public LineKey? LineStartingAt(ushort address) => lineStarts.TryGetValue(address, out var key) ? key : null;

    /// <summary>The source line whose code holds an address, if any.</summary>
    public LineKey? LineAt(ushort address)
    {
        foreach (var r in builds)
        {
            var l = r.LineAt(address);
            if (l != null) return new LineKey(l.Path, l.Line);
        }
        return null;
    }

    /// <summary>The method holding an address, if any (for code the optimiser copied into a caller, the method it came from).</summary>
    public MethodSpan? MethodAt(ushort address)
    {
        foreach (var r in builds)
        {
            var m = r.MethodAt(address);
            if (m != null) return m;
        }
        return null;
    }

    /// <summary>
    /// How many copied (inlined) methods an address is inside. The step controller counts entering
    /// one like a call, so F10 steps over an inlined call and Shift+F11 leaves it.
    /// </summary>
    public int InlineDepth(ushort address)
    {
        foreach (var r in builds)
        {
            var spans = r.MethodsAt(address);
            if (spans.Count > 0) return spans.Count(s => s.IsInlined);
        }
        return 0;
    }

    /// <summary>
    /// The address a breakpoint on a source line goes to: the first code of that line, or of the
    /// next line below it with code (as Visual Studio moves a breakpoint on a blank line or a
    /// comment). Returns the address and the line it landed on, or null if no code follows within
    /// the method.
    /// </summary>
    public (ushort Address, int Line)? BreakpointAddress(string path, int line)
    {
        foreach (var r in builds)
        {
            var inFile = r.Lines.Where(l => string.Equals(l.Path, path, StringComparison.OrdinalIgnoreCase)).ToList();
            if (inFile.Count == 0) continue;
            var best = inFile.Where(l => l.Line >= line).OrderBy(l => l.Line).ThenBy(l => l.Address).FirstOrDefault();
            if (best == null || best.Line - line > 50) continue;
            // the next code should be in the same method as the line asked for (not the next method's first line)
            var method = r.Methods.Where(m => string.Equals(m.Path, path, StringComparison.OrdinalIgnoreCase) && m.Line <= line)
                .OrderByDescending(m => m.Line).FirstOrDefault();
            var landed = r.MethodAt(best.Address);
            if (method != null && landed != null && landed.Name != method.Name && best.Line != line) continue;
            return ((ushort)best.Address, best.Line);
        }
        return null;
    }

    /// <summary>The zero page names for an address (the BIOS's ZP unit first), or an empty list.</summary>
    public IReadOnlyList<string> ZeroPageNames(int address) =>
        zeroPageNames.TryGetValue(address, out var list) ? list : Array.Empty<string>();

    private static int Rank(string name) => name.StartsWith("ZP.", StringComparison.Ordinal) ? 0 : 1;

    /// <summary>
    /// The call stack: the current method, then each caller found by walking the 6502 stack from
    /// SP up for return addresses (a JSR's address + 2) that land inside known methods.
    /// </summary>
    public List<StackFrame> CallStack(Func<ushort, byte> peek, ushort pc, byte sp)
    {
        var frames = new List<StackFrame>();
        AddFrames(frames, pc);
        int p = sp + 1;
        while (p <= 0xFE && frames.Count < 64)
        {
            ushort pushed = (ushort)(peek((ushort)(0x100 + p)) | (peek((ushort)(0x100 + p + 1)) << 8));
            ushort jsrAt = (ushort)(pushed - 2);
            if (peek(jsrAt) == 0x20 && MethodAt(jsrAt) != null)
            {
                AddFrames(frames, jsrAt);
                p += 2;
            }
            else
            {
                p++;
            }
        }
        return frames;
    }

    /// <summary>
    /// The frames at one address: inside code copied from other methods, a frame for each copy
    /// (the outer ones at the line of the call that was replaced), then the method itself.
    /// </summary>
    private void AddFrames(List<StackFrame> frames, ushort address)
    {
        List<MethodSpan> spans = new();
        foreach (var r in builds)
        {
            spans = r.MethodsAt(address);
            if (spans.Count > 0) break;
        }
        if (spans.Count == 0)
        {
            frames.Add(new StackFrame(address, $"0x{address:X4}", LineAt(address)));
            return;
        }
        LineKey? line = LineAt(address);
        foreach (var span in spans)
        {
            frames.Add(new StackFrame(address, span.Name, line));
            if (span.IsInlined && span.CallPath != null) line = new LineKey(span.CallPath, span.CallLine);
        }
    }
}
