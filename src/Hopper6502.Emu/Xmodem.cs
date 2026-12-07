namespace Hopper6502.Emu;

/// <summary>XMODEM's control bytes and its CRC (CCITT, polynomial 0x1021, starting at 0).</summary>
public static class Xmodem
{
    public const byte Soh = 0x01, Stx = 0x02, Eot = 0x04, Ack = 0x06, Nak = 0x15, Can = 0x18, Pad = 0x1A, CrcRequest = (byte)'C';

    /// <summary>The XMODEM CRC of some bytes.</summary>
    public static ushort Crc(ReadOnlySpan<byte> data)
    {
        int crc = 0;
        foreach (byte b in data)
        {
            crc ^= b << 8;
            for (int i = 0; i < 8; i++) crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1;
        }
        return (ushort)crc;
    }
}

/// <summary>
/// Sends a file by XMODEM-CRC: 1K blocks (STX), and a last block of at most 128 bytes as SOH,
/// padded with 0x1A. Driven by what comes back: <see cref="OnReceived"/> returns the bytes to send.
/// UI-free and transport-free (the emulated board, or a COM port).
/// </summary>
public sealed class XmodemSender
{
    private readonly byte[] data;
    private int offset;           // the block being sent starts here
    private int blockSize;        // its size (0 before the first)
    private int blockNumber = 1;
    private int tries;
    private bool started, eotSent;

    /// <summary>Tries for one block before giving up.</summary>
    public const int MaxTries = 10;

    public XmodemSender(byte[] data) { this.data = data; }

    /// <summary>True once the receiver acknowledged the end of the file.</summary>
    public bool Done { get; private set; }

    /// <summary>Why the transfer stopped, or null.</summary>
    public string? Error { get; private set; }

    /// <summary>File bytes the receiver has acknowledged.</summary>
    public int BytesAcknowledged => Math.Min(offset, data.Length);

    /// <summary>The file's length.</summary>
    public int Length => data.Length;

    /// <summary>True while the transfer is neither done nor failed.</summary>
    public bool Running => !Done && Error == null;

    /// <summary>A byte from the receiver. Returns what to send next (perhaps nothing).</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        if (b == Xmodem.Can)
        {
            Error = "The receiver cancelled.";
            return Array.Empty<byte>();
        }
        if (!started)
        {
            if (b != Xmodem.CrcRequest) return Array.Empty<byte>();   // only CRC mode
            started = true;
            return Block();
        }
        if (b == Xmodem.Ack)
        {
            tries = 0;
            if (eotSent)
            {
                Done = true;
                return Array.Empty<byte>();
            }
            offset += blockSize;
            blockNumber++;
            return Block();
        }
        if (b == Xmodem.Nak) return Retry();
        return Array.Empty<byte>();
    }

    /// <summary>Nothing came back in time: sends again (or gives up).</summary>
    public byte[] OnTimeout() => started ? Retry() : Array.Empty<byte>();

    private byte[] Retry()
    {
        if (++tries >= MaxTries)
        {
            Error = "Too many retries.";
            return new[] { Xmodem.Can, Xmodem.Can, Xmodem.Can };
        }
        return eotSent ? new[] { Xmodem.Eot } : Block(resend: true);
    }

    private byte[] Block(bool resend = false)
    {
        if (offset >= data.Length)
        {
            eotSent = true;
            return new[] { Xmodem.Eot };
        }
        int left = data.Length - offset;
        if (!resend) blockSize = left <= 128 ? 128 : 1024;
        var block = new byte[3 + blockSize + 2];
        block[0] = blockSize == 128 ? Xmodem.Soh : Xmodem.Stx;
        block[1] = (byte)blockNumber;
        block[2] = (byte)~blockNumber;
        var payload = block.AsSpan(3, blockSize);
        payload.Fill(Xmodem.Pad);
        data.AsSpan(offset, Math.Min(blockSize, left)).CopyTo(payload);
        ushort crc = Xmodem.Crc(payload);
        block[^2] = (byte)(crc >> 8);
        block[^1] = (byte)crc;
        return block;
    }
}

