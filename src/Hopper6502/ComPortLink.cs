using System.Collections.Concurrent;
using System.IO.Ports;

namespace Hopper6502;

/// <summary>
/// The real board's serial line through a COM port (the v2 / v3 board's USB serial adapter):
/// 115200 baud, 8-N-1, RTS/CTS. Bytes that arrive are raised on a background thread. UI-free.
/// Writes are queued and sent by a background thread in small pieces: a file for the board can be
/// 60,000 hex characters (over 5 s at 115200 baud), longer than one write may take, and the
/// window must not wait for it.
/// </summary>
public sealed class ComPortLink : ISerialLink
{
    private const int PieceSize = 256;                         // about 22 ms at 115200 baud

    private readonly SerialPort port;
    private readonly BlockingCollection<byte[]> outgoing = new();
    private readonly Thread writer;
    private volatile string? failure;                          // why the writer stopped, or null

    /// <summary>The COM ports Windows lists now, sorted.</summary>
    public static string[] PortNames()
    {
        try
        {
            return SerialPort.GetPortNames().Distinct().OrderBy(n => n.Length).ThenBy(n => n, StringComparer.OrdinalIgnoreCase).ToArray();
        }
        catch (Exception ex) when (ex is PlatformNotSupportedException or IOException or UnauthorizedAccessException)
        {
            return Array.Empty<string>();
        }
    }

    /// <summary>Opens a port. Throws IOException or UnauthorizedAccessException (in use) if it cannot.</summary>
    public ComPortLink(string portName, int baudRate = 115200)
    {
        port = new SerialPort(portName, baudRate, Parity.None, 8, StopBits.One)
        {
            Handshake = Handshake.RequestToSend,
            ReadTimeout = SerialPort.InfiniteTimeout,
            WriteTimeout = 5000,
            DtrEnable = true,
        };
        port.DataReceived += (_, _) =>
        {
            try
            {
                int n = port.BytesToRead;
                if (n <= 0) return;
                var bytes = new byte[n];
                int got = port.Read(bytes, 0, n);
                if (got > 0) Received?.Invoke(got == n ? bytes : bytes[..got]);
            }
            catch (Exception ex) when (ex is IOException or InvalidOperationException or TimeoutException)
            {
                // the port went away (unplugged): the window notices on its next write
            }
        };
        port.Open();
        PortName = portName;
        writer = new Thread(Send) { IsBackground = true, Name = "COM port writer" };
        writer.Start();
    }

    // The writer thread: sends what Write queued, in order, a piece at a time (each piece has the
    // port's 5 s write timeout, so a board that holds CTS off for good is noticed).
    private void Send()
    {
        try
        {
            foreach (byte[] bytes in outgoing.GetConsumingEnumerable())
            {
                for (int at = 0; at < bytes.Length; at += PieceSize)
                    port.Write(bytes, at, Math.Min(PieceSize, bytes.Length - at));
            }
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or TimeoutException or UnauthorizedAccessException)
        {
            failure = ex.Message;
        }
    }

    /// <summary>The port's name (COM3).</summary>
    public string PortName { get; }

    /// <summary>Bytes from the board (on a background thread).</summary>
    public event Action<byte[]>? Received;

    /// <summary>True while the port is open and writes go through (the window checks it on its timer).</summary>
    public bool IsOpen => port.IsOpen && failure == null;

    /// <summary>
    /// A BREAK: the line held at space for 5 ms (<see cref="SerialPort.BreakState"/>), at once, ahead of
    /// what is queued and whatever CTS says, as Reggie Terminal's SerialLine sends it.
    /// </summary>
    public void SendBreak()
    {
        try
        {
            port.BreakState = true;
            Thread.Sleep(5);
            port.BreakState = false;
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or UnauthorizedAccessException)
        {
            failure = ex.Message;
        }
    }

    /// <summary>
    /// Queues bytes for the board and returns at once; they go out in order (pausing while the
    /// board holds CTS off). Throws IOException if an earlier write failed (the port stopped
    /// working, or the board held CTS off for 5 s).
    /// </summary>
    public void Write(byte[] bytes)
    {
        if (failure is { } why) throw new IOException(why);
        if (!port.IsOpen) throw new IOException("the port is closed");
        if (bytes.Length > 0) outgoing.Add(bytes);
    }

    public void Dispose()
    {
        outgoing.CompleteAdding();
        try
        {
            if (port.IsOpen) port.Close();
        }
        catch (IOException)
        {
        }
        port.Dispose();
        writer.Join(1000);
        outgoing.Dispose();
    }
}
