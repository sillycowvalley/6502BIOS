using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Styling;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// The IDE's window: the sources in tabs, the board's console, Messages and the debugger's
/// panes, under a menu bar with Visual Studio's keys. This part holds the set-up, the menus and
/// the keys; MainWindow.Files.cs the files and editors; MainWindow.Debug.cs building, running and
/// debugging.
/// </summary>
public partial class MainWindow : Window
{
    private readonly DispatcherTimer timer;
    private readonly WindowLayout layout;
    private readonly List<MessageItem> messages = new();
    private bool closeConfirmed;

    private AppSettings Settings => SavedSettings.Current;

    private bool Dark => Application.Current?.ActualThemeVariant == ThemeVariant.Dark;

    public MainWindow() : this(Array.Empty<string>()) { }

    /// <summary>Opens the files given (or those open last time).</summary>
    public MainWindow(IReadOnlyList<string> startFiles)
    {
        InitializeComponent();
        AddHandler(KeyDownEvent, OnWindowKeyDown, RoutingStrategies.Tunnel);
        var settings = Settings;
        layout = new WindowLayout(this, settings.MainWindow);

        if (settings.BottomHeight is double bottom && double.IsFinite(bottom) && bottom >= 140)
            MainGrid.RowDefinitions[2].Height = new GridLength(bottom);

        DarkModeMenu.IsChecked = settings.DarkMode;
        SaveHexMenu.IsChecked = settings.SaveHex;
        SaveBinMenu.IsChecked = settings.SaveBin;
        SaveLstMenu.IsChecked = settings.SaveLst;
        FullSpeedMenu.IsChecked = settings.FullSpeed;
        RomModeMenu.IsChecked = settings.RunMode == RunMode.RomProgram;
        AppletModeMenu.IsChecked = settings.RunMode == RunMode.BiosApplet;
        ShowBoardChoice();

        Tabs.SelectionChanged += (_, _) => OnActiveDocumentChanged();
        Terminal.Send += OnTerminalSend;
        Terminal.CopyRequested += () => OnConsoleCopy(this, new RoutedEventArgs());
        Terminal.PasteRequested += () => OnConsolePaste(this, new RoutedEventArgs());
        Terminal.Model.Reply += text => session?.Send(text);

        Closing += OnClosing;

        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(30), DispatcherPriority.Background, OnTick);
        timer.Start();

        var files = startFiles.Where(File.Exists).ToList();
        if (files.Count == 0) files = settings.OpenFiles.Where(File.Exists).ToList();
        foreach (string file in files) OpenFile(file, activate: false);
        string? active = startFiles.FirstOrDefault(File.Exists) ?? settings.ActiveFile;
        var activeDoc = documents.FirstOrDefault(d => SamePath(d.Path, active)) ?? documents.FirstOrDefault();
        if (activeDoc != null) Tabs.SelectedItem = activeDoc.Tab;
        if (documents.Count == 0) NewDocument();

