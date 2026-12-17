using System.Globalization;
using System.Text;
using Hopper6502.Hopper.Compiler;

namespace Hopper6502;

/// <summary>Why a Hopper program stopped under the debugger.</summary>
public enum HopperStop { Breakpoint, Step, RunTo, Break, Entry }

/// <summary>
/// The Hopper VM's registers where the program stopped (hvmd's r): the program counter's offset in
/// the image, the image's address, the call stack's depth, the value stack's pointer, the frame's
/// base and the globals' address.
/// </summary>
public sealed record HopperMachine(int Pc, int Image, int Depth, int Sp, int Bp, int Globals);

/// <summary>A frame of the Hopper call stack: as the Call Stack pane shows it, its method's vasm name, its BP and its line.</summary>
public sealed record HopperFrame(StackFrame Frame, string Method, int Bp, int Line);

/// <summary>
/// The IDE's side of the debugger for a Hopper program running on hvmd (a debug build): Reggie-16's
/// machine-mode lines sent over the serial line, the answers taken out of what the board sends
/// (hvmd wraps them in APC frames, ESC _ text ESC \, so the rest is the program's own output).
/// The same for the emulated board and a real one: it only sends lines and reads bytes
/// (Applets/Hopper/VM/Stub.asm has the protocol). UI-free; every call from one thread.
/// </summary>
public sealed class HopperRemote
{
    /// <summary>hvm's call stack: the return addresses' low bytes and pages, and the callers' BPs.</summary>
    public const ushort CallStackLow = 0xDC00, CallStackHigh = 0xDD00, CallStackBp = 0xDE00;
    private const int Block = 64;      // m reads this much at most: the cache holds blocks this size

    private readonly HopperSymbols symbols;
    private readonly Action<string> send;
    private readonly Queue<Action<string>> answers = new();
    private readonly StringBuilder frame = new();
    private HashSet<int> breakpoints = new();
    private bool inFrame, escape;
    private bool entered;
    private int? runTo;
    private HopperStop running = HopperStop.Entry;

    /// <param name="symbols">The debug build's .hsym.</param>
    /// <param name="send">Sends a line to the board (the IDE adds the CR).</param>
    public HopperRemote(HopperSymbols symbols, Action<string> send)
    {
        this.symbols = symbols;
        this.send = send;
    }

    /// <summary>Stop at the program's first line (F10/F11 from design); otherwise it goes on to a breakpoint.</summary>
    public bool StopAtEntry { get; init; }

    /// <summary>True from hvmd's first frame until the program ends: the keys typed go to it through k.</summary>
    public bool Active { get; private set; }

    /// <summary>True once the program has ended (hvmd's "end").</summary>
    public bool Ended { get; private set; }

    /// <summary>True while the program is stopped and where it is, its call stack, is known.</summary>
    public bool Stopped { get; private set; }

    /// <summary>Counts the stops the IDE shows (a stop's call stack is read first).</summary>
    public int StopCount { get; private set; }

    /// <summary>Why the program last stopped.</summary>
    public HopperStop Reason { get; private set; }

    /// <summary>The line the program is stopped at.</summary>
    public LineKey? CurrentLine { get; private set; }

    /// <summary>The Hopper call stack where the program stopped: its own line, then each caller's.</summary>
    public List<StackFrame> CallStack => Frames.Select(f => f.Frame).ToList();

    /// <summary>The frames where the program stopped, innermost first, each with its BP.</summary>
    public List<HopperFrame> Frames { get; private set; } = new();

    /// <summary>The VM's registers where the program stopped (null while it runs).</summary>
    public HopperMachine? Machine { get; private set; }

    /// <summary>The debug build's symbols.</summary>
    public HopperSymbols Symbols => symbols;

    private readonly Dictionary<int, byte[]> memory = new();    // the board's memory read since the stop, by block
    private readonly List<(Func<Func<int, byte?>, object> Compute, Action<object> Done, int Rounds)> inspections = new();
    private readonly HashSet<int> reading = new();

    /// <summary>
    /// Works something out from the board's memory as it is while the program is stopped:
    /// <paramref name="compute"/> reads bytes through the function it is given (null for one not
    /// read yet); the blocks it lacked are read with m, and it runs again, until it lacks none (or
    /// after eight rounds); then <paramref name="done"/> takes its answer. The memory read is kept
    /// until the program goes on. Nothing happens unless the program is stopped.
    /// </summary>
    public void Inspect<T>(Func<Func<int, byte?>, T> compute, Action<T> done)
    {
        if (!Stopped && Machine == null) return;
        Run(c => compute(c)!, o => done((T)o), 0);
    }

