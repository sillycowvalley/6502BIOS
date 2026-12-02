using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// A Hopper 6502 SBC (48K RAM, 16K ROM) running the BIOS assembled by our assembler,
/// with its serial output captured as text. All waits are cycle budgets, never wall-clock time.
/// </summary>
public sealed class Board
{
    /// <summary>The cycles a wait may use before it gives up (one emulated second at 8 MHz).</summary>
    public const long DefaultBudget = 8_000_000;

    /// <summary>The original BIOS, which the tests run by default.</summary>
    public const string OriginalBios = "tests/TestData/Kernel/BIOS.asm";

    private static readonly Dictionary<string, AssemblyResult> roms = new(StringComparer.OrdinalIgnoreCase);

    private readonly StringBuilder output = new();
    private int mark;

    /// <summary>Creates the board with a BIOS in ROM. Call <see cref="Boot"/> to start it.</summary>
    /// <param name="biosPath">The BIOS program, relative to the repository root (the original BIOS by default).</param>
    public Board(string biosPath = OriginalBios)
    {
        AssemblyResult rom;
        lock (roms)
        {
            if (!roms.TryGetValue(biosPath, out rom!)) roms[biosPath] = rom = AssembleFromRoot(biosPath);
        }
        Bios = rom;
        Sbc = new HopperSbc(48);
        // A 4 ms write cycle. The BIOS waits Time.Delay(5) after each page write, which is 4-5 ms
        // (it counts 1 ms ticks from part-way through one), with no ACK polling, so the data sheet's
        // worst case of 5 ms would lose pages; real chips finish sooner.
        Sbc.Eeprom.WriteCycleCycles = 32_000;
        Sbc.LoadRom(rom.Image, (ushort)rom.Origin);
        Sbc.Transmitted += value =>
        {
            if (value != Acia6850.Xon && value != Acia6850.Xoff)
            {
                output.Append((char)value);
                LastOutputCycle = Sbc.Cycles;
            }
        };
    }

    /// <summary>The BIOS build in the ROM.</summary>
    public AssemblyResult Bios { get; }

    /// <summary>The emulated board.</summary>
    public HopperSbc Sbc { get; }

    /// <summary>The cycle count when the board last sent a character (the end of a reply, exactly).</summary>
    public long LastOutputCycle { get; private set; }

    /// <summary>Everything the board has sent so far.</summary>
    public string Output => output.ToString();

    /// <summary>What the board sent since the last successful wait.</summary>
    public string Recent => output.ToString(mark, output.Length - mark);

    /// <summary>The repository root (the folder holding Hopper6502.sln).</summary>
    public static string Root
    {
        get
        {
            string? dir = AppContext.BaseDirectory;
            while (dir != null && !File.Exists(Path.Combine(dir, "Hopper6502.sln"))) dir = Path.GetDirectoryName(dir);
            return dir ?? throw new InvalidOperationException("repository root not found");
        }
    }

    /// <summary>Assembles a file under tests/TestData and fails the test if it has errors.</summary>
    public static AssemblyResult AssembleChecked(string relative)
    {
        AssemblyResult result = Assembler.Assemble(Path.Combine(Root, "tests", "TestData", relative));
        Assert.True(result.Success, string.Join(Environment.NewLine, result.Messages.Take(20)));
        return result;
    }

    /// <summary>Assembles a file relative to the repository root and fails the test if it has errors.</summary>
    public static AssemblyResult AssembleFromRoot(string relative)
    {
        AssemblyResult result = Assembler.Assemble(Path.Combine(Root, relative));
        Assert.True(result.Success, string.Join(Environment.NewLine, result.Messages.Take(20)));
        return result;
    }

    /// <summary>
    /// Copies a file to the EEPROM as NAME with the RECEIVE applet (Applets/Tools/receive.asm,
    /// already saved as RECEIVE.COM): hex digit pairs, 32 bytes to a line, then '.'.
    /// </summary>
    public string CopyFile(string boardName, byte[] bytes)
    {
        Command("RECEIVE " + boardName);
        WaitFor("READY", 4 * DefaultBudget);
        var sb = new StringBuilder();
        for (int i = 0; i < bytes.Length; i++)
        {
            sb.Append(bytes[i].ToString("X2"));
            if (i % 32 == 31) sb.Append('\r');
        }
        sb.Append('.');
        Type(sb.ToString());
        string seen = WaitFor("\n> ", 40 * DefaultBudget);
        Assert.Contains($"SAVED 0x{bytes.Length:X4} BYTES", seen);
        return seen;
    }

    /// <summary>Presses reset and waits for the first prompt.</summary>
    public void Boot()
    {
        Sbc.Reset();
        WaitFor("> ");
    }

    /// <summary>Sends text as if typed on the terminal ('\r' is Enter).</summary>
    public void Type(string text) => Sbc.Acia.Receive(Encoding.ASCII.GetBytes(text));

    /// <summary>Types a command line followed by Enter.</summary>
    public void Command(string line) => Type(line + "\r");

    /// <summary>
    /// Runs until the output since the last wait contains <paramref name="text"/>, then moves the
    /// mark past it. Fails the test if the budget runs out first.
    /// </summary>
    public string WaitFor(string text, long budget = DefaultBudget)
    {
        long end = Sbc.Cpu.Cycles + budget;
        while (true)
        {
            int at = output.ToString(mark, output.Length - mark).IndexOf(text, StringComparison.Ordinal);
            if (at >= 0)
            {
                string seen = output.ToString(mark, at + text.Length);
                mark += at + text.Length;
                return seen;
            }
            Assert.True(Sbc.Cpu.Cycles < end,
                $"\"{text}\" did not appear within {budget} cycles. PC=0x{Sbc.Cpu.PC:X4}. Output since last wait:\n{Recent}");
            Assert.NotEqual(RunResult.Stopped, Sbc.RunCycles(20_000));
        }
    }

    /// <summary>Runs a command and returns what it printed up to the next prompt.</summary>
    public string Run(string line, long budget = DefaultBudget)
    {
        Command(line);
        return WaitFor("\n> ", budget);
    }

    /// <summary>Formats the EEPROM (answering Y to the warning).</summary>
    public void Format()
    {
        Command("FORMAT");
        WaitFor("?");
        Type("Y");
        WaitFor("\n> ", 10 * DefaultBudget);
    }

    /// <summary>Saves an assembled applet as NAME.COM with the HEX command, pasting its Intel HEX.</summary>
    public string UploadHex(string name, AssemblyResult applet)
    {
        Command("HEX " + name);
        WaitFor(":");
        Type(applet.ToIntelHex());
        string seen = WaitFor("\n> ", 20 * DefaultBudget);
        Settle();
        return seen;
    }

    /// <summary>
    /// Runs until all typed input has been consumed and the board has been quiet for a while, then
    /// moves the mark to the end of the output. (The BIOS reads only one character after the HEX
    /// end record, so the rest of a CR/LF arrives at the prompt as an empty line.)
    /// </summary>
    public void Settle(long budget = DefaultBudget)
    {
        long end = Sbc.Cpu.Cycles + budget;
        int length = -1;
        while (Sbc.Cpu.Cycles < end && (Sbc.Acia.PendingCount > 0 || output.Length != length))
        {
            length = output.Length;
            Sbc.RunCycles(200_000);
        }
        Assert.Equal(0, Sbc.Acia.PendingCount);
        mark = output.Length;
    }
}
