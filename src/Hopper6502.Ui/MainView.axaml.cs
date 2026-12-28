using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Styling;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// The IDE's main screen: the sources in tabs over Messages and the debugger's panes (the Machine
/// tab), and the board's console the full height on the right, under a menu bar with Visual Studio's keys. A window hosts it on Windows (MainWindow),
/// the page in the browser. This part holds the set-up, the menus and the keys;
/// MainView.Files.cs the files and editors; MainView.Debug.cs building, running and debugging.
/// </summary>
public partial class MainView : UserControl
{
    private readonly DispatcherTimer timer;
    private readonly List<MessageItem> messages = new();

    private AppSettings Settings => SavedSettings.Current;

    private static IHopperPlatform Platform => Host.Platform;

    private bool Dark => Application.Current?.ActualThemeVariant == ThemeVariant.Dark;

    public MainView() : this(Array.Empty<string>()) { }

    /// <summary>Opens the files given (or those open last time).</summary>
    public MainView(IReadOnlyList<string> startFiles)
    {
        InitializeComponent();
        var settings = Settings;

        if (settings.BottomHeight is double bottom && double.IsFinite(bottom) && bottom >= 140)
            LeftGrid.RowDefinitions[2].Height = new GridLength(bottom);

        hopperMode = Platform.StartsInHopperMode ?? settings.HopperMode;
        DarkModeMenu.IsChecked = settings.DarkMode;
        SaveHexMenu.IsChecked = settings.SaveHex;
        SaveBinMenu.IsChecked = settings.SaveBin;
        SaveLstMenu.IsChecked = settings.SaveLst;
        FullSpeedMenu.IsChecked = settings.FullSpeed;
        SoundMenu.IsChecked = settings.Sound;
        RomModeMenu.IsChecked = settings.RunMode == RunMode.RomProgram;
        AppletModeMenu.IsChecked = settings.RunMode == RunMode.BiosApplet;
        ShowBoardChoice();

        // What only some platforms have: Exit and the settings folder on Windows, the real board over a COM port.
        ExitSeparator.IsVisible = ExitMenu.IsVisible = Platform.CanExit;
        SettingsFolderSeparator.IsVisible = SettingsFolderMenu.IsVisible = Platform.HasSettingsFolder;
        MusicFolderMenu.IsVisible = Platform.HasMusicFolder;
        RealBoardSeparator.IsVisible = RealBoardMenu.IsVisible = Platform.HasSerial;
        Platform.ExtendFileMenu(FileMenu, this);

        Tabs.SelectionChanged += (_, _) => OnActiveDocumentChanged();
        Terminal.Send += OnTerminalSend;
        RealBoard.HopperProgress += OnBoardHopperProgress;
        Terminal.BreakRequested += () => session?.SendBreak();
        consoleTools = new ConsoleTools(Terminal, bytes => session?.Send(bytes), () => session?.PendingInput ?? 0, () => session?.ClearInput());
        Terminal.CopyRequested += () => OnConsoleCopy(this, new RoutedEventArgs());
        Terminal.PasteRequested += () => OnConsolePaste(this, new RoutedEventArgs());
        Terminal.Model.Reply += text => session?.Send(text);
        ApplyConsoleLook();

        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(Platform.EmulatorThread ? 30 : 15), DispatcherPriority.Background, OnTick);
        timer.Start();

