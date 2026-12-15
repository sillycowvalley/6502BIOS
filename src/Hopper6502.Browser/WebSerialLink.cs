using System.Runtime.InteropServices.JavaScript;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// The real board's USB serial port in the browser, through Web Serial (Chrome and Edge) and
/// wwwroot/serial.js: 115200 baud, 8-N-1, RTS/CTS, as the Windows app's COM port. The bytes the
/// board sends are taken every 10 ms and raised as <see cref="Received"/>.
/// </summary>
public sealed partial class WebSerialLink : ISerialLink
{
    [JSImport("supported", "serial")] private static partial bool Supported();
    [JSImport("open", "serial")] private static partial Task<string> Open(int baudRate);
    [JSImport("take", "serial")] [return: JSMarshalAs<JSType.Array<JSType.Number>>] private static partial byte[] Take();
    [JSImport("failure", "serial")] private static partial string Failure();
    [JSImport("write", "serial")] private static partial void Send([JSMarshalAs<JSType.Array<JSType.Number>>] byte[] bytes);
    [JSImport("close", "serial")] private static partial Task Close();
    [JSImport("sendBreak", "serial")] private static partial Task Break();

    /// <summary>What the port list shows: the browser asks which port when connecting.</summary>
    public const string Name = "USB serial (the browser asks which)";

    private readonly DispatcherTimer timer;
    private bool open = true;

    private WebSerialLink()
    {
        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(10), DispatcherPriority.Background, (_, _) =>
        {
            byte[] bytes = Take();
            if (bytes.Length > 0) Received?.Invoke(bytes);
        });
        timer.Start();
    }

    /// <summary>True once serial.js is loaded and this browser has Web Serial.</summary>
    public static bool Available { get; private set; }

    /// <summary>Loads serial.js and asks whether this browser has Web Serial.</summary>
    public static async Task LoadAsync()
    {
        try
        {
            await JSHost.ImportAsync("serial", "../serial.js");
            Available = Supported();
        }
        catch (JSException)
        {
            Available = false;
        }
    }

    /// <summary>Asks which port and opens it. Throws as <see cref="IHopperPlatform.OpenSerialAsync"/> says.</summary>
    public static async Task<ISerialLink> OpenAsync(int baudRate)
    {
        string result = await Open(baudRate);
        if (result == "cancelled") throw new OperationCanceledException();
        if (result.Length > 0) throw new IOException(result);
        return new WebSerialLink();
    }

    public string PortName => "the USB serial port";

    public event Action<byte[]>? Received;

    /// <summary>True while the port is open and working (false once it failed: unplugged, say).</summary>
    public bool IsOpen => open && Failure().Length == 0;

    /// <summary>A BREAK: the line held at space for 5 ms (Web Serial's setSignals break).</summary>
    public void SendBreak()
    {
        if (open) _ = Break();
    }

    public void Write(byte[] bytes)
    {
        if (!open) throw new IOException("the port is closed");
        if (Failure() is { Length: > 0 } problem) throw new IOException(problem);
        if (bytes.Length > 0) Send(bytes);
    }

    public void Dispose()
    {
        if (!open) return;
        open = false;
        timer.Stop();
        _ = Close();
    }
}
