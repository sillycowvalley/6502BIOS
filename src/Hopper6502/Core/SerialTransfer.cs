using System.Text;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// One file transfer with the v3 BIOS's RX or TX command over a serial line (the real board's
/// COM port, or a test): types the command, passes the board's text through until its
/// "... XMODEM" line, then runs XMODEM-CRC, and after it passes the rest (the prompt) through
/// again. Driven by the bytes that arrive and by <see cref="OnTick"/> for timeouts. UI-free.
/// </summary>
public sealed class SerialTransfer
{
    private const string Ready = "XMODEM\n";
    private readonly XmodemSender? sender;
    private readonly XmodemReceiver? receiver;
    private readonly StringBuilder line = new();
    private bool protocol;          // XMODEM has started
    private TimeSpan quiet;
    private string? refused;        // the board answered with its prompt, not XMODEM

    /// <summary>How long a silence is before the protocol asks again.</summary>
    public static readonly TimeSpan Timeout = TimeSpan.FromSeconds(5);

    private SerialTransfer(string command, XmodemSender? sender, XmodemReceiver? receiver)
    {
        Command = command;
        this.sender = sender;
        this.receiver = receiver;
    }

    /// <summary>Sends a file to the board, saved there as <paramref name="boardName"/> (RX).</summary>
    public static SerialTransfer Send(string boardName, byte[] data) =>
        new($"RX {boardName.ToUpperInvariant()}\r", new XmodemSender(data), null);

    /// <summary>Fetches the board's file <paramref name="boardName"/> (TX).</summary>
    public static SerialTransfer Receive(string boardName) =>
        new($"TX {boardName.ToUpperInvariant()}\r", null, new XmodemReceiver());

    /// <summary>The shell command typed to start it.</summary>
    public string Command { get; }

    /// <summary>Bytes that are the board's text (not XMODEM): show them in the terminal.</summary>
    public event Action<byte>? Text;

    /// <summary>True while the board has not answered with its XMODEM line, or XMODEM runs.</summary>
    public bool Running => refused == null && (!protocol || (sender?.Running ?? receiver!.Running));

    /// <summary>True when XMODEM finished.</summary>
    public bool Done => protocol && (sender?.Done ?? receiver!.Done);

    /// <summary>Why it stopped, or null.</summary>
    public string? Error => refused ?? sender?.Error ?? receiver?.Error;

    /// <summary>The file received (TX), once <see cref="Done"/>.</summary>
    public byte[]? Data => receiver?.Done == true ? receiver.Data : null;

    /// <summary>Progress for a status line.</summary>
    public string Progress => sender != null
        ? $"{sender.BytesAcknowledged} of {sender.Length} bytes sent"
        : $"{receiver!.BytesReceived} bytes received";

    /// <summary>The bytes that start it: the command line.</summary>
    public byte[] Start() => Encoding.ASCII.GetBytes(Command);

    /// <summary>A byte from the board. Returns what to send (perhaps nothing).</summary>
    public byte[] OnReceived(byte b)
    {
        quiet = TimeSpan.Zero;
        if (!protocol)
        {
            Text?.Invoke(b);
            line.Append((char)b);
            if (line.Length > 80) line.Remove(0, line.Length - 80);
            if (line.ToString().EndsWith(Ready, StringComparison.Ordinal))
            {
                protocol = true;
                return receiver?.Start() ?? Array.Empty<byte>();
            }
            if (line.ToString().EndsWith("\n> ", StringComparison.Ordinal))
            {
                // the prompt came back without a transfer (a bad name, a missing file)
                refused = "The board did not start the transfer: see its message in the console.";
            }
            return Array.Empty<byte>();
        }
        if (!Running)
        {
            Text?.Invoke(b);
            return Array.Empty<byte>();
        }
        return sender?.OnReceived(b) ?? receiver!.OnReceived(b);
    }

    /// <summary>Time passed with nothing received. Returns what to send (a retry), perhaps nothing.</summary>
    public byte[] OnTick(TimeSpan elapsed)
    {
        if (!protocol || !Running) return Array.Empty<byte>();
        quiet += elapsed;
        if (quiet < Timeout) return Array.Empty<byte>();
        quiet = TimeSpan.Zero;
        return sender?.OnTimeout() ?? receiver!.OnTimeout();
    }
}

