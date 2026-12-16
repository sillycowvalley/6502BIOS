using System.Globalization;
using System.Text;
using Hopper6502.Hopper.Compiler;

namespace Hopper6502;

/// <summary>Why a Hopper program stopped under the debugger.</summary>
public enum HopperStop { Breakpoint, Step, RunTo, Break, Entry }

/// <summary>
/// The IDE's side of the debugger for a Hopper program running on hvmd (a debug build): Reggie-16's
/// machine-mode lines sent over the serial line, the answers taken out of what the board sends
/// (hvmd wraps them in APC frames, ESC _ text ESC \, so the rest is the program's own output).
/// The same for the emulated board and a real one: it only sends lines and reads bytes
/// (Applets/Hopper/VM/Stub.asm has the protocol). UI-free; every call from one thread.
/// </summary>
public sealed class HopperRemote
{
    private const ushort CallStackLow = 0xDC00, CallStackHigh = 0xDD00;
    private const int MaxRead = 64;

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
    public List<StackFrame> CallStack { get; private set; } = new();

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
    /// 16 keys a line, or null to send them as they are (Ctrl+C goes as it is: the BIOS breaks the program).
    /// </summary>
    public List<string>? KeysLines(IReadOnlyList<byte> keys)
    {
        if (!Active || keys.Count == 0 || keys.Contains((byte)0x03)) return null;
        var lines = new List<string>();
        for (int i = 0; i < keys.Count; i += 16)
        {
            var sb = new StringBuilder("k");
            for (int j = i; j < Math.Min(keys.Count, i + 16); j++) sb.Append(' ').Append(keys[j].ToString("X2"));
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

    // "r P B C S F": the program counter's offset, the image's address, the call stack's depth
    private void OnRegisters(string answer, int word, HopperStop why)
    {
        string[] parts = answer.Split(' ');
        if (parts.Length < 4 || parts[0] != "r") return;
        int pc = Hex(parts[1]), image = Hex(parts[2]), depth = Hex(parts[3]);
        int count = Math.Min(depth, MaxRead), first = depth - count;
        if (count == 0)
        {
            Show(word, why, pc, image, Array.Empty<byte>(), Array.Empty<byte>());
            return;
        }
        byte[]? low = null;
        Ask($"m {CallStackLow + first:X4} {count:X2}", a => low = Bytes(a));
        Ask($"m {CallStackHigh + first:X4} {count:X2}", a => Show(word, why, pc, image, low ?? Array.Empty<byte>(), Bytes(a)));
    }

    private void Show(int word, HopperStop why, int pc, int image, byte[] low, byte[] high)
    {
        var frames = new List<StackFrame>();
        var here = Line(word);
        frames.Add(new StackFrame((ushort)pc, symbols.MethodAt(pc) ?? "?", here));
        for (int i = Math.Min(low.Length, high.Length) - 1; i >= 0; i--)
        {
            int offset = (low[i] | high[i] << 8) - image;
            var line = symbols.WordBefore(offset) is int w ? Line(w) : null;
            frames.Add(new StackFrame((ushort)Math.Max(0, offset), symbols.MethodAt(offset - 1) ?? "?", line));
        }
        CallStack = frames;
        CurrentLine = here;
        Reason = why;
        Stopped = true;
        StopCount++;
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