/// <summary>
/// Receives a file by XMODEM-CRC (128 and 1K blocks). <see cref="Start"/> gives the 'C' to send;
/// <see cref="OnReceived"/> takes each byte and returns the ACK or NAK. Trailing 0x1A padding is
/// removed from the last block. UI-free and transport-free.
/// </summary>
public sealed class XmodemReceiver
{
    private readonly MemoryStream file = new();
    private readonly List<byte> block = new();
    private byte[]? last;           // the last good block, kept until the next arrives
    private int expected = 1;
    private int need;               // bytes of the block being received (0: between blocks)
    private int tries;

    /// <summary>True once EOT was acknowledged.</summary>
    public bool Done { get; private set; }

    /// <summary>Why the transfer stopped, or null.</summary>
    public string? Error { get; private set; }

    /// <summary>True while the transfer is neither done nor failed.</summary>
    public bool Running => !Done && Error == null;

    /// <summary>Bytes received so far (in good blocks).</summary>
    public long BytesReceived => file.Length + (last?.Length ?? 0);

    /// <summary>The file, once <see cref="Done"/>.</summary>
    public byte[] Data => file.ToArray();

    /// <summary>The first byte to send: asks for CRC mode.</summary>
    public byte[] Start() => new[] { Xmodem.CrcRequest };

    /// <summary>A byte from the sender. Returns what to send back (perhaps nothing).</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        if (need == 0)
        {
            switch (b)
            {
                case Xmodem.Soh: need = 3 + 128 + 2; block.Clear(); block.Add(b); return Array.Empty<byte>();
                case Xmodem.Stx: need = 3 + 1024 + 2; block.Clear(); block.Add(b); return Array.Empty<byte>();
                case Xmodem.Eot:
                    if (last != null)
                    {
                        int n = last.Length;
                        while (n > 0 && last[n - 1] == Xmodem.Pad) n--;
                        file.Write(last, 0, n);
                        last = null;
                    }
                    Done = true;
                    return new[] { Xmodem.Ack };
                case Xmodem.Can:
                    Error = "The sender cancelled.";
                    return Array.Empty<byte>();
                default:
                    return Array.Empty<byte>();
            }
        }
        block.Add(b);
        if (block.Count < need) return Array.Empty<byte>();
        need = 0;
        var bytes = block.ToArray();
        var payload = bytes.AsSpan(3, bytes.Length - 5);
        bool good = (byte)(bytes[1] ^ bytes[2]) == 0xFF
            && Xmodem.Crc(payload) == (bytes[^2] << 8 | bytes[^1]);
        if (!good) return Nak();
        if (bytes[1] == (byte)(expected - 1)) return new[] { Xmodem.Ack };    // a repeat
        if (bytes[1] != (byte)expected)
        {
            Error = "A block came out of order.";
            return new[] { Xmodem.Can, Xmodem.Can, Xmodem.Can };
        }
        if (last != null) file.Write(last);
        last = payload.ToArray();
        expected++;
        tries = 0;
        return new[] { Xmodem.Ack };
    }

    /// <summary>Nothing came in time: asks again (or gives up).</summary>
    public byte[] OnTimeout()
    {
        need = 0;
        if (++tries >= 10)
        {
            Error = "The sender stopped.";
            return new[] { Xmodem.Can, Xmodem.Can, Xmodem.Can };
        }
        return expected == 1 ? Start() : new[] { Xmodem.Nak };
    }

    private byte[] Nak()
    {
        if (++tries >= 10)
        {
            Error = "Too many bad blocks.";
            return new[] { Xmodem.Can, Xmodem.Can, Xmodem.Can };
        }
        return new[] { Xmodem.Nak };
    }
}
