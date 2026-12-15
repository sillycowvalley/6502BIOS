using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// The console's File items, as Reggie Terminal has them (§6 of its document), on a console's menu
/// (Shift+right-click): Send File (as text), Stop Sending, Send XMODEM, Receive XMODEM, Cancel
/// XMODEM, Log to File, Clear Log, Stop Log, Timestamp Log Lines. The host writes to its line
/// through <c>write</c>, says how much it still has queued through <c>pending</c>, and hands every
/// byte from the board to <see cref="Received"/> (which feeds the screen unless XMODEM has the line).
/// </summary>
public sealed class ConsoleTools
{
    private readonly TerminalView view;
    private readonly Action<byte[]> write;
    private readonly Func<int> pending;
    private readonly Action dropQueue;
    private readonly DispatcherTimer timer;
    private ConsoleTextSend? sending;
    private ConsoleXmodem? xmodem;
    private ConsoleLog? log;
    private string? logPath;
    private long logWritten = -1;
    private long logFlushed;
    private readonly MenuItem stopSending, cancelXmodem, clearLog, stopLog, timestamps;

    public ConsoleTools(TerminalView view, Action<byte[]> write, Func<int> pending, Action dropQueue)
    {
        this.view = view;
        this.write = write;
        this.pending = pending;
        this.dropQueue = dropQueue;
        var sendFile = Item("Send _File…", async () => await SendFile());
        stopSending = Item("S_top Sending", StopSending);
        var sendX = Item("Send _XMODEM…", async () => await SendXmodem());
        var receiveX = Item("_Receive XMODEM…", async () => await ReceiveXmodem());
        cancelXmodem = Item("Cancel X_MODEM", CancelXmodem);
        var logTo = Item("Lo_g to File…", async () => await StartLog());
        clearLog = Item("Clear Lo_g", ClearLog);
        stopLog = Item("Stop L_og", StopLog);
        timestamps = Item("Timestamp Log Lines", ToggleTimestamps);
        timestamps.ToggleType = MenuItemToggleType.CheckBox;
        timestamps.IsChecked = SavedSettings.Current.ConsoleLogTimestamps;
        ToolTip.SetTip(sendFile, "Sends a text file as typed, each line ended by CR alone (for cat > name, or the BIOS's hex upload)");
        ToolTip.SetTip(sendX, "Type the board's receive command first (v3: RX name), then choose the file");
        ToolTip.SetTip(receiveX, "Type the board's send command first (v3: TX name), then choose where to save");
        view.ContextMenu ??= new ContextMenu();
        foreach (var item in new object[] { new Separator(), sendFile, stopSending, new Separator(), sendX, receiveX, cancelXmodem, new Separator(), logTo, clearLog, stopLog, timestamps })
            view.ContextMenu.Items.Add(item);
        view.ContextMenu.Opening += (_, _) => UpdateItems();
        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(20), DispatcherPriority.Background, (_, _) => Tick());
        timer.Start();
    }

    /// <summary>True while XMODEM has the line: keys are not sent.</summary>
    public bool Busy => xmodem is { Running: true };

    private static MenuItem Item(string header, Action click)
    {
        var item = new MenuItem { Header = header };
        item.Click += (_, _) => click();
        return item;
    }

    private void UpdateItems()
    {
        stopSending.IsEnabled = sending != null;
        cancelXmodem.IsEnabled = Busy;
        clearLog.IsEnabled = stopLog.IsEnabled = log != null;
    }

    private TopLevel? Top => TopLevel.GetTopLevel(view);

    private void Status(string text) => view.Status = text;

    /// <summary>Bytes from the board: logged, then the protocol's while XMODEM runs, else the screen's.</summary>
    public void Received(IReadOnlyList<byte> bytes)
    {
        var now = DateTime.Now;
        log?.Add(bytes, now);
        if (!Busy)
        {
            view.Model.Feed(bytes);
            return;
        }
        foreach (byte b in bytes)
        {
            if (!Busy)
            {
                view.Model.Feed(b);                      // what follows the transfer, the prompt, is the screen's
                continue;
            }
            Write(xmodem!.OnReceived(b, now));
            Status(xmodem.Progress);
            if (!xmodem.Running) FinishXmodem();
        }
    }

    private void Write(byte[] bytes)
    {
        if (bytes.Length > 0) write(bytes);
    }

    private void Tick()
    {
        if (sending != null && pending() < ConsoleTextSend.Chunk)
        {
            Write(sending.Next());
            Status(sending.Done ? $"Sent {sending.Name}" : $"Sending {sending.Name}: {sending.Left:N0} left");
            if (sending.Done) sending = null;
        }
        if (xmodem is { Running: true })
        {
            Write(xmodem.Tick(DateTime.Now));
            if (!xmodem.Running) FinishXmodem();
        }
        if (log != null && log.Version != logWritten && Environment.TickCount64 - logFlushed >= 1000) FlushLog();
    }

    private async Task<string?> PickOpen(string title)
    {
        if (Top is not { } top) return null;
        var files = await Host.Platform.PickToOpenAsync(top, new FilePick(title));
        return files.Count > 0 ? files[0] : null;
    }

    private async Task SendFile()
    {
        if (Busy || await PickOpen("Send a text file to the board") is not { } path) return;
        sending = new ConsoleTextSend(Path.GetFileName(path), HostFiles.Current.ReadBytes(path));
        Status($"Sending {sending.Name}: {sending.Left:N0} left");
    }

    private void StopSending()
    {
        if (sending == null) return;
        sending = null;
        dropQueue();
        Status("Send stopped.");
    }

    private async Task SendXmodem()
    {
        if (Busy || await PickOpen("Send a file by XMODEM (type the board's receive command first)") is not { } path) return;
        sending = null;
        xmodem = ConsoleXmodem.Send(Path.GetFileName(path), HostFiles.Current.ReadBytes(path), DateTime.Now);
        Status(xmodem.Progress);
    }

    private async Task ReceiveXmodem()
    {
        if (Busy || Top is not { } top) return;
        string? path = await Host.Platform.PickToSaveAsync(top, new FilePick("Save the file the board sends by XMODEM (type its send command first)"));
        if (path == null) return;
        sending = null;
        var (transfer, start) = ConsoleXmodem.Receive(Path.GetFileName(path), DateTime.Now);
        xmodem = transfer;
        receivePath = path;
        Write(start);
        Status(xmodem.Progress);
    }

    private string? receivePath;

    private void CancelXmodem()
    {
        if (!Busy) return;
        Write(xmodem!.Cancel());
        FinishXmodem();
    }

    private void FinishXmodem()
    {
        if (xmodem == null) return;
        if (!xmodem.Sending && xmodem.Done && receivePath != null)
        {
            // XMODEM pads the last block with 0x1A (Ctrl+Z): a text file ends at the first one
            byte[] data = xmodem.Received;
            int end = Array.IndexOf(data, (byte)0x1A);
            HostFiles.Current.WriteBytes(receivePath, end < 0 ? data : data[..end]);
        }
        Status(xmodem.Progress);
        receivePath = null;
        xmodem = null;
    }

    private async Task StartLog()
    {
        if (Top is not { } top) return;
        string name = $"hopper-{DateTime.Now:yyyyMMdd-HHmmss}.log";
        string? path = await Host.Platform.PickToSaveAsync(top, new FilePick("Log what the board sends to a file") { SuggestedName = name });
        if (path == null) return;
        log = new ConsoleLog { Timestamps = SavedSettings.Current.ConsoleLogTimestamps };
        logPath = path;
        logWritten = -1;
        FlushLog();
        Status($"Logging: {Path.GetFileName(path)}");
    }

    private void FlushLog()
    {
        if (log == null || logPath == null) return;
        try
        {
            HostFiles.Current.WriteBytes(logPath, log.Contents);
            logWritten = log.Version;
            logFlushed = Environment.TickCount64;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Status($"The log could not be written: {ex.Message}");
            log = null;
        }
    }

    private void ClearLog()
    {
        if (log == null) return;
        log.Clear();
        FlushLog();
        Status("Log cleared.");
    }

    /// <summary>Ends the log, writing what it holds (Stop Log, a disconnect, the window closing).</summary>
    public void StopLog()
    {
        if (log == null) return;
        FlushLog();
        log = null;
        logPath = null;
        Status("Log closed.");
    }

    private void ToggleTimestamps()
    {
        bool on = !SavedSettings.Current.ConsoleLogTimestamps;
        SavedSettings.Current.ConsoleLogTimestamps = on;
        SavedSettings.Save();
        timestamps.IsChecked = on;
        if (log != null) log.Timestamps = on;
        Status(on ? "Log lines timestamped." : "Log lines as received.");
    }
}
