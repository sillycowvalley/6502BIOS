using System.Text;
using Hopper6502.Emu;

namespace Hopper6502;

// What Reggie Terminal does on its line besides keys (TTLSim's `Reggie Terminal/Reggie_Terminal.md` §6,
// `Reggie16.Core/TerminalSession.cs`): a file sent as text, a log of what the board sends with
// optional timestamps, and XMODEM both ways for a program the user started (the v3 BIOS's RX and TX).

/// <summary>
/// A file sent as text, as Tera Term's Send file with New-line Transmit CR sends it: each line ended by
/// CR alone, whether the file has CR LF or LF; every other byte as it is. Handed out a chunk at a time
/// so the window can show what is left and Stop Sending can drop the rest.
/// </summary>
public sealed class ConsoleTextSend
{
    /// <summary>The most a chunk holds: a key's worth of time on the line (5.6 ms at 115200).</summary>
    public const int Chunk = 64;

    private readonly byte[] bytes;
    private int at;

    public ConsoleTextSend(string name, byte[] file)
    {
        Name = name;
        bytes = AsTyped(file);
    }

    /// <summary>The file's name, for the status line.</summary>
    public string Name { get; }

    /// <summary>Bytes not yet handed out.</summary>
    public int Left => bytes.Length - at;

    public bool Done => Left == 0;

    /// <summary>The next chunk, or an empty array when all has gone.</summary>
    public byte[] Next()
    {
        int n = Math.Min(Chunk, Left);
        var chunk = bytes.AsSpan(at, n).ToArray();
        at += n;
        return chunk;
    }

    /// <summary>A file's bytes as sent: CR LF and LF become CR.</summary>
    public static byte[] AsTyped(byte[] file)
    {
        var sent = new List<byte>(file.Length);
        for (int i = 0; i < file.Length; i++)
        {
            byte b = file[i];
            if (b == '\r' && i + 1 < file.Length && file[i + 1] == '\n') i++;
            sent.Add(b == '\n' ? (byte)'\r' : b);
        }
        return sent.ToArray();
    }
}

/// <summary>
/// Every byte the board sends, escapes and all, from the moment a log starts (or is cleared). With
/// <see cref="Timestamps"/> each line starts with the local time its first byte arrived, to the
/// millisecond, and two spaces (<c>10:56:10.974  </c>); a line begins after an LF and where the log
/// starts or is cleared.
/// </summary>
public sealed class ConsoleLog
{
    private readonly List<byte> bytes = new();
    private bool lineStart = true;

    /// <summary>Whether lines start with the time.</summary>
    public bool Timestamps { get; set; }

    /// <summary>Goes up with each change, so the window knows to write the file again.</summary>
    public long Version { get; private set; }

    /// <summary>What the log holds.</summary>
    public byte[] Contents => bytes.ToArray();

    /// <summary>Bytes from the board, arrived at <paramref name="now"/>.</summary>
    public void Add(IEnumerable<byte> received, DateTime now)
    {
        foreach (byte b in received)
        {
            if (lineStart && Timestamps) bytes.AddRange(Encoding.ASCII.GetBytes(now.ToString("HH:mm:ss.fff") + "  "));
            bytes.Add(b);
            lineStart = b == '\n';
        }
        Version++;
    }

    /// <summary>Empties the log: it holds only what follows.</summary>
    public void Clear()
    {
        bytes.Clear();
        lineStart = true;
        Version++;
    }
}

/// <summary>
/// An XMODEM transfer the user started by typing the board's command first (`TX name` on v3, then
/// Receive; `RX name`, then Send): while it runs the board's bytes are the protocol's, not the
/// screen's. Waits are real seconds: <see cref="Tick"/> with the time.
/// </summary>
public sealed class ConsoleXmodem
{
    /// <summary>Seconds without a byte before the side that waits tries again.</summary>
    public const double TimeoutSeconds = 3;

    /// <summary>How long a receiver waits for the sender's first block before it gives up.</summary>
    public const double FirstWaitSeconds = 60;

    private readonly XmodemSender? sender;
    private readonly XmodemReceiver? receiver;
    private DateTime lastHeard;
    private readonly DateTime started;
    private bool heard;

    private ConsoleXmodem(string name, XmodemSender? sender, XmodemReceiver? receiver, DateTime now)
    {
        Name = name;
        this.sender = sender;
        this.receiver = receiver;
        lastHeard = started = now;
    }

    /// <summary>A file to send: the board's receiver asks for the first block.</summary>
    public static ConsoleXmodem Send(string name, byte[] data, DateTime now) => new(name, new XmodemSender(data), null, now);

    /// <summary>A file to receive: the first bytes to write ask the board's sender to start.</summary>
    public static (ConsoleXmodem Transfer, byte[] Start) Receive(string name, DateTime now)
    {
        var receiver = new XmodemReceiver();
        return (new ConsoleXmodem(name, null, receiver, now), receiver.Start());
    }

    public string Name { get; }

    public bool Sending => sender != null;

    public bool Running => !cancelled && (sender?.Running ?? receiver!.Running);

    public bool Done => sender?.Done ?? receiver!.Done;

    public string? Error => sender?.Error ?? receiver!.Error;

    /// <summary>The file received, once <see cref="Done"/>.</summary>
    public byte[] Received => receiver?.Data ?? Array.Empty<byte>();

    /// <summary>The status line's words: the file, the blocks so far, how it ended.</summary>
    public string Progress
    {
        get
        {
            long bytes = sender?.BytesAcknowledged ?? receiver!.BytesReceived;
            string verb = Sending ? "sending" : "receiving";
            if (Done) return $"XMODEM: {Name}, {bytes:N0} bytes {(Sending ? "sent" : "received")}.";
            if (cancelled) return $"XMODEM: {Name} cancelled.";
            if (Error != null) return $"XMODEM: {Name} stopped: {Error}";
            return $"XMODEM: {verb} {Name}, block {bytes / 128 + 1}" + (Sending ? $" of {(sender!.Length + 127) / 128}" : "") + "…";
        }
    }

    /// <summary>A byte from the board: what to write back.</summary>
    public byte[] OnReceived(byte b, DateTime now)
    {
        lastHeard = now;
        heard = true;
        return sender?.OnReceived(b) ?? receiver!.OnReceived(b);
    }

    /// <summary>The time passing: what to write back when a wait has run out.</summary>
    public byte[] Tick(DateTime now)
    {
        if (!Running) return Array.Empty<byte>();
        if (!heard && receiver != null && (now - started).TotalSeconds > FirstWaitSeconds) return Cancel();
        if ((now - lastHeard).TotalSeconds < TimeoutSeconds) return Array.Empty<byte>();
        lastHeard = now;
        return sender?.OnTimeout() ?? receiver!.OnTimeout();
    }

    private bool cancelled;

    /// <summary>Ends the transfer: the two CANs that tell the board so.</summary>
    public byte[] Cancel()
    {
        cancelled = true;
        return new[] { Xmodem.Can, Xmodem.Can };
    }

    /// <summary>True once cancelled from this end.</summary>
    public bool Cancelled => cancelled;
}