        ApplyMode();
        OpenModeFiles(startFiles);
        RebuildRecentMenu();
        ReportReady();
        UpdateView();
    }

    // ---- The two modes: Hopper Assembly's menus, or Hopper's (View → Hopper Mode) ----

    private bool hopperMode;

    /// <summary>True in Hopper mode: Hopper's menus, and F7, F5 and Ctrl+F5 build, debug and run Hopper programs (.hs).</summary>
    internal bool HopperMode => hopperMode;

    /// <summary>The active tab's file, or null (an untitled tab, or none).</summary>
    internal string? ActiveDocumentPath => ActiveDocument?.Path;

    /// <summary>Shows the menu items of the mode the IDE is in (class "asm" or "hopper"), hides the other's.</summary>
    private void ApplyMode()
    {
        HopperModeMenu.IsChecked = hopperMode;
        foreach (var item in MainMenu.Items.OfType<MenuItem>()) ApplyMode(item);
    }

    private void ApplyMode(MenuItem menu)
    {
        foreach (var child in menu.Items.OfType<Control>())
        {
            if (child.Classes.Contains("asm")) child.IsVisible = !hopperMode;
            else if (child.Classes.Contains("hopper")) child.IsVisible = hopperMode;
            if (child is MenuItem sub) ApplyMode(sub);
        }
    }

    /// <summary>Opens the files given, else those open when the IDE last left this mode; in Hopper mode with none, the Hello sample.</summary>
    private void OpenModeFiles(IReadOnlyList<string> startFiles)
    {
        var settings = Settings;
        var store = HostFiles.Current;
        var files = startFiles.Where(store.FileExists).ToList();
        if (files.Count == 0) files = (hopperMode ? settings.HopperOpenFiles : settings.OpenFiles).Where(store.FileExists).ToList();
        if (files.Count == 0 && hopperMode && RomImage.FindApplet(Path.Combine("Hopper", "Samples", "Hello.hs")) is { } hello) files.Add(hello);
        foreach (string file in files) OpenFile(file, activate: false);
        string? active = startFiles.FirstOrDefault(store.FileExists) ?? (hopperMode ? settings.HopperActiveFile : settings.ActiveFile);
        var activeDoc = documents.FirstOrDefault(d => SamePath(d.Path, active)) ?? documents.FirstOrDefault();
        if (activeDoc != null) Tabs.SelectedItem = activeDoc.Tab;
        if (documents.Count == 0) NewDocument();
    }

    private void ReportReady()
    {
        if (hopperMode)
            Report("Hopper mode. F7 builds the Hopper program, F5 debugs it on the emulated board, Ctrl+F5 runs it.");
        else
            Report(documents.Any(d => d.Path != null)
                ? "Ready. F7 builds, F5 runs with the debugger, Ctrl+F5 without."
                : "Open a Hopper Assembly program (File → Open) to start. F7 builds, F5 runs it with the debugger.");
    }

    /// <summary>View → Hopper Mode: keeps this mode's open files, closes them, and opens the other mode's.</summary>
    private async void OnHopperMode(object? sender, RoutedEventArgs e) => await SetHopperMode(!hopperMode);

    internal async Task SetHopperMode(bool on)
    {
        if (on == hopperMode)
        {
            HopperModeMenu.IsChecked = hopperMode;
            return;
        }
        if (!await MayCloseAsync())
        {
            HopperModeMenu.IsChecked = hopperMode;
            return;
        }
        StopSession();
        RememberOpenFiles();
        foreach (var doc in documents.ToList()) RemoveDocument(doc);
        hopperMode = on;
        Settings.HopperMode = on;
        ApplyMode();
        OpenModeFiles(Array.Empty<string>());
        messages.Clear();
        ReportReady();
        UpdateView();
    }

    private void OnHelpHopper(object? sender, RoutedEventArgs e) => OpenDoc("Hopper.md");

    // ---- The host: title, closing ----

    /// <summary>The title for the window or the browser tab.</summary>
    public string Title { get; private set; } = "Hopper 6502 IDE";

    /// <summary>The title changed.</summary>
    public event Action<string>? TitleChanged;

    /// <summary>File → Exit: the host closes (Windows).</summary>
    public event Action? ExitRequested;

    private void SetTitle(string title)
    {
        if (title == Title) return;
        Title = title;
        TitleChanged?.Invoke(title);
    }

    /// <summary>True when an open file has edits not saved.</summary>
    public bool HasChanges => documents.Any(d => d.Changed);

    /// <summary>Asks about each file with unsaved edits; true when the view may close.</summary>
    public async Task<bool> MayCloseAsync()
    {
        foreach (var doc in documents.Where(d => d.Changed).ToList())
        {
            Tabs.SelectedItem = doc.Tab;
            if (!await MayDiscard(doc)) return false;
        }
        return true;
    }

    /// <summary>The host is closing: stops the board and the real board's port, keeps the settings.</summary>
    public void Shutdown()
    {
        StopSession();
        RealBoard.Shut();
        timer.Stop();
        foreach (var d in documents) d.Watcher?.Dispose();
        var settings = Settings;
        settings.BottomHeight = LeftGrid.RowDefinitions[2].ActualHeight > 0 ? LeftGrid.RowDefinitions[2].ActualHeight : settings.BottomHeight;
        RememberOpenFiles();
        SavedSettings.Save();
    }

    /// <summary>Keeps which files are open in the settings (the browser keeps them as it goes: a tab just closes).</summary>
    internal void RememberOpenFiles()
    {
        var open = documents.Where(d => d.Path != null).Select(d => d.Path!).ToList();
        if (hopperMode)
        {
            Settings.HopperOpenFiles = open;
            Settings.HopperActiveFile = ActiveDocument?.Path;
        }
        else
        {
            Settings.OpenFiles = open;
            Settings.ActiveFile = ActiveDocument?.Path;
        }
    }

    /// <summary>The clipboard of the window or page the view is in.</summary>
    private Avalonia.Input.Platform.IClipboard? Clipboard => TopLevel.GetTopLevel(this)?.Clipboard;

    private TopLevel Top => TopLevel.GetTopLevel(this) ?? throw new InvalidOperationException("The view is not shown");

    // ---- Keys ----

    /// <summary>
    /// The menu shortcuts, Visual Studio's: F7 build; F5 start debugging or continue, Ctrl+F5 start
    /// without debugging, Shift+F5 stop, Ctrl+Shift+F5 restart, Ctrl+Alt+Break break all; F11 step
    /// into, F10 step over, Shift+F11 step out, Ctrl+F10 run to cursor, F9 toggle breakpoint, F12
    /// go to definition (a right-click too), Ctrl+Backspace back a place, Ctrl+Tab the last place;
    /// and the File and Edit menus' own. Caught before the editor sees them.
    /// While the console has the keyboard and the board is running, every key but Shift+F5,
    /// Ctrl+Shift+F5 and Break All goes to the board.
    /// </summary>
    // The command keys are taken at the window (TopLevel), not the view, so they work even when
    // nothing in the window has the focus (after a click on a tab's header or a panel's background).
    private TopLevel? keyHost;

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        keyHost = TopLevel.GetTopLevel(this);
        keyHost?.AddHandler(KeyDownEvent, OnWindowKeyDown, RoutingStrategies.Tunnel);
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        keyHost?.RemoveHandler(KeyDownEvent, OnWindowKeyDown);
        keyHost = null;
        base.OnDetachedFromVisualTree(e);
    }

    /// <summary>
    /// A key pressed in one of the IDE's other windows (Board Files, Memory, Quick Reference,
    /// the Real Board's buttons): the function keys (F7 builds the active tab, F5 runs it, ...)
    /// and Ctrl+S, Ctrl+Shift+S, Ctrl+N, Ctrl+O work there as in the main window. Other keys
    /// (typing, Ctrl+Back, Ctrl+H in a text box) stay with that window, and the Real Board's
    /// console and the Screen window keep every key.
    /// </summary>
    public void OnOtherWindowKeyDown(object? sender, KeyEventArgs e)
    {
        bool command = e.Key is >= Key.F1 and <= Key.F12 or Key.Pause or Key.Cancel
            || (e.KeyModifiers & KeyModifiers.Control) != 0 && e.Key is Key.S or Key.N or Key.O;
        if (command && e.Source is not ScreenView) OnWindowKeyDown(sender, e);
    }

    private void OnWindowKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Handled) return;
        var m = e.KeyModifiers;
        const KeyModifiers None = KeyModifiers.None, Ctrl = KeyModifiers.Control, Shift = KeyModifiers.Shift, Alt = KeyModifiers.Alt;
        if (e.Source is TerminalView view && view != Terminal || e.Source is ScreenView) return;   // the real board's console, the v3 board's keyboard: every key goes to the board
        bool toBoard = Terminal.IsFocused && session != null && session.Running;
        if (toBoard)
        {
            switch (e.Key)
            {
                case Key.F5 when m == Shift: OnStop(sender, e); break;
                case Key.F5 when m == (Ctrl | Shift): OnRestart(sender, e); break;
                case Key.Pause or Key.Cancel when m == (Ctrl | Alt): OnBreakAll(sender, e); break;
                default: return;
            }
            e.Handled = true;
            return;
        }
        switch (e.Key)
        {
            case Key.F7 when m == None: OnBuild(sender, e); break;
            case Key.F5 when m == None: OnStartDebugging(sender, e); break;
            case Key.F5 when m == Ctrl: OnStartWithoutDebugging(sender, e); break;
            case Key.F5 when m == Shift: OnStop(sender, e); break;
            case Key.F5 when m == (Ctrl | Shift): OnRestart(sender, e); break;
            case Key.Pause or Key.Cancel when m == (Ctrl | Alt): OnBreakAll(sender, e); break;
            case Key.F11 when m == None: OnStepInto(sender, e); break;
            case Key.F11 when m == Shift: OnStepOut(sender, e); break;
            case Key.F10 when m == None: OnStepOver(sender, e); break;
            case Key.F10 when m == Ctrl: OnRunToCursor(sender, e); break;
            case Key.F9 when m == None: OnToggleBreakpoint(sender, e); break;
            case Key.F9 when m == (Ctrl | Shift): OnDeleteAllBreakpoints(sender, e); break;
            case Key.F12 when m == None: OnGoToDefinition(sender, e); break;
            case Key.Back when m == Ctrl && !Terminal.IsFocused: OnGoBack(sender, e); break;
            case Key.Tab when m == Ctrl && !Terminal.IsFocused: OnSwapPlace(sender, e); break;
            case Key.F1 when m == None && hopperMode: OnHelpHopper(sender, e); break;
            case Key.F1 when m == None: OnQuickReference(sender, e); break;
            case Key.N when m == Ctrl: OnNew(sender, e); break;
            case Key.O when m == Ctrl: OnOpen(sender, e); break;
            case Key.S when m == Ctrl: OnSave(sender, e); break;
            case Key.S when m == (Ctrl | Shift): OnSaveAs(sender, e); break;
            case Key.R when m == Ctrl: OnReload(sender, e); break;
            case Key.F4 when m == Ctrl: OnCloseTab(sender, e); break;
            case Key.G when m == Ctrl: OnGoToLine(sender, e); break;
            case Key.L when m == Ctrl && !Terminal.IsFocused: OnListing(sender, e); break;
            case Key.H when m == Ctrl && !Terminal.IsFocused: OnReplace(sender, e); break;
            default: return;
        }
        e.Handled = true;
    }

    // ---- View and Help menus ----

    private void OnExit(object? sender, RoutedEventArgs e) => ExitRequested?.Invoke();

    private void OnDarkMode(object? sender, RoutedEventArgs e) => SetDarkMode(DarkModeMenu.IsChecked);

    /// <summary>View → Dark Mode.</summary>
    internal void SetDarkMode(bool dark)
    {
        Settings.DarkMode = dark;
        DarkModeMenu.IsChecked = dark;
        if (Application.Current != null)
            Application.Current.RequestedThemeVariant = Settings.DarkMode ? ThemeVariant.Dark : ThemeVariant.Light;
        foreach (var doc in documents) ApplyColours(doc);
    }

    private async void OnAbout(object? sender, RoutedEventArgs e) =>
        await Platform.Windows.ShowDialogAsync(new SplashView { IsAbout = true });

    private ScreenView? screenWindow;

    private void OnScreen(object? sender, RoutedEventArgs e) => OpenScreen();

    /// <summary>View → Screen: opens (or brings forward) the video card's screen.</summary>
    internal ScreenView OpenScreen()
    {
        if (screenWindow == null)
        {
            screenWindow = new ScreenView(() => session);
            screenWindow.Closed += () => screenWindow = null;
            Platform.Windows.Show(screenWindow);
        }
        else
        {
            screenWindow.Activate();
        }
        return screenWindow;
    }

    private PinsView? pinsWindow;

    private void OnPins(object? sender, RoutedEventArgs e) => OpenPins();

    /// <summary>View → Pins: opens (or brings forward) the GPIO card's lines.</summary>
    internal PinsView OpenPins()
    {
        if (pinsWindow == null)
        {
            pinsWindow = new PinsView(() => session);
            pinsWindow.Closed += () => pinsWindow = null;
            Platform.Windows.Show(pinsWindow);
        }
        else
        {
            pinsWindow.Activate();
        }
        return pinsWindow;
    }

    private QuickReferenceView? quickReference;

    /// <summary>Help → Quick Reference (F1): opens it at the word under the editor's caret, if there is an entry for it.</summary>
    private void OnQuickReference(object? sender, RoutedEventArgs e)
    {
        string word = "";
        if (ActiveEditor is { } editor)
        {
            var line = editor.Document.GetLineByNumber(editor.TextArea.Caret.Line);
            word = DefinitionFinder.WordAt(editor.Document.GetText(line), editor.TextArea.Caret.Column - 1);
        }
        OpenQuickReference(word);
    }

    /// <summary>Opens (or brings forward) the Quick Reference, at a word's entry if it has one.</summary>
    internal QuickReferenceView? OpenQuickReference(string word)
    {
        if (quickReference == null)
        {
            var pages = new List<(string, string)>();
            foreach (string name in QuickReference.Pages)
            {
                string? path = FindDoc(name);
                if (path != null) pages.Add((name, HostFiles.Current.ReadText(path)));
            }
            if (pages.Count == 0)
            {
                Report("The Quick Reference pages (Docs/Assembler.md, API.md, Shell.md) were not found above the IDE's folder.", MessageLevel.Warning);
                return null;
            }
            quickReference = new QuickReferenceView(pages);
            quickReference.Closed += () => quickReference = null;
            Platform.Windows.Show(quickReference);
        }
        else
        {
            quickReference.Activate();
        }
        if (word.Length > 0) quickReference.Find(word);
        return quickReference;
    }

    private static string? FindDoc(string name)
    {
        for (var dir = new DirectoryInfo(HostFiles.Current.AppFolder); dir != null; dir = dir.Parent)
        {
            string path = Path.Combine(dir.FullName, "Docs", name);
            if (HostFiles.Current.FileExists(path)) return path;
        }
        return null;
    }

    private void OnHelpIde(object? sender, RoutedEventArgs e) => OpenDoc("IDE.md");
    private void OnHelpAssembler(object? sender, RoutedEventArgs e) => OpenDoc("Assembler.md");
    private void OnHelpApi(object? sender, RoutedEventArgs e) => OpenDoc("API.md");

    /// <summary>Opens a page of the repository's Docs folder (Windows: in the program Windows has for it).</summary>
    private async void OpenDoc(string name)
    {
        if (await Platform.OpenDocumentAsync(Top, name) is { } problem) Report(problem);
    }

    private void OnOpenSettingsFolder(object? sender, RoutedEventArgs e) => Platform.OpenSettingsFolder();

    // ---- Messages ----

    /// <summary>Adds a line to Messages.</summary>
    public void Report(string text, MessageLevel level = MessageLevel.Info) => Report(new MessageItem(text, level: level));

    private void Report(MessageItem item)
    {
        messages.Add(item);
        if (item.Level != MessageLevel.Info) ShowMessagesTab();
        while (messages.Count > 2000) messages.RemoveAt(0);
        ShowMessages();
    }

    /// <summary>
    /// Memory takes the width its dump needs and Call Stack the rest; in a narrow window Memory
    /// gives way (and scrolls) so Call Stack keeps its least width.
    /// </summary>
    private void OnMachineSizeChanged(object? sender, SizeChangedEventArgs e)
    {
        // Locals and Memory share what Registers and Call Stack leave, Memory at most half of it
        double room = e.NewSize.Width - Math.Max(RegistersGroup.Bounds.Width, 170) - 24 - CallStackGroup.Width - LocalsGroup.MinWidth;
        MemoryGroup.MaxWidth = Math.Max(MemoryGroup.MinWidth, Math.Min(room, (room + LocalsGroup.MinWidth) / 2));
    }

    /// <summary>Brings the Messages tab forward (a build, an error or a warning).</summary>
    private void ShowMessagesTab() => BottomTabs.SelectedItem = MessagesTab;

    /// <summary>Brings the Machine tab forward (registers, call stack, memory: the debugger has stopped).</summary>
    private void ShowMachineTab() => BottomTabs.SelectedItem = MachineTab;

    private void ShowMessages()
    {
        MessagesList.ItemsSource = null;
        MessagesList.ItemsSource = messages.ToList();
        if (messages.Count > 0) MessagesList.ScrollIntoView(messages.Count - 1);
    }

    private void OnMessageDoubleTapped(object? sender, TappedEventArgs e)
    {
        if (MessagesList.SelectedItems is { Count: > 0 } items && items[^1] is MessageItem { Path: { Length: > 0 } path } m)
            GoTo(path, Math.Max(1, m.Line), Math.Max(1, m.Column), markError: m.Level == MessageLevel.Error);
    }

    private void OnCopyMessages(object? sender, RoutedEventArgs e) => CopyMessages(selectedOnly: true);
    private void OnCopyAllMessages(object? sender, RoutedEventArgs e) => CopyMessages(selectedOnly: false);

    private void OnClearMessages(object? sender, RoutedEventArgs e)
    {
        messages.Clear();
        ShowMessages();
    }

    private void OnMessagesKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Key == Key.C && e.KeyModifiers == KeyModifiers.Control)
        {
            CopyMessages(selectedOnly: true);
            e.Handled = true;
        }
        else if (e.Key == Key.Enter)
        {
            OnMessageDoubleTapped(sender, null!);
            e.Handled = true;
        }
    }

    private async void CopyMessages(bool selectedOnly)
    {
        var chosen = selectedOnly && MessagesList.SelectedItems is { Count: > 0 } items
            ? items.OfType<MessageItem>() : messages;
        string text = string.Join(Environment.NewLine, chosen.Select(m => m.Text));
        if (Clipboard != null && text.Length > 0) await Clipboard.SetTextAsync(text);
    }

    // ---- The timer ----

    /// <summary>
    /// Every 30 ms (15 ms in the browser, where the tick also runs the board): files changed on disk are reloaded, the board's serial output goes
    /// to the console (and to an applet upload in progress), a stop of the board is noticed, and
    /// the panes are refreshed.
    /// </summary>
    private void OnTick(object? sender, EventArgs e)
    {
        foreach (var doc in documents.ToList())
        {
            if (!doc.ReloadPending) continue;
            doc.ReloadPending = false;
            ReloadFromDisk(doc);
        }
        session?.Advance(EmulatorBudget);       // the browser: the board runs here, between frames
        PumpSound();
        PumpSession();
        Terminal.Refresh();
    }

    /// <summary>
    /// The longest the timer's tick runs the board where it has no thread of its own (the browser),
    /// so the page still draws and takes keys between ticks. Measured in headless Chromium: 12 ms
    /// gave the board 9 MHz flat out, 40 ms 12 MHz (drawing the page takes the rest of the time).
    /// </summary>
    private static readonly TimeSpan EmulatorBudget = TimeSpan.FromMilliseconds(40);

    /// <summary>One tick of the timer, for tests.</summary>
    internal void Tick() => OnTick(null, EventArgs.Empty);

    /// <summary>The open documents' paths, for tests.</summary>
    internal IReadOnlyList<string?> OpenPaths => documents.Select(d => d.Path).ToList();

    /// <summary>Opens a file and makes it active, for tests.</summary>
    internal void OpenForTest(string path) => OpenFile(path);

    /// <summary>Toggles a breakpoint on a line of an open file, for tests.</summary>
    internal void ToggleBreakpointForTest(string path, int line)
    {
        if (FindDocument(path) is { } doc) ToggleBreakpoint(doc, line);
    }

    /// <summary>View → Listing, for tests.</summary>
    internal void ListingForTest() => OnListing(this, new RoutedEventArgs());

    internal TabItem? ListingTabForTest => listingTab;

    /// <summary>The board's description in the status bar, for tests.</summary>
    internal string BoardDescription => BoardText.Text ?? "";

    /// <summary>The board named in the status bar, for tests.</summary>
    internal string BoardModelDescription => BoardModelText.Text ?? "";

    /// <summary>The console's heading (with the serial line's speed), for tests.</summary>
    internal string ConsoleHeading => ConsoleGroup.Header as string ?? "";

    internal bool MemoryPaneEnabled => MemoryGroup.IsEnabled;

    /// <summary>The bottom tab in front: "Messages" or "Machine".</summary>
    internal string BottomTab => (BottomTabs.SelectedItem as TabItem)?.Header as string ?? "";

    internal bool StartEnabled => StartMenu.IsEnabled && StartFreeMenu.IsEnabled;

    /// <summary>The line marked as where the program stopped, for tests.</summary>
    internal LineKey? CurrentLine => currentLine;

    /// <summary>The Registers pane's text, for tests.</summary>
    internal string RegistersTextForTest => RegistersText.Text ?? "";

    /// <summary>The Memory pane's text, for tests.</summary>
    internal string MemoryTextForTest => MemoryText.Text ?? "";

    /// <summary>The Real Board Console, for tests.</summary>
    internal RealBoardPanel RealBoardForTest => RealBoard;

    /// <summary>Starts a step as F10/F11/Shift+F11 do, for tests.</summary>
    internal void StepForTest(StepKind kind) => BeginStep(kind);

    /// <summary>Debug → Run To Cursor with the caret on a line of the active document, for tests.</summary>
    internal void RunToCursorForTest(int line)
    {
        if (ActiveDocument is not { } doc) return;
        doc.Editor.TextArea.Caret.Line = line;
        OnRunToCursor(this, new RoutedEventArgs());
    }

    /// <summary>The status bar's text.</summary>
    internal string StatusLine => StatusText.Text ?? "";

    /// <summary>The Call Stack pane's lines, innermost first.</summary>
    internal List<string> CallStackTexts => (CallStackList.ItemsSource as IEnumerable<StackItem>)?.Select(i => i.Text).ToList() ?? new List<string>();

    /// <summary>F5 as the debugger takes it, for tests.</summary>
    internal void ContinueForTest() => OnStartDebugging(this, new RoutedEventArgs());

    /// <summary>Debug → Stop Debugging (Shift+F5), for tests.</summary>
    internal void StopForTest() => OnStop(this, new RoutedEventArgs());

    /// <summary>Puts the window's state into its title, menus and status bar.</summary>
    private void UpdateView()
    {
        var doc = ActiveDocument;
        SetTitle(TitleFor(doc));
        foreach (var d in documents) d.HeaderText.Text = d.FileName + (d.Changed ? " *" : "");
        UpdateDebugMenus();
        UpdateCaret();
    }

    private void UpdateCaret()
    {
        var doc = ActiveDocument;
        CaretText.Text = doc == null ? "" : $"Ln {doc.Editor.TextArea.Caret.Line}, Col {doc.Editor.TextArea.Caret.Column}";
    }

    private void SetStatus(string text) => StatusText.Text = text;
}
