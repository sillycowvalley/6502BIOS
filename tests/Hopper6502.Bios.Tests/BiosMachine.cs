using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Hopper 6502 SBC running the new BIOS, driven through its serial console.
/// Output is collected as text; <see cref="Mark"/> and <see cref="WaitFor"/> read it in order.
/// </summary>
public sealed class BiosMachine
{
    private readonly StringBuilder output = new();
    private readonly List<long> stamps = new();
    private int mark;

    /// <summary>Boots a 56K machine (8K ROM). The EEPROM's 5 ms write cycle is emulated.</summary>
    /// <param name="format">Writes an empty file system to the EEPROM before reset.</param>
    public BiosMachine(bool format = true, int ramKilobytes = 56, bool boot = true)
    {
        Sbc = new HopperSbc(ramKilobytes);
        var bios = Builds.Bios;
        Sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        Sbc.Eeprom.WriteCycleCycles = 40_000;
        if (format) Disk.Format();
        Sbc.Transmitted += b =>
        {
            if (b == 0x13) XoffCount++;
            else if (b == 0x11) XonCount++;
            else
            {
                output.Append((char)b);
                stamps.Add(Sbc.Cpu.Cycles);
            }
        };
        if (boot) Boot();
    }

    /// <summary>The emulated board.</summary>
    public HopperSbc Sbc { get; }

    /// <summary>The EEPROM file system, read and written directly.</summary>
    public BiosDisk Disk => new(Sbc.Eeprom.Data);

    /// <summary>XOFF characters sent (they are not part of <see cref="Output"/>).</summary>
    public int XoffCount { get; private set; }

    /// <summary>XON characters sent (they are not part of <see cref="Output"/>).</summary>
    public int XonCount { get; private set; }

    /// <summary>Everything the BIOS has sent, without XON / XOFF.</summary>
    public string Output => output.ToString();

    /// <summary>Total cycles run.</summary>
    public long Cycles => Sbc.Cpu.Cycles;

    /// <summary>Resets the board and waits for the first prompt. Returns the boot text.</summary>
    public string Boot()
    {
        Sbc.Reset();
        return WaitFor("> ");
    }

    /// <summary>The cycle count when the last character matched by <see cref="WaitFor"/> was sent.</summary>
    public long LastMatchCycle { get; private set; }

    /// <summary>Starts reading output from here.</summary>
    public void Mark() => mark = output.Length;

    /// <summary>Sends text to the console as if typed (the ACIA paces it at 57600 baud).</summary>
    public void Type(string text) => Sbc.Acia.Receive(Encoding.ASCII.GetBytes(text));

    /// <summary>Runs until the output since the mark contains <paramref name="text"/>; returns that output and moves the mark past it.</summary>
    public string WaitFor(string text, long maxCycles = 100_000_000)
    {
        long end = Sbc.Cpu.Cycles + maxCycles;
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
            if (Sbc.Cpu.Cycles >= end || Sbc.Cpu.Stopped)
                throw new TimeoutException($"'{Escape(text)}' did not appear. Output since the mark:\n{output.ToString(mark, output.Length - mark)}");
            Sbc.RunCycles(20_000);
        }
    }

    /// <summary>Runs for a number of cycles.</summary>
    public void Run(long cycles) => Sbc.RunCycles(cycles);

    /// <summary>Types a command line and returns what it printed before the next prompt (without the echo).</summary>
    public string Command(string line, long maxCycles = 200_000_000)
    {
        Mark();
        Type(line + "\r");
        WaitFor("\n", maxCycles);           // the end of the echoed line
        string text = WaitFor("> ", maxCycles);
        return text[..^2];
    }

    /// <summary>Uploads an assembled applet with the HEX command as NAME.COM.</summary>
    public string UploadHex(string name, string hex)
    {
        Mark();
        Type($"HEX {name}\r");
        WaitFor($"HEX {name}\n");
        WaitFor("SEND HEX:\n");
        Type(hex);
        return WaitFor("> ", 2_000_000_000)[..^2];
    }

    private static string Escape(string s) => s.Replace("\n", "\\n").Replace("\r", "\\r");
}
