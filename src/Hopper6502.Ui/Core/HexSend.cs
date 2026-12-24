using System.Text;

namespace Hopper6502;

/// <summary>
/// A shell command that asks for text and then gets it: hex name, answered with Intel HEX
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
