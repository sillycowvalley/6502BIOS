using System.Text;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Layout;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// Tools → Real Board Console: the real board's console through a COM port, shown in the main
/// window's console area in place of the emulator's (115200 baud, RTS/CTS),
/// with Send File to SBC (the v3 BIOS's RX, by XMODEM), Receive File from SBC (TX), Send Program to
/// SBC (hex), Install /bin (v2: receive with hex, then the rest packed through it; v3: hex for each program), Install /usr (packed through receive) and Flash SBC BIOS (FLASH). The transfers' logic is in <see cref="SerialTransfer"/> and <see cref="HexSend"/>.
/// </summary>
public sealed class RealBoardPanel : UserControl
{
    private readonly ComboBox ports = new() { MinWidth = 110 };
    private readonly Button connect = new() { Content = "Connect", MinWidth = 90 };
    private readonly TerminalView terminal = new();

    /// <summary>The real board's console.</summary>
    internal TerminalView Terminal => terminal;
    private readonly ConsoleTools tools;
    private readonly TextBlock status = new() { Margin = new Thickness(0, 6, 0, 0), TextWrapping = Avalonia.Media.TextWrapping.Wrap, MaxWidth = 650, HorizontalAlignment = HorizontalAlignment.Left };
    private readonly TextBlock biosVersion = new() { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12, 0, 0, 0), Foreground = Avalonia.Media.Brushes.DimGray };
    private readonly List<Button> transferButtons = new();
    private readonly DispatcherTimer timer;
    private ISerialLink? link;
    private SerialTransfer? transfer;
    private HexSend? hexSend;
    private HexInstall? install;            // Install /bin on v3
    private ReceiveInstall? usrInstall;     // Install /usr, and Install /bin on v2
    private bool usrInstallIsBin;           // usrInstall is Install /bin
    private string? usrLeftOut;             // Install /usr: the files too big to send, or null
    private Button? installUsr;             // v2: Install /usr
    private Button? flashBios;              // v3: Flash SBC BIOS
    private AppletUploader? upload;         // Send File to SBC on v2: the receive applet
    private bool building;                  // Install /bin: building the programs
    private string? saveTo;                 // Receive File from SBC: where the file goes
    private DateTime lastTick = DateTime.UtcNow;
    private string? repositoryBios;         // the repository's v2 BIOS version ("" when not found)
    private BiosCheck? biosCheck;           // v2, before Install /bin and /usr: the board's BIOS version
    private Action? afterCheck;             //   and what starts once it is new enough
    private ReceiveInstall? hopperInstall;  // a Hopper program from the IDE (F5, Ctrl+F5): its VM and itself
    private string? hopperCommand;          // then typed: hvm name, hvmd name
    private HopperRemote? ending;           // a program told to end (q): its frames are still taken out until its end

    public RealBoardPanel()
    {
        Button Make(string text, EventHandler<Avalonia.Interactivity.RoutedEventArgs> click, bool transferButton = false)
        {
            var b = new Button { Content = text, MinWidth = 90 };
            b.Click += click;
            if (transferButton) transferButtons.Add(b);
            return b;
        }
        connect.Click += async (_, _) => { if (link == null) await Connect(); else Disconnect("Disconnected."); };
        var top = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 6,
            Margin = new Thickness(0, 0, 0, 8),
            Children =
            {
                new TextBlock { Text = "Port:", VerticalAlignment = VerticalAlignment.Center },
                ports,
                Make("Refresh", (_, _) => FillPorts()),
                connect,
                biosVersion,
            },
        };
        var bottom = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 6,
            Margin = new Thickness(0, 8, 0, 0),
            Children =
            {
                Make("Send File to SBC…", async (_, _) => await SendFile(), true),
                Make("Receive File from SBC…", async (_, _) => await ReceiveFile(), true),
                Make("Send Program to SBC…", async (_, _) => await SendProgram(), true),
                Make("Install /bin", async (_, _) => await InstallBin(), true),
                (installUsr = Make("Install /usr", (_, _) => InstallUsr(), true)),
                (flashBios = Make("Flash SBC BIOS…", async (_, _) => await FlashBios(), true)),
            },
        };
        var view = new Border { Child = terminal, HorizontalAlignment = HorizontalAlignment.Left };
        view.Classes.Add("view");
        var panel = new DockPanel();
        DockPanel.SetDock(top, Dock.Top);
        DockPanel.SetDock(status, Dock.Bottom);
        DockPanel.SetDock(bottom, Dock.Bottom);
        panel.Children.Add(top);
        panel.Children.Add(status);
        panel.Children.Add(bottom);
        panel.Children.Add(view);
        Content = panel;

        terminal.Send += bytes =>
        {
            if (transfer != null && transfer.Running || tools.Busy) return;      // keys would break the transfer
            WriteKeys(bytes);
        };
        tools = new ConsoleTools(terminal, Write, () => 0, () => { });
        terminal.BreakRequested += () =>
        {
            if (transfer == null || !transfer.Running) link?.SendBreak();   // at once, ahead of what is queued
        };
        terminal.Model.Reply += text => Write(Encoding.ASCII.GetBytes(text));
        terminal.CopyRequested += async () =>
        {
            var clipboard = TopLevel.GetTopLevel(this)?.Clipboard;
            if (clipboard != null) await clipboard.SetTextAsync(terminal.SelectedText);
            terminal.ClearSelection();
        };
        terminal.PasteRequested += async () =>
        {
            var clipboard = TopLevel.GetTopLevel(this)?.Clipboard;
            var (text, problem) = await ConsolePaste.ReadAsync(clipboard == null ? null : clipboard.GetTextAsync);
            if (problem != null) status.Text = problem;
            if (string.IsNullOrEmpty(text) || link == null) return;
            if (transfer != null && transfer.Running) return;      // keys would break the transfer
            var bytes = TerminalModel.PasteBytes(text, terminal.Model.Extended);
            WriteKeys(bytes);                                       // RTS/CTS holds the PC when the board falls behind
            status.Text = $"Pasted {bytes.Length} characters.";
        };
        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(250), DispatcherPriority.Background, (_, _) => Tick());
    }

    /// <summary>Shows the panel: lists the COM ports and starts the transfer clock.</summary>
    public void Open()
    {
        FillPorts();
        timer.Start();
        UpdateButtons();
    }

    /// <summary>Hides the panel's work: closes the COM port and stops the clock.</summary>
    public void Shut()
    {
        timer.Stop();
        Disconnect(null);
    }

    /// <summary>True while a COM port is open.</summary>
    public bool Connected => link != null;

    /// <summary>The debugger of the Hopper program the IDE runs on the board under hvmd (F5), or null.</summary>
    public HopperRemote? Remote { get; private set; }

    /// <summary>After bytes from the board while the IDE runs a Hopper program on it (on the UI thread).</summary>
    public event Action? HopperProgress;

    /// <summary>
    /// Runs a Hopper program from the IDE (F5, Ctrl+F5): sends <paramref name="files"/> (its VM in /bin
    /// and the program) through receive, installed first with hex from <paramref name="receiverHex"/>,
    /// then types <paramref name="command"/>. With <paramref name="makeRemote"/>, the program runs under
    /// the debugger: its frames go to it, and the keys typed reach the program through it. Null when
    /// started, else why not.
    /// </summary>
    public string? RunHopper(IReadOnlyList<PackedFile> files, string receiverHex, string command, Func<Action<string>, HopperRemote>? makeRemote)
    {
        if (link == null) return "Connect to the board first (Port, Connect).";
        if (!terminal.Model.AtPrompt()) return "The board is not at its prompt: press Enter in the console (or end the program running), then try again.";
        if (transfer != null || hopperInstall != null || usrInstall is { Running: true } || install is { Running: true } || building)
            return "The board is busy with a transfer.";
        hopperInstall = new ReceiveInstall(files, receiverHex: receiverHex);
        hopperCommand = command;
        Remote = makeRemote?.Invoke(line => Write(Encoding.ASCII.GetBytes(line + "\r")));
        Write(hopperInstall.Start());
        status.Text = hopperInstall.Progress + "…";
        UpdateButtons();
        terminal.Focus();
        return null;
    }

    /// <summary>Shift+F5: a program under the debugger is ended (q); the IDE lets go of it.</summary>
    public void EndHopper()
    {
        if (Remote is { Active: true })
        {
            Write(Encoding.ASCII.GetBytes("q\r"));
            ending = Remote;                                   // the answers already asked for, and its end, still come
        }
        Remote = null;
        hopperInstall = null;
        hopperCommand = null;
        UpdateButtons();
    }

    // keys from the console: to the program through the debugger while one runs under hvmd
    private void WriteKeys(byte[] bytes)
    {
        if (Remote?.KeysLines(bytes) is { } lines)
            foreach (string line in lines) Write(Encoding.ASCII.GetBytes(line + "\r"));
        else Write(bytes);
    }

    /// <summary>Connects to a link already open (tests: an emulated board behind it).</summary>
    internal void ConnectForTest(ISerialLink opened)
    {
        link = opened;
        link.Received += bytes => Dispatcher.UIThread.Post(() => OnReceived(bytes));
        connect.Content = "Disconnect";
        ports.IsEnabled = false;
        UpdateButtons();
    }

    private TopLevel Top => TopLevel.GetTopLevel(this)!;

    /// <summary>Install /usr, as its button (tests).</summary>
    internal void InstallUsrForTest() => InstallUsr();

    /// <summary>The status line, for tests.</summary>
    internal string Status => status.Text ?? "";

    private void FillPorts()
    {
        string? chosen = ports.SelectedItem as string;
        var names = Host.Platform.SerialPortNames();
        ports.ItemsSource = names;
        if (chosen != null && names.Contains(chosen)) ports.SelectedItem = chosen;
        else if (names.Length > 0) ports.SelectedIndex = names.Length - 1;  // a USB adapter is usually the last
        status.Text = names.Length == 0 ? "No COM port found: plug the board's USB cable in, then Refresh." : status.Text;
    }

    private async Task Connect()
    {
        if (ports.SelectedItem is not string name)
        {
            status.Text = "Choose the board's COM port first (Refresh lists them).";
            return;
        }
        try
        {
            connect.IsEnabled = false;
            link = await Host.Platform.OpenSerialAsync(name);
            link.Received += bytes => Dispatcher.UIThread.Post(() => OnReceived(bytes));
            connect.Content = "Disconnect";
            ports.IsEnabled = false;
            status.Text = $"Connected to {link.PortName} at 115200 baud (RTS/CTS). Press Enter for the prompt.";
            terminal.Focus();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or InvalidOperationException)
        {
            link = null;
            status.Text = $"Could not open {name}: {ex.Message} (another program, a terminal perhaps, may have it open).";
        }
        catch (OperationCanceledException)
        {
            link = null;
            status.Text = "No port was chosen.";
        }
        finally
        {
            connect.IsEnabled = true;
        }
        UpdateButtons();
    }

    private void Disconnect(string? message)
    {
        tools.StopLog();
        transfer = null;
        hexSend = null;
        upload = null;
        install = null;
        usrInstall = null;
        biosCheck = null;
        afterCheck = null;
        hopperInstall = null;
        hopperCommand = null;
        Remote = null;
        ending = null;
        link?.Dispose();
        link = null;
        connect.Content = "Connect";
        ports.IsEnabled = true;
        if (message != null) status.Text = message;
        UpdateButtons();
    }

    private void UpdateButtons()
    {
        bool idle = link != null && !building && (transfer == null || !transfer.Running) && (install == null || !install.Running)
            && (usrInstall == null || !usrInstall.Running) && upload == null && hopperInstall == null && biosCheck == null;
        foreach (var b in transferButtons) b.IsEnabled = idle;
        // the v2 board's BIOS is in an EEPROM (burnt off the board): it gets /usr instead
        if (installUsr != null) installUsr.IsVisible = !V3;
        if (flashBios != null) flashBios.IsVisible = V3;
        // v2: the version the repository's BIOS would build, to compare with the board's "system ready" line
        repositoryBios ??= BiosVersion.OfRepository() ?? "";
        biosVersion.Text = repositoryBios.Length == 0 ? "" : $"Repository BIOS {repositoryBios}";
        biosVersion.IsVisible = !V3 && repositoryBios.Length != 0;
    }

    private void Write(byte[] bytes)
    {
        if (link == null || bytes.Length == 0) return;
        try
        {
            link.Write(bytes);
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or TimeoutException or UnauthorizedAccessException)
        {
            Disconnect($"The COM port stopped working: {ex.Message}");
        }
    }

    private void OnReceived(byte[] bytes)
    {
        if (link == null) return;
        foreach (byte b in bytes)
        {
            if (hopperInstall != null)
            {
                Write(hopperInstall.OnReceived(b));
                if (hopperInstall.Running) status.Text = hopperInstall.Progress + "…";
                else
                {
                    if (hopperInstall.Error == null)
                    {
                        status.Text = $"Sent {string.Join(", ", hopperInstall.Files.Select(f => f.Path))}; typed {hopperCommand}.";
                        Write(Encoding.ASCII.GetBytes(hopperCommand + "\r"));
                    }
                    else
                    {
                        status.Text = $"The Hopper program was not sent: {hopperInstall.Error}";
                        Remote = null;
                    }
                    hopperInstall = null;
                    UpdateButtons();
                }
                continue;
            }
            if ((Remote ?? ending) is { } filter)
            {
                var plain = filter.Filter(new[] { b });            // hvmd's frames are the debugger's
                if (plain.Count > 0) tools.Received(plain.ToArray());
                if (filter == ending && ending.Ended) ending = null;
                continue;
            }
            if (transfer != null && transfer.Running)
            {
                Write(transfer.OnReceived(b));                      // board text comes back through transfer.Text
                if (!transfer.Running) Finish();
                continue;
            }
            tools.Received(new[] { b });
            if (biosCheck != null)
            {
                Write(biosCheck.OnReceived(b));
                if (!biosCheck.Running)
                {
                    var check = biosCheck;
                    var then = afterCheck;
                    biosCheck = null;
                    afterCheck = null;
                    UpdateButtons();
                    if (check.Passed) then?.Invoke();
                    else status.Text = check.Problem;
                }
                continue;
            }
            if (upload != null && !upload.Finished)
            {
                string? reply = upload.OnOutput(((char)b).ToString());
                if (reply != null) Write(Encoding.ASCII.GetBytes(reply));
                if (upload.Finished)
                {
                    status.Text = upload.Stage == UploadStage.Running
                        ? $"Sent: {upload.ResultText.Split('\n').LastOrDefault(l => l.Contains("saved", StringComparison.OrdinalIgnoreCase)) ?? upload.ResultText}"
                        : $"The file was not sent: {upload.FailureText}";
                    upload = null;
                    UpdateButtons();
                }
                continue;
            }
            if (install != null && install.Running)
            {
                Write(install.OnReceived(b));
                if (install.Running) status.Text = install.Progress + "…";
                else
                {
                    status.Text = install.Error == null ? $"Installed {install.Installed} files in /bin." : $"Install /bin stopped: {install.Error}";
                    UpdateButtons();
                }
                continue;
            }
            if (usrInstall != null && usrInstall.Running)
            {
                Write(usrInstall.OnReceived(b));
                if (usrInstall.Running) status.Text = usrInstall.Progress + "…";
                else
                {
                    status.Text = usrInstallIsBin
                        ? (usrInstall.Error == null ? $"Installed {usrInstall.Installed + 1} files in /bin." : $"Install /bin stopped: {usrInstall.Error}")
                        : (usrInstall.Error == null ? $"Installed {usrInstall.Installed} files in /usr." : $"Install /usr stopped: {usrInstall.Error}")
                            + (usrLeftOut == null ? "" : " " + usrLeftOut);
                    UpdateButtons();
                }
                continue;
            }
            if (hexSend != null && !hexSend.Sent)
            {
                var hex = hexSend.OnReceived(b);
                if (hex.Length > 0)
                {
                    status.Text = $"Sending {hex.Length} bytes of HEX…";
                    Write(hex);
                }
            }
        }
        terminal.Refresh();
        if (Remote != null || hopperCommand != null) HopperProgress?.Invoke();
    }

    private void Tick()
    {
        var now = DateTime.UtcNow;
        var elapsed = now - lastTick;
        lastTick = now;
        if (link is { IsOpen: false })
        {
            Disconnect("The port stopped working (the board's USB cable unplugged?).");
            return;
        }
        if (transfer == null || !transfer.Running) return;
        Write(transfer.OnTick(elapsed));
        if (!transfer.Running) Finish();
        else status.Text = transfer.Progress;
    }

    private void Start(SerialTransfer t)
    {
        transfer = t;
        t.Text += b => terminal.Model.Feed(b);
        Write(t.Start());
        status.Text = $"Typed {t.Command.TrimEnd()}; waiting for the board…";
        UpdateButtons();
        terminal.Focus();
    }

    private void Finish()
    {
        var t = transfer!;
        if (t.Done && t.Data is byte[] data && saveTo != null)
        {
            try
            {
                HostFiles.Current.WriteBytes(saveTo, data);
                status.Text = $"Received {data.Length} bytes into {saveTo}.";
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                status.Text = $"Received {data.Length} bytes, but could not save {saveTo}: {ex.Message}";
            }
        }
        else if (t.Done)
        {
            status.Text = $"Sent. {t.Progress}.";
        }
        else
        {
            status.Text = $"The transfer stopped: {t.Error}";
        }
        saveTo = null;
        UpdateButtons();
        terminal.Refresh();
        terminal.Focus();                                           // ready to type at the board
    }

    private bool AtPrompt()
    {
        if (terminal.Model.AtPrompt()) return true;
        status.Text = "The board is not at its prompt: press Enter in the console (or end the program running), then try again.";
        return false;
    }

    /// <summary>The board the IDE is set to (Debug → Board): v2 sends files with the receive applet, v3 by XMODEM.</summary>
    public Hopper6502.Emu.BoardModel Board
    {
        get => board;
        set
        {
            board = value;
            UpdateButtons();
        }
    }

    private Hopper6502.Emu.BoardModel board = Hopper6502.Emu.BoardModel.V2;

    private bool V3 => Board == Hopper6502.Emu.BoardModel.V3;

    private async Task SendFile()
    {
        if (link == null || !AtPrompt()) return;
        var files = await Host.Platform.PickToOpenAsync(Top, new FilePick(V3 ? "Send a file to the board (XMODEM)" : "Send a file to the board"));
        string? path = files.Count > 0 ? files[0] : null;
        if (path == null) return;
        byte[] data;
        try { data = HostFiles.Current.ReadBytes(path); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            status.Text = $"Could not read {path}: {ex.Message}";
            return;
        }
        string? name = await InputDialog.Ask("Send File to SBC", "The name on the board (1-15 of a-z, A-Z, 0-9, '.' and '-'):", AppletUploader.BoardFileName(path));
        if (string.IsNullOrWhiteSpace(name)) return;
        if (V3)
        {
            Start(SerialTransfer.Send(name.Trim(), data));
            return;
        }
        // v2 has no XMODEM: as Copy File to Board does in the emulator, upload the small receive
        // applet (Applets/Tools/receive.asm) with hex, run "receive name" and send the file as hex
        string? source = RomImage.FindApplet(Path.Combine("Tools", "receive.asm"));
        if (source == null)
        {
            status.Text = "Applets/Tools/receive.asm was not found above the IDE's folder; it receives files on the board.";
            return;
        }
        building = true;
        UpdateButtons();
        status.Text = "Building the receive applet…";
        var tool = await Task.Run(() => BuildService.Build(source, HostFiles.TryReadText));
        building = false;
        if (link == null) return;
        if (!tool.Success)
        {
            status.Text = $"Applets/Tools/receive.asm does not build: {tool.Messages.FirstOrDefault(m => !m.IsWarning)}";
            UpdateButtons();
            return;
        }
        upload = new AppletUploader("receive", tool.ToIntelHex(), arguments: name.Trim(), payload: AppletUploader.ReceivePayload(data));
        status.Text = $"Sending {Path.GetFileName(path)} ({data.Length} bytes) as {name.Trim()}: the receive applet first, then the file…";
        UpdateButtons();
        Write(Encoding.ASCII.GetBytes("\r"));                     // a fresh prompt to start from
        terminal.Focus();
    }

    private async Task ReceiveFile()
    {
        if (link == null || !AtPrompt()) return;
        if (!V3)
        {
            status.Text = "Receive File from SBC uses the v3 BIOS's TX (XMODEM); the v2 BIOS has no way to send a file back yet. To look at a text file, type cat name.";
            return;
        }
        string? name = await InputDialog.Ask("Receive File from SBC", "The file on the board:");
        if (string.IsNullOrWhiteSpace(name)) return;
        string? path = await Host.Platform.PickToSaveAsync(Top, new FilePick($"Save {name.Trim()} on this PC") { SuggestedName = name.Trim() });
        if (path == null) return;
        saveTo = path;
        Start(SerialTransfer.Receive(name.Trim()));
    }

    private async Task SendProgram()
    {
        if (link == null || !AtPrompt()) return;
        string? path = await PickHex("Send a program to the board (its .hex: hex installs it)");
        if (path == null) return;
        string name = AppletUploader.FileNameFor(Path.GetFileNameWithoutExtension(path));
        hexSend = new HexSend(BiosShell.Unix.Hex(name) + "\r", HostFiles.Current.ReadText(path));
        Write(hexSend.Start());
        status.Text = $"Typed hex {name}; the HEX follows when the board asks for it.";
        terminal.Focus();
    }

    /// <summary>
    /// Puts the sample sources in /usr/src/c and /usr/src/vasm with mkdir and receive (both in /bin:
    /// Install /bin first).
    /// </summary>
    private void InstallUsr()
    {
        if (link == null || !AtPrompt()) return;
        var leftOut = new List<string>();
        var files = UsrFiles.Find(null, leftOut);
        usrLeftOut = UsrFiles.LeftOutMessage(leftOut);
        if (files.Count == 0)
        {
            status.Text = "No samples were found (Applets/C/Samples and Applets/VM/Samples above the IDE's folder).";
            return;
        }
        string? ver = RomImage.FindApplet(Path.Combine("Commands", "ver.asm"));
        var built = ver == null ? null : BuildService.Build(ver, HostFiles.TryReadText);
        CheckBiosThen(built is { Success: true } ? built.ToIntelHex() : null, () => StartUsrInstall(files));
    }

    private void StartUsrInstall(List<UsrFile> files)
    {
        usrInstall = ReceiveInstall.Usr(files);
        usrInstallIsBin = false;
        Write(usrInstall.Start());
        status.Text = usrInstall.Progress + "…";
        UpdateButtons();
        terminal.Focus();
    }

    /// <summary>
    /// Builds the programs for /bin and installs them: on v2 receive with hex /bin/receive, then the
    /// rest packed through it; on v3 each with hex.
    /// </summary>
    private async Task InstallBin()
    {
        if (link == null || !AtPrompt()) return;
        building = true;
        UpdateButtons();
        var top = TopLevel.GetTopLevel(this);
        if (top != null) top.Cursor = new Avalonia.Input.Cursor(Avalonia.Input.StandardCursorType.Wait);
        status.Text = "Building the programs for /bin (a few seconds)…";
        var (programs, errors) = await Task.Run(() => BinPrograms.Build(HostFiles.TryReadText));
        if (top != null) top.Cursor = null;
        building = false;
        UpdateButtons();
        if (link == null) return;
        if (programs.Count == 0)
        {
            status.Text = "No programs for /bin were found (Applets/Commands above the IDE's folder).";
            return;
        }
        string notBuilt = errors.Count > 0 ? $" Not built: {string.Join("; ", errors)}" : "";
        if (V3)
        {
            install = new HexInstall(programs.Select(p => ("/bin/" + p.Name, p.Result.ToIntelHex())).ToList());
            Write(install.Start());
            status.Text = install.Progress + "…" + notBuilt;
        }
        else
        {
            // receive with hex, then every other program packed through it
            var bin = ReceiveInstall.Bin(programs);
            if (bin == null)
            {
                status.Text = "Install /bin needs receive (Applets/Tools/receive.asm), which did not build." + notBuilt;
                return;
            }
            CheckBiosThen(programs.FirstOrDefault(p => p.Name == "ver")?.Result.ToIntelHex(), () =>
            {
                usrInstall = bin;
                usrInstallIsBin = true;
                Write(usrInstall.Start());
                status.Text = usrInstall.Progress + "…" + notBuilt;
                UpdateButtons();
            });
        }
        UpdateButtons();
        terminal.Focus();
    }

    /// <summary>
    /// v2: installs and runs ver to learn the board's BIOS version, then starts the install only if
    /// it is as new as the repository's; an older one stops it with what to burn. Without ver or
    /// the repository's version there is nothing to compare: the install starts at once.
    /// </summary>
    private void CheckBiosThen(string? verHex, Action then)
    {
        repositoryBios ??= BiosVersion.OfRepository() ?? "";
        if (verHex == null || repositoryBios.Length == 0)
        {
            then();
            return;
        }
        biosCheck = new BiosCheck(verHex, repositoryBios);
        afterCheck = then;
        status.Text = "Checking the board's BIOS version (installing /bin/ver)…";
        Write(biosCheck.Start());
        UpdateButtons();
        terminal.Focus();
    }

    private async Task FlashBios()
    {
        if (link == null || !AtPrompt()) return;
        string? path = await PickHex("Flash a new BIOS (the v3 board's BIOS.hex, built for the v3 board)");
        if (path == null) return;
        hexSend = new HexSend("FLASH\r", HostFiles.Current.ReadText(path));
        Write(hexSend.Start());
        status.Text = "Typed FLASH; the BIOS follows when the board asks for it. Press the board's reset button when it says FLASHED.";
        terminal.Focus();
    }

    private async Task<string?> PickHex(string title)
    {
        var files = await Host.Platform.PickToOpenAsync(Top, new FilePick(title) { Kinds = new[] { ("Intel HEX", new[] { "*.hex" }) } });
        return files.Count > 0 ? files[0] : null;
    }
}
