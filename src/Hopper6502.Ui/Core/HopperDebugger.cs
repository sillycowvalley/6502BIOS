using Hopper6502.Hopper.Compiler;

namespace Hopper6502;

/// <summary>Why a Hopper program stopped at an instruction.</summary>
public enum HopperHit { None, Breakpoint, Step, RunTo }

/// <summary>
/// Source-level debugging of a Hopper program on hvm, from outside it: hvm dispatches every
/// instruction through the jump at <see cref="DispatchAddress"/> in zero page, so with the CPU
/// stopped there the VM's program counter (CODEH:Y less one), less the image's address (BaseL/H),
/// is the image offset of the instruction about to run, and the compiler's line map gives its
/// source line. The call stack's depth is CSP; its return addresses are in hvm's call stack pages.
/// Breakpoints stop as a line is entered; F11 stops at the next line, F10 at the next line at the
/// same depth or shallower, Shift+F11 once the depth is less. Nothing in hvm changes. UI-free.
/// </summary>
public sealed class HopperDebugger
{
    /// <summary>hvm's dispatch: <c>JMP [jumpTable + opcode]</c> in zero page (Applets/Hopper/VM/Runtime.asm's TRAMP).</summary>
    public const ushort DispatchAddress = 0x5B;
    private const ushort CodeH = 0x5A, Csp = 0x5F, BaseL = 0x69, BaseH = 0x6A;
    private const ushort CallStackLow = 0xDC00, CallStackHigh = 0xDD00;

    private readonly SortedDictionary<int, LineKey> lines = new();
    private readonly List<(int Offset, string Name)> methods;
    private readonly int imageSize;
    private readonly HashSet<LineKey> breakpoints = new();
    private StepKind? stepKind;
    private LineKey? stepLine;
    private int stepDepth;
    private LineKey? previousLine;
    private int previousDepth = -1;

    public HopperDebugger(HopperResult build)
    {
        imageSize = build.Program?.Image.Length ?? 0;
        foreach (var (offset, place) in build.Lines) lines[offset] = new LineKey(Path.GetFullPath(place.File), place.Line);
        methods = build.Methods.Select(m => (m.Value, m.Key == "MAIN" ? "Hopper" : m.Key)).OrderBy(m => m.Value).ToList();
    }

    /// <summary>True while the board should stop at each dispatch to ask (debugging, not running free).</summary>
    public bool Tracking { get; set; }

    /// <summary>True when the board must stop at each dispatch: tracking, or a step under way.</summary>
    public bool Watching => Tracking || stepKind != null || RunToLine != null;

    /// <summary>A line to stop at once (Run To Cursor), or null.</summary>
    public LineKey? RunToLine
    {
        get => runToLine;
        set => runToLine = value is { } v ? new LineKey(Path.GetFullPath(v.Path), v.Line) : null;
    }

    private LineKey? runToLine;

    /// <summary>The line of the instruction last dispatched (where the program is, once stopped there).</summary>
    public LineKey? CurrentLine { get; private set; }

    /// <summary>The image offset of the instruction last dispatched.</summary>
    public int CurrentOffset { get; private set; } = -1;

    /// <summary>The call depth (CSP) at the instruction last dispatched.</summary>
    public int CurrentDepth { get; private set; }

    /// <summary>The lines that stop the program.</summary>
    public void SetBreakpoints(IEnumerable<LineKey> keys)
    {
        breakpoints.Clear();
        foreach (var k in keys) breakpoints.Add(new LineKey(Path.GetFullPath(k.Path), k.Line));
    }

    /// <summary>The first line at or after <paramref name="line"/> in a file that has code, or null.</summary>
    public static int? LineWithCode(HopperResult build, string path, int line)
    {
        string full = Path.GetFullPath(path);
        int? best = null;
        foreach (var place in build.Lines.Values)
        {
            if (place.Line < line || (best is int b && place.Line >= b)) continue;
            if (string.Equals(Path.GetFullPath(place.File), full, StringComparison.OrdinalIgnoreCase)) best = place.Line;
        }
        return best;
    }

    /// <summary>Starts a step from where the program stopped (or, with nothing dispatched yet, stops at its first line).</summary>
    public void BeginStep(StepKind kind)
    {
        stepKind = kind;
        stepLine = CurrentLine;
        stepDepth = CurrentOffset < 0 ? int.MaxValue : CurrentDepth;
    }

    public void EndStep() => stepKind = null;

    /// <summary>
    /// Called with the CPU at <see cref="DispatchAddress"/>: works out the instruction about to run
    /// from memory and Y, and says whether the program stops there.
    /// </summary>
    public HopperHit OnDispatch(Func<ushort, byte> peek, byte y)
    {
        int vmPc = ((peek(CodeH) << 8) | y) - 1;
        int offset = vmPc - (peek(BaseL) | (peek(BaseH) << 8));
        if (offset < 0 || offset >= imageSize || !lines.TryGetValue(offset, out var line)) return HopperHit.None;
        int depth = peek(Csp);
        bool entered = previousLine is not { } p || !p.SameAs(line) || depth != previousDepth;
        previousLine = line;
        previousDepth = depth;
        CurrentLine = line;
        CurrentOffset = offset;
        CurrentDepth = depth;
        if (stepKind is { } kind)
        {
            bool newLine = stepLine is not { } s || !s.SameAs(line);
            bool stop = kind switch
            {
                StepKind.Into => newLine || depth != stepDepth,
                StepKind.Over => depth < stepDepth || (depth == stepDepth && newLine),
                _ => depth < stepDepth,
            };
            if (stop)
            {
                stepKind = null;
                return HopperHit.Step;
            }
        }
        if (entered && RunToLine is { } target && target.SameAs(line))
        {
            RunToLine = null;
            return HopperHit.RunTo;
        }
        if (entered && breakpoints.Contains(line)) return HopperHit.Breakpoint;
        return HopperHit.None;
    }

    /// <summary>The method an image offset is in ("Hopper" for the entry), or null.</summary>
    public string? MethodAt(int offset)
    {
        string? name = null;
        foreach (var (start, method) in methods)
        {
            if (start > offset) break;
            name = method;
        }
        return name;
    }

    /// <summary>
    /// The Hopper call stack where the program stopped: the current instruction's line and method,
    /// then each caller's, from hvm's call stack. A frame's address is its image offset.
    /// </summary>
    public List<StackFrame> CallStack(Func<ushort, byte> peek)
    {
        var frames = new List<StackFrame>();
        if (CurrentOffset < 0) return frames;
        frames.Add(new StackFrame((ushort)CurrentOffset, MethodAt(CurrentOffset) ?? "?", CurrentLine));
        int image = peek(BaseL) | (peek(BaseH) << 8);
        for (int i = CurrentDepth - 1; i >= 0; i--)
        {
            int returnTo = peek((ushort)(CallStackLow + i)) | (peek((ushort)(CallStackHigh + i)) << 8);
            int offset = returnTo - image;
            // the line of the call: the last instruction that starts before the return address
            LineKey? line = null;
            foreach (var (start, key) in lines)
            {
                if (start >= offset) break;
                line = key;
            }
            frames.Add(new StackFrame((ushort)Math.Max(0, offset), MethodAt(offset - 1) ?? "?", line));
        }
        return frames;
    }
}
