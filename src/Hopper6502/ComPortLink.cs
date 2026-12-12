using System.IO.Ports;

namespace Hopper6502;

/// <summary>
/// The real board's serial line through a COM port (the v2 / v3 board's USB serial adapter):
/// 115200 baud, 8-N-1, RTS/CTS. Bytes that arrive are raised on a background thread. UI-free.
/// </summary>
public sealed class ComPortLink : ISerialLink
{
    private readonly SerialPort port;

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
    }

    /// <summary>The port's name (COM3).</summary>
    public string PortName { get; }

    /// <summary>Bytes from the board (on a background thread).</summary>
    public event Action<byte[]>? Received;

    /// <summary>True while the port is open.</summary>
    public bool IsOpen => port.IsOpen;

    /// <summary>Sends bytes to the board (waits while the board holds CTS off).</summary>
    public void Write(byte[] bytes)
    {
        if (bytes.Length > 0) port.Write(bytes, 0, bytes.Length);
    }

    public void Dispose()
    {
        try
        {
            if (port.IsOpen) port.Close();
        }
        catch (IOException)
        {
        }
        port.Dispose();
    }
}
