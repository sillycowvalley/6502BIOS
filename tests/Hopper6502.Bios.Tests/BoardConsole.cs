using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// A Hopper 6502 SBC (v2 or v3) running the BIOS, driven through its serial console.
/// Output is collected as text; <see cref="Mark"/> and <see cref="WaitFor"/> read it in order.
/// </summary>
public abstract class BoardConsole
{
    private readonly StringBuilder output = new();
    private readonly List<long> stamps = new();
    private int mark;

    protected BoardConsole(HopperBoard board)
    {
        Board = board;
        board.Transmitted += b =>
        {
            output.Append((char)b);
            stamps.Add(board.Cpu.Cycles);
        };
    }

    /// <summary>The emulated board.</summary>
    public HopperBoard Board { get; }

    /// <summary>
    /// The end of the shell's prompt: "$ " for the v2 BIOS (after the current folder's path, as
    /// Ken's "/bin $ "), "> " for the v3 BIOS.
    /// </summary>
    public virtual string Prompt => "> ";

    /// <summary>The shell's HEX command and its answer: "hex NAME" and "send hex:" on v2.</summary>
    protected virtual string HexCommand(string name) => $"HEX {name}";

    /// <summary>What the shell prints when it is ready for the Intel HEX.</summary>
    protected virtual string SendHex => "SEND HEX:\n";

    /// <summary>The cycle count at which each character of <see cref="Output"/> was sent.</summary>
    public IReadOnlyList<long> Stamps => stamps;

    /// <summary>Everything the BIOS has sent.</summary>
    public string Output => output.ToString();

    /// <summary>Total cycles run.</summary>
    public long Cycles => Board.Cpu.Cycles;

    /// <summary>Resets the board and waits for the first prompt. Returns the boot text.</summary>
    public string Boot()
    {
        Board.Reset();
        return WaitFor(Prompt);
    }

    /// <summary>The cycle count when the last character matched by <see cref="WaitFor"/> was sent.</summary>
    public long LastMatchCycle { get; private set; }

    /// <summary>Starts reading output from here.</summary>
    public void Mark() => mark = output.Length;

    /// <summary>Sends text to the console as if typed (the serial port paces it at the line speed).</summary>
    public void Type(string text) => Board.Receive(Encoding.ASCII.GetBytes(text));

    /// <summary>Runs until the output since the mark contains <paramref name="text"/>; returns that output and moves the mark past it.</summary>
    public string WaitFor(string text, long maxCycles = 100_000_000)
    {
        long end = Board.Cpu.Cycles + maxCycles;
        while (true)
        {
            int at = output.ToString(mark, output.Length - mark).IndexOf(text, StringComparison.Ordinal);
            if (at >= 0)
            {
                string seen = output.ToString(mark, at + text.Length);
                mark += at + text.Length;
                LastMatchCycle = stamps[mark - 1];
                return seen;
            }
            if (Board.Cpu.Cycles >= end || Board.Cpu.Stopped)
                throw new TimeoutException($"'{Escape(text)}' did not appear. Output since the mark:\n{output.ToString(mark, output.Length - mark)}");
            Board.RunCycles(20_000);
        }
    }

    /// <summary>Runs for a number of cycles.</summary>
    public void Run(long cycles) => Board.RunCycles(cycles);

    /// <summary>
    /// After a prompt: if the program chained a command (cc to cc2, cc2 to asm), waits for its
    /// prompt, and so on until a prompt has nothing after it. Returns what they printed.
    /// </summary>
    public string FollowChain(long maxCycles = 20_000_000_000)
    {
        string text = "";
        while (true)
        {
            try { text += WaitFor("\n", 2_000_000); }      // the chained line, typed after the prompt
            catch (TimeoutException) { return text; }
            text += WaitFor("$ ", maxCycles);
        }
    }

    /// <summary>
    /// Types a command line and returns what it printed before the next prompt (without the echo
    /// and without the prompt's line, which on v2 starts with the current folder).
    /// </summary>
    public string Command(string line, long maxCycles = 200_000_000)
    {
        Mark();
        Type(line + "\r");
        WaitFor("\n", maxCycles);           // the end of the echoed line
        return BeforePrompt(WaitFor(Prompt, maxCycles));
    }

    /// <summary>Text that ends with the prompt, without the prompt's line.</summary>
    public static string BeforePrompt(string text) => text[..(text.LastIndexOf('\n') + 1)];

    /// <summary>Uploads an assembled applet with the HEX command (v2: as the program NAME, v3: as NAME.COM).</summary>
    public string UploadHex(string name, string hex)
    {
        Mark();
        Type(HexCommand(name) + "\r");
        WaitFor(HexCommand(name) + "\n");
        WaitFor(SendHex);
        Type(hex);
        return BeforePrompt(WaitFor(Prompt, 2_000_000_000));
    }

    private static string Escape(string s) => s.Replace("\n", "\\n").Replace("\r", "\\r");
}