    private void Run(Func<Func<int, byte?>, object> compute, Action<object> done, int round)
    {
        var missing = new HashSet<int>();
        byte? Peek(int address)
        {
            address &= 0xFFFF;
            if (memory.TryGetValue(address / Block, out var block)) return block[address % Block];
            missing.Add(address / Block);
            return null;
        }
        object answer = compute(Peek);
        if (missing.Count == 0 || round >= 8 || !Active)
        {
            done(answer);
            return;
        }
        var stopCount = StopCount;
        int left = missing.Count;
        foreach (int b in missing)
        {
            if (!reading.Add(b))
            {
                left--;
                continue;
            }
            Ask($"m {b * Block:X4} {Block:X2}", a =>
            {
                reading.Remove(b);
                var bytes = Bytes(a);
                if (bytes.Length == Block) memory[b] = bytes;
                else memory[b] = new byte[Block];       // unreadable: zeros rather than asking again
                if (--left == 0 && StopCount == stopCount) Run(compute, done, round + 1);
            });
        }
        if (left == 0) Run(compute, done, round + 1);
    }

    /// <summary>The method the program is stopped in ("Hopper" for the entry), or null.</summary>
    public string? CurrentMethod => CallStack.Count > 0 ? CallStack[0].Method : null;

    /// <summary>The lines that stop the program (those without code under them are passed over).</summary>
    public void SetBreakpoints(IEnumerable<LineKey> lines)
    {
        var words = new HashSet<int>();
        foreach (var line in lines)
            if (symbols.Word(line.Path, line.Line) is int w) words.Add(w);
        if (words.SetEquals(breakpoints)) return;
        breakpoints = words;
        if (!Active) return;
        Ask("D");
        foreach (int w in breakpoints) Ask("b " + w.ToString("X4"));
    }

    /// <summary>F5: on to the next breakpoint.</summary>
    public void Continue() => Go("c", HopperStop.Breakpoint);

    /// <summary>F11, F10, Shift+F11: to the next line, the next at the same depth or shallower, or the next once the method returns.</summary>
    public void Step(StepKind kind) => Go(kind switch { StepKind.Into => "s", StepKind.Over => "n", _ => "o" }, HopperStop.Step);

    /// <summary>Ctrl+F10: on until the program enters the line (a breakpoint stops it sooner). False when the line has no code.</summary>
    public bool RunTo(LineKey line)
    {
        if (symbols.Word(line.Path, line.Line) is not int w || !symbols.Lines.ContainsValue(w)) return false;
        runTo = w;
        if (!Active) return true;                  // at the first stop
        if (!Stopped) return true;
        if (!breakpoints.Contains(w)) Ask("b " + w.ToString("X4"));
        Go("c", HopperStop.Breakpoint);
        return true;
    }

    /// <summary>Break All: stops the program at its next line.</summary>
    public void Break()
    {
        if (!Active || Stopped) return;
        running = HopperStop.Break;
        send("!");
    }

    /// <summary>
    /// The lines to send for keys typed (or pasted) at the console while the program runs on hvmd,
    /// 12 keys a line (hvmd reads 47 characters), or null to send them as they are (Ctrl+C goes as it is: the BIOS breaks the program).
    /// </summary>
    public List<string>? KeysLines(IReadOnlyList<byte> keys)
    {
        if (!Active || keys.Count == 0 || keys.Contains((byte)0x03)) return null;
        var lines = new List<string>();
        for (int i = 0; i < keys.Count; i += 12)
        {
            var sb = new StringBuilder("k");
            for (int j = i; j < Math.Min(keys.Count, i + 12); j++) sb.Append(' ').Append(keys[j].ToString("X2"));
            lines.Add(sb.ToString());
        }
        return lines;
    }

    /// <summary>Takes hvmd's frames out of what the board sent and acts on them; the rest, the console's.</summary>
    public List<byte> Filter(IReadOnlyList<byte> bytes)
    {
        var plain = new List<byte>(bytes.Count);
        foreach (byte b in bytes)
        {
            if (escape)
            {
                escape = false;
                if (!inFrame && b == (byte)'_')
                {
                    inFrame = true;
                    frame.Clear();
                    continue;
                }
                if (inFrame && b == (byte)'\\')
                {
                    inFrame = false;
                    OnFrame(frame.ToString());
                    continue;
                }
                if (!inFrame) plain.Add(0x1B);
            }
            if (b == 0x1B)
            {
                escape = true;
                continue;
            }
            if (inFrame) frame.Append((char)b);
            else plain.Add(b);
        }
        return plain;
    }