        RebuildRecentMenu();
        Report(documents.Any(d => d.Path != null)
            ? "Ready. F7 builds, F5 runs with the debugger, Ctrl+F5 without."
            : "Open a Hopper Assembly program (File → Open) to start. F7 builds, F5 runs it with the debugger.");
        UpdateView();
    }

    // ---- Closing ----

    private void OnClosing(object? sender, WindowClosingEventArgs e)
    {
        if (!closeConfirmed && documents.Any(d => d.Changed))
        {
            e.Cancel = true;
            CloseAfterAsking();
            return;
        }
        StopSession();
        RealBoard.Shut();
        timer.Stop();
        foreach (var d in documents) d.Watcher?.Dispose();
        var settings = Settings;
        settings.MainWindow = layout.Placement;
        settings.BottomHeight = MainGrid.RowDefinitions[2].ActualHeight > 0 ? MainGrid.RowDefinitions[2].ActualHeight : settings.BottomHeight;
        settings.OpenFiles = documents.Where(d => d.Path != null).Select(d => d.Path!).ToList();
        settings.ActiveFile = ActiveDocument?.Path;
        SavedSettings.Save();
    }

    private async void CloseAfterAsking()
    {
        foreach (var doc in documents.Where(d => d.Changed).ToList())
        {
            Tabs.SelectedItem = doc.Tab;
            if (!await MayDiscard(doc)) return;
        }
        closeConfirmed = true;
        Close();
    }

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
    private void OnWindowKeyDown(object? sender, KeyEventArgs e)
    {
        var m = e.KeyModifiers;
        const KeyModifiers None = KeyModifiers.None, Ctrl = KeyModifiers.Control, Shift = KeyModifiers.Shift, Alt = KeyModifiers.Alt;
        if (e.Source is TerminalView view && view != Terminal) return;   // the real board's console: every key goes to the board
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

    private void OnExit(object? sender, RoutedEventArgs e) => Close();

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

    private void OnAbout(object? sender, RoutedEventArgs e) =>
        new SplashWindow { IsAbout = true, WindowStartupLocation = WindowStartupLocation.CenterOwner }.ShowDialog(this);

    private QuickReferenceWindow? quickReference;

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
    internal QuickReferenceWindow? OpenQuickReference(string word)
    {
        if (quickReference == null)
        {
            var pages = new List<(string, string)>();
            foreach (string name in QuickReference.Pages)
            {
                string? path = FindDoc(name);
                if (path != null) pages.Add((name, File.ReadAllText(path)));
            }
            if (pages.Count == 0)
            {
                Report("The Quick Reference pages (Docs/Assembler.md, API.md, Shell.md) were not found above the IDE's folder.", MessageLevel.Warning);
                return null;
            }
            quickReference = new QuickReferenceWindow(pages);
            quickReference.Closed += (_, _) => quickReference = null;
            quickReference.Show(this);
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
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir != null; dir = dir.Parent)
        {
            string path = Path.Combine(dir.FullName, "Docs", name);
            if (File.Exists(path)) return path;
        }
        return null;
    }

    private void OnHelpIde(object? sender, RoutedEventArgs e) => OpenDoc("IDE.md");
    private void OnHelpAssembler(object? sender, RoutedEventArgs e) => OpenDoc("Assembler.md");
    private void OnHelpApi(object? sender, RoutedEventArgs e) => OpenDoc("API.md");

    /// <summary>Opens a page of the repository's Docs folder in the program Windows has for it.</summary>
    private void OpenDoc(string name)
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null && !File.Exists(Path.Combine(dir.FullName, "Docs", name))) dir = dir.Parent;
        if (dir == null)
        {
            Report($"Docs/{name} was not found above the IDE's folder.");
            return;
        }
        Shell(Path.Combine(dir.FullName, "Docs", name));
    }

    private void OnOpenSettingsFolder(object? sender, RoutedEventArgs e)
    {
        Directory.CreateDirectory(AppSettings.Folder);
        Shell(AppSettings.Folder);
    }

    private void Shell(string target)
    {
        try
        {
            Process.Start(new ProcessStartInfo(target) { UseShellExecute = true });
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            Report($"Could not open {target}: {ex.Message}");
        }
    }

    // ---- Messages ----

    /// <summary>Adds a line to Messages.</summary>
    public void Report(string text, MessageLevel level = MessageLevel.Info) => Report(new MessageItem(text, level: level));

    private void Report(MessageItem item)
    {
        messages.Add(item);
        while (messages.Count > 2000) messages.RemoveAt(0);
        ShowMessages();
    }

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
    /// Thirty times a second: files changed on disk are reloaded, the board's serial output goes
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
        PumpSession();
        Terminal.Refresh();
    }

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

    internal bool StartEnabled => StartMenu.IsEnabled && StartFreeMenu.IsEnabled;

    /// <summary>The line marked as where the program stopped, for tests.</summary>
    internal LineKey? CurrentLine => currentLine;

    /// <summary>Starts a step as F10/F11/Shift+F11 do, for tests.</summary>
    internal void StepForTest(StepKind kind) => BeginStep(kind);

    /// <summary>F5 as the debugger takes it, for tests.</summary>
    internal void ContinueForTest() => OnStartDebugging(this, new RoutedEventArgs());

    /// <summary>Puts the window's state into its title, menus and status bar.</summary>
    private void UpdateView()
    {
        var doc = ActiveDocument;
        Title = TitleFor(doc);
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