/// <summary>
/// A shell command that asks for text and then gets it: hex name or FLASH, answered with Intel HEX
/// once the board says "send hex:" (either case). Board text passes through. UI-free.
/// </summary>
public sealed class HexSend
{
    private const string Ready = "SEND HEX:\n";
    private readonly byte[] payload;
    private readonly StringBuilder seen = new();

    public HexSend(string command, string hexText)
    {
        Command = command;
        payload = Encoding.ASCII.GetBytes(hexText);
    }

    /// <summary>The shell command typed to start it.</summary>
    public string Command { get; }

    /// <summary>True once the HEX was sent.</summary>
    public bool Sent { get; private set; }

    /// <summary>The bytes that start it: the command line.</summary>
    public byte[] Start() => Encoding.ASCII.GetBytes(Command);

    /// <summary>A byte from the board (show it). Returns the HEX once the board asks for it.</summary>
    public byte[] OnReceived(byte b)
    {
        if (Sent) return Array.Empty<byte>();
        seen.Append((char)b);
        if (seen.Length > 64) seen.Remove(0, seen.Length - 64);
        if (!seen.ToString().EndsWith(Ready, StringComparison.OrdinalIgnoreCase)) return Array.Empty<byte>();
        Sent = true;
        return payload;
    }
}

/// <summary>
/// Installs programs one after another with the BIOS's <c>hex path</c> (Install /bin on the real
/// board): types the command, answers y if it asks to overwrite, sends the HEX when the board
/// says "send hex:", waits for the prompt, then does the next. Stops at the first error message.
/// Board text passes through. UI-free.
/// </summary>
public sealed class HexInstall
{
    private readonly IReadOnlyList<(string Path, string Hex)> programs;
    private readonly BiosShell shell;
    private readonly StringBuilder seen = new();
    private int index;
    private bool sent;

    public HexInstall(IReadOnlyList<(string Path, string Hex)> programs, BiosShell? shell = null)
    {
        this.programs = programs;
        this.shell = shell ?? BiosShell.Unix;
    }

    /// <summary>True once every program is installed.</summary>
    public bool Done => index >= programs.Count;

    /// <summary>Why it stopped, or null.</summary>
    public string? Error { get; private set; }

    /// <summary>True while it is still installing.</summary>
    public bool Running => !Done && Error == null;

    /// <summary>Programs installed so far.</summary>
    public int Installed => index;

    /// <summary>For the status line: "Installing /bin/ls (1 of 13)".</summary>
    public string Progress => Done ? $"Installed {programs.Count} programs." : $"Installing {programs[index].Path} ({index + 1} of {programs.Count})";

    /// <summary>The bytes that start it: the first command.</summary>
    public byte[] Start() => Command();

    private byte[] Command()
    {
        seen.Clear();
        sent = false;
        return Encoding.ASCII.GetBytes(shell.Hex(programs[index].Path) + "\r");
    }

    /// <summary>A byte from the board (show it). Returns what to send back, if anything.</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        seen.Append((char)b);
        string text = seen.ToString().Replace("\r", "");
        if (!sent)
        {
            if (text.EndsWith("(y/n)? ", StringComparison.OrdinalIgnoreCase))
            {
                seen.Clear();
                return "y"u8.ToArray();
            }
            if (text.EndsWith("send hex:\n", StringComparison.OrdinalIgnoreCase))
            {
                sent = true;
                seen.Clear();
                return Encoding.ASCII.GetBytes(programs[index].Hex);
            }
            if (text.Contains('\n') && shell.EndsWithPrompt(text))
            {
                Error = $"hex {programs[index].Path}: {text.Trim()}";      // refused before the HEX
                return Array.Empty<byte>();
            }
            return Array.Empty<byte>();
        }
        if (!shell.EndsWithPrompt(text)) return Array.Empty<byte>();
        if (BiosShell.HasError(text))
        {
            Error = $"hex {programs[index].Path}: {text.Trim()}";
            return Array.Empty<byte>();
        }
        index++;
        return Done ? Array.Empty<byte>() : Command();
    }
}