    private void Go(string line, HopperStop why)
    {
        if (!Stopped) return;
        Stopped = false;
        Machine = null;
        memory.Clear();
        running = why;
        send(line);
    }

    private void Ask(string line, Action<string>? then = null)
    {
        answers.Enqueue(then ?? (_ => { }));
        send(line);
    }

    private void OnFrame(string text)
    {
        if (text.StartsWith("stop ", StringComparison.Ordinal))
        {
            Active = true;
            OnStop(Hex(text[5..]));
            return;
        }
        if (text == "end")
        {
            Active = false;
            Ended = true;
            Stopped = false;
            answers.Clear();
            return;
        }
        if (answers.Count > 0) answers.Dequeue()(text);
    }

    private void OnStop(int word)
    {
        if (!entered)
        {
            entered = true;
            foreach (int w in breakpoints) Ask("b " + w.ToString("X4"));
            bool stay = StopAtEntry || breakpoints.Contains(word) || runTo == word;
            if (!stay)
            {
                if (runTo is int target && !breakpoints.Contains(target)) Ask("b " + target.ToString("X4"));
                send("c");
                running = HopperStop.Breakpoint;
                return;
            }
            running = runTo == word ? HopperStop.RunTo : StopAtEntry ? HopperStop.Entry : HopperStop.Breakpoint;
        }
        var why = running;
        if (runTo is int t)
        {
            if (!breakpoints.Contains(t)) Ask("d " + t.ToString("X4"));
            if (t == word) why = HopperStop.RunTo;
            runTo = null;
        }
        Ask("r", answer => OnRegisters(answer, word, why));
    }

    // "r P B C S F G": the registers; then the call stack, read from the board
    private void OnRegisters(string answer, int word, HopperStop why)
    {
        string[] parts = answer.Split(' ');
        if (parts.Length < 6 || parts[0] != "r") return;
        memory.Clear();
        Machine = new HopperMachine(Hex(parts[1]), Hex(parts[2]), Hex(parts[3]), Hex(parts[4]), Hex(parts[5]), parts.Length > 6 ? Hex(parts[6]) : 0);
        var machine = Machine;
        Run(peek => ReadFrames(machine, word, peek), frames =>
        {
            Frames = (List<HopperFrame>)frames;
            CurrentLine = Line(word);
            Reason = why;
            Stopped = true;
            StopCount++;
        }, 0);
    }

    // the frames, innermost first: each caller's return address and BP from hvm's call stack
    private List<HopperFrame> ReadFrames(HopperMachine m, int word, Func<int, byte?> peek)
    {
        var here = Line(word);
        string method = symbols.MethodAt(m.Pc) ?? "?";
        var frames = new List<HopperFrame> { new(new StackFrame((ushort)m.Pc, method, here), HopperSymbols.VasmName(method), m.Bp, here?.Line ?? 0) };
        for (int i = m.Depth - 1; i >= 0; i--)
        {
            int offset = ((peek(CallStackLow + i) ?? 0) | (peek(CallStackHigh + i) ?? 0) << 8) - m.Image;
            var line = symbols.WordBefore(offset) is int w ? Line(w) : null;
            string caller = symbols.MethodAt(offset - 1) ?? "?";
            frames.Add(new HopperFrame(new StackFrame((ushort)Math.Max(0, offset), caller, line), HopperSymbols.VasmName(caller), peek(CallStackBp + i) ?? 0, line?.Line ?? 0));
        }
        return frames;
    }

    private LineKey? Line(int word) => symbols.Place(word) is { } p ? new LineKey(Path.GetFullPath(p.File), p.Line) : null;

    // "m A HH..": the bytes
    private static byte[] Bytes(string answer)
    {
        string[] parts = answer.Split(' ');
        if (parts.Length < 3 || parts[0] != "m") return Array.Empty<byte>();
        string hex = parts[2];
        var bytes = new byte[hex.Length / 2];
        for (int i = 0; i < bytes.Length; i++) bytes[i] = (byte)Hex(hex.Substring(2 * i, 2));
        return bytes;
    }

    private static int Hex(string text) =>
        int.TryParse(text.Trim(), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out int v) ? v : 0;
}
