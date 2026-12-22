using System.Globalization;
using System.Text;
using Avalonia.Controls;
using Avalonia.Interactivity;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>Building, the emulated board, the debugger and its panes, and the console.</summary>
public partial class MainView
{
    /// <summary>
    /// Where debugging stands, as in Visual Studio: not started; running under the debugger;
    /// running without it; paused (at a breakpoint, a step or Break All).
    /// </summary>
    internal enum DebugMode { Design, Debugging, RunningFree, Paused }

    internal DebugMode Mode { get; private set; } = DebugMode.Design;

    private EmulatorSession? session;
    private string? copyDescription;
    private DebugMap? debugMap;
    private AppletUploader? uploader;
    private AssemblyResult? lastBuild;
    private Hopper6502.Hopper.Compiler.HopperResult? lastHopper;
    private HopperRemote? hopperRemote;
    private int seenHopperStops;
    private int hopperFrame;                         // the call stack's frame the Locals pane shows
    private readonly List<string> watches = new();   // the Locals pane's watches: NAME or NAME[i]
    private LineKey? pendingHopperRunTo;
    private string? lastProgram;
    private int seenStops;
    private long lastPaneRefresh;
    private RomImage? biosCache;
    private DateTime biosCacheTime;
    private string? biosCachePath;
    private string? biosCacheDefines;
    private LineKey? currentLine;
    private ushort memoryAddress = 0x0B00;

    /// <summary>The board's session, for tests.</summary>
    internal EmulatorSession? Session => session;

    /// <summary>The last build, for tests.</summary>
    internal AssemblyResult? LastBuild => lastBuild;

    /// <summary>The last Hopper program built (F7 on a .hs), or null.</summary>
    internal Hopper6502.Hopper.Compiler.HopperResult? LastHopperBuild => lastHopper;

    /// <summary>The Hopper program's debugger (the program on hvmd), or null.</summary>
    internal HopperRemote? HopperDebug => hopperRemote;

    /// <summary>The console's screen.</summary>
    internal TerminalModel Console => Terminal.Model;

    /// <summary>The applet upload under way, if any.</summary>
    internal AppletUploader? Uploader => uploader;

    internal IReadOnlyList<MessageItem> Messages => messages;

    // ---- Building ----

    private void OnBuild(object? sender, RoutedEventArgs e) => Build();

    private void OnBuildOutputs(object? sender, RoutedEventArgs e)
    {
        Settings.SaveHex = SaveHexMenu.IsChecked;
        Settings.SaveBin = SaveBinMenu.IsChecked;
        Settings.SaveLst = SaveLstMenu.IsChecked;
    }

    // ---- The listing ----

    private TabItem? listingTab;
    private AvaloniaEdit.TextEditor? listingEditor;
    private TextBlock listingName = new();

    private void OnListing(object? sender, RoutedEventArgs e)
    {
        if (lastBuild == null && Build() == null) return;
        ShowListing(activate: true);
    }

    /// <summary>Puts the last build's listing in its tab (made if need be), keeping the scroll position.</summary>
    private void ShowListing(bool activate)
    {
        if (lastBuild == null) return;
        if (listingTab == null)
        {
            listingEditor = new AvaloniaEdit.TextEditor
            {
                IsReadOnly = true,
                ShowLineNumbers = false,
                FontFamily = Fonts.Code,
                FontSize = 13,
                HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto,
                VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto,
            };
            listingEditor.Bind(AvaloniaEdit.TextEditor.BackgroundProperty, listingEditor.GetResourceObservable("Win7ViewBack"));
            listingEditor.Bind(AvaloniaEdit.TextEditor.ForegroundProperty, listingEditor.GetResourceObservable("Win7Text"));
            // after the double-click has finished selecting its word, so the listing leaves with it
            listingEditor.TextArea.TextView.DoubleTapped += (_, _) =>
                Avalonia.Threading.Dispatcher.UIThread.Post(() => GoToListingSource(), Avalonia.Threading.DispatcherPriority.Background);
            KeepSelectionWhileHidden(listingEditor);
            listingName = new TextBlock { VerticalAlignment = Avalonia.Layout.VerticalAlignment.Center };
            listingTab = new TabItem { Header = TabHeader(listingName, CloseListing), Content = new Border { Classes = { "view" }, Child = listingEditor } };
            listingTab.PointerPressed += (_, e) =>
            {
                if (e.GetCurrentPoint(listingTab).Properties.IsMiddleButtonPressed) CloseListing();
            };
            ToolTip.SetTip(listingTab, "The last build's listing (read only). Double-click a line to go to its source.");
            Tabs.Items.Add(listingTab);
        }
        string name = Path.GetFileNameWithoutExtension(lastProgram ?? "program");
        listingName.Text = $"{name}.lst";
        double scroll = listingEditor!.TextArea.TextView.VerticalOffset;
        listingEditor.Text = lastBuild.ToListing();
        listingEditor.ScrollToVerticalOffset(scroll);
        if (activate) Tabs.SelectedItem = listingTab;
    }

    private void CloseListing()
    {
        if (listingTab == null) return;
        Tabs.Items.Remove(listingTab);
        listingTab = null;
        listingEditor = null;
        if (Tabs.SelectedItem == null && documents.Count > 0) Tabs.SelectedItem = documents[0].Tab;
    }

    /// <summary>The listing's text, for tests.</summary>
    internal string? ListingText => listingEditor?.Text;

    /// <summary>Double-click in the listing: the source line of the address at the start of the line.</summary>
    internal void GoToListingSource(int? lineNumber = null)
    {
        if (listingEditor == null || lastBuild == null) return;
        int number = lineNumber ?? listingEditor.TextArea.Caret.Line;
        string line = listingEditor.Document.GetText(listingEditor.Document.GetLineByNumber(number));
        if (BuildService.ListingAddress(line) is not ushort address) return;
        var source = lastBuild.LineAt(address);
        if (source != null) GoTo(source.Path, source.Line, 1);
        else SetStatus($"0x{address:X4} is data, not code from a source line.");
    }

    /// <summary>
    /// Assembles the program (the active file if it is one, else the active unit's program),
    /// with the editors' unsaved text; lists errors and warnings in Messages; writes the .hex and
    /// .bin chosen in the Build menu. Returns the result, or null when there was nothing to build
    /// or it failed.
    /// </summary>
    internal AssemblyResult? Build()
    {
        var doc = ActiveDocument;
        string? program = doc != null ? ProgramFor(doc) : lastProgram;
        foreach (var d in documents) d.Highlighter.ErrorLine = 0;
        messages.Clear();
        ShowMessagesTab();
        if (program == null)
        {
            Report("There is no program to build: open a file whose first word is 'program' (a unit is built through its program).", MessageLevel.Error);
            return null;
        }
        if (doc != null && doc.Path != null && doc.OwnerProgram == null && !SamePath(doc.Path, program)) doc.OwnerProgram = program;
        lastProgram = program;
        if (HopperBuild.IsHopper(program) != hopperMode)
        {
            Report(hopperMode
                ? $"{Path.GetFileName(program)} is not a Hopper program (.hs): Hopper mode builds Hopper. Untick View → Hopper Mode for Hopper Assembly."
                : $"{Path.GetFileName(program)} is a Hopper program: it builds in Hopper mode (View → Hopper Mode).", MessageLevel.Error);
            lastHopper = null;
            return null;
        }
        if (HopperBuild.IsHopper(program))
        {
            BuildHopper(program);
            return null;
        }
        lastHopper = null;
        Report($"Building {Path.GetFileName(program)}…");
        AssemblyResult result;
        try
        {
            result = BuildService.Build(program, TextOf, Settings.BoardDefines);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Build failed: {ex.Message}", MessageLevel.Error);
            return null;
        }
        foreach (var m in result.Messages)
            Report(new MessageItem(m.ToString(), m.Path.Length > 0 ? m.Path : null, m.Line, m.Column,
                m.IsWarning ? MessageLevel.Warning : MessageLevel.Error));
        if (!result.Success)
        {
            Report($"Build failed: {result.Messages.Count(m => !m.IsWarning)} error(s). Double-click an error to go to it.", MessageLevel.Error);
            lastBuild = null;
            if (result.Messages.FirstOrDefault(m => !m.IsWarning) is { Path.Length: > 0 } first)
                GoTo(first.Path, Math.Max(1, first.Line), Math.Max(1, first.Column), markError: true);
            return null;
        }
        lastBuild = result;
        Report(BuildService.Summary(result, program));
        try
        {
            foreach (string written in BuildService.WriteOutputs(result, program, Settings.SaveHex, Settings.SaveBin, Settings.SaveLst))
                Report($"Wrote {written}");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not write the build output: {ex.Message}", MessageLevel.Warning);
        }
        RefreshBreakpointMarks();
        if (listingTab != null) ShowListing(activate: false);
        return result;
    }

    /// <summary>Compiles a Hopper program (a .hs): its messages, and <see cref="LastHopperBuild"/> when it builds.</summary>
    private Hopper6502.Hopper.Compiler.HopperResult? BuildHopper(string program)
    {
        Report($"Building {Path.GetFileName(program)} with the Hopper compiler…");
        lastBuild = null;
        Hopper6502.Hopper.Compiler.HopperResult result;
        try
        {
            result = HopperBuild.Build(program, TextOf);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Build failed: {ex.Message}", MessageLevel.Error);
            lastHopper = null;
            return null;
        }
        foreach (var m in result.Messages)
            Report(new MessageItem(m.ToString(), m.Place?.File, m.Place?.Line ?? 0, m.Place?.Column ?? 0, MessageLevel.Error));
        if (!result.Success)
        {
            Report($"Build failed: {result.Messages.Count} error(s). Double-click an error to go to it.", MessageLevel.Error);
            lastHopper = null;
            if (result.Messages.FirstOrDefault()?.Place is { } place)
                GoTo(place.File, Math.Max(1, place.Line), Math.Max(1, place.Column), markError: true);
            return null;
        }
        lastHopper = result;
        Report(HopperBuild.Summary(result, program));
        RefreshBreakpointMarks();
        return result;
    }

    /// <summary>
    /// Builds a Hopper program and runs it on a fresh v2 board: the BIOS boots from the card,
    /// on which hvm and hvmf (built from the repository) and the program have been written, and
    /// <c>hvm name</c> is typed at its prompt.
    /// </summary>
    private bool StartHopper(string program, bool debugging, bool stopAtEntry = false)
    {
        if (Settings.Board == BoardModel.V3)
        {
            Report("A Hopper program runs on the v2 board (its CompactFlash card): choose Debug → Board → Hopper SBC v2.", MessageLevel.Error);
            return false;
        }
        Build();
        var result = lastHopper;
        if (result == null || !SamePath(lastProgram ?? "", program)) return false;
        bool debug = debugging || stopAtEntry;
        if (debug)
        {
            // the debug build: a LINE before each line's code, for hvmd
            result = HopperBuild.Build(program, TextOf, debug: true);
            if (!result.Success)
            {
                foreach (var m in result.Messages) Report(m.ToString(), MessageLevel.Error);
                return false;
            }
        }
        var bios = LoadBios();
        if (bios == null) return false;
        var vms = HopperBuild.VirtualMachines(TextOf);
        if (vms.Count < 3)
        {
            Report("hvm, hvmf and hvmd (Applets/Hopper/VM) were not found or do not build: a Hopper program needs them.", MessageLevel.Error);
            return false;
        }
        var board = new EmulatorSession(BoardModel.V2, clockHz: Settings.V2ClockHz, fastJumper: Settings.V2FastJumperFitted, ownThread: Platform.EmulatorThread) { RandomRam = true };
        var shell = BoardShell;
        string declared = BuildService.DeclaredName(TextOf(program) ?? "") ?? Path.GetFileNameWithoutExtension(program);
        string name = shell.ProgramName(declared);
        try
        {
            board.LoadRom(bios.Image, bios.Origin);
            board.LoadCard(Settings.CardFile);
            if (board.DiskNeedsFormat) FillBlankCard(board);
            foreach (var (vm, build) in vms) board.WriteCardFile("/bin/" + vm, build.Image, CardWriter.Executable);
            board.WriteCardFile("/" + name, result.Program!.ToBytes(), CardWriter.VMProgram);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or InvalidOperationException)
        {
            board.Dispose();
            Report($"Could not set up the board: {ex.Message}", MessageLevel.Error);
            return false;
        }
        board.Reset();
        session = board;
        BoardText.Text = BoardConfig.DescribeV2();
        ShowBoardChoice();
        seenStops = board.StopCount;
        debugMap = new DebugMap(bios.Build);
        hopperRemote = debug ? new HopperRemote(Hopper6502.Hopper.Compiler.HopperSymbols.Parse(result.Symbols), line => session?.Send(line + "\r")) { StopAtEntry = stopAtEntry } : null;
        seenHopperStops = 0;
        if (hopperRemote != null && pendingHopperRunTo is { } runTo) hopperRemote.RunTo(runTo);
        Terminal.Model.Clear();
        Mode = debugging || stopAtEntry ? DebugMode.Debugging : DebugMode.RunningFree;
        SyncBreakpoints();
        frozenProfile = new List<ProfileRow>();
        if (Profiling) StartProfiler();
        Settings.AppletArguments.TryGetValue(program, out string? arguments);
        uploader = new AppletUploader(debug ? "hvmd" : "hvm", "", arguments: string.IsNullOrWhiteSpace(arguments) ? name : name + " " + arguments.Trim(), shell: shell);
        copyDescription = null;
        board.FullSpeed = true;     // the boot goes at the host's pace; the program then runs at the chosen speed
        bool usesFloat = (result.Program!.Flags & 1) != 0;
        Report($"Booting the BIOS ({Path.GetFileName(bios.Source)}, the {board.BoardName} at {HopperSbcV2.Megahertz(board.ClockHz)} MHz, card {Path.GetFileName(Settings.CardFile)}), " +
               $"with hvm, hvmf and hvmd in /bin and {name} on the card, then " +
               (debug ? $"debugging it on hvmd ({name} is a debug build)…" : $"running hvm {name}{(usesFloat ? " (it goes on to hvmf: the program uses float)" : "")}…"));
        board.Run();
        Terminal.Focus();
        UpdateView();
        return true;
    }

    /// <summary>
    /// A Hopper program on the real board (the Real Board Console, v2): its VM (hvmd to debug it, else
    /// hvm, and hvmf for a float program) to /bin and the program to the card's root, through receive
    /// (sent first with hex), then hvm or hvmd typed. Under the debugger (F5, F10, F11) the board's
    /// hvmd answers the same <see cref="HopperRemote"/> as the emulator's.
    /// </summary>
    private bool StartHopperOnBoard(string program, bool debugging, bool stopAtEntry)
    {
        Build();
        var result = lastHopper;
        if (result == null || !SamePath(lastProgram ?? "", program)) return false;
        bool debug = debugging || stopAtEntry;
        if (debug)
        {
            result = HopperBuild.Build(program, TextOf, debug: true);
            if (!result.Success)
            {
                foreach (var m in result.Messages) Report(m.ToString(), MessageLevel.Error);
                return false;
            }
        }
        var vms = HopperBuild.VirtualMachines(TextOf);
        string? receiverSource = RomImage.FindApplet(Path.Combine("Tools", "receive.asm"));
        var receiver = receiverSource == null ? null : BuildService.Build(receiverSource, TextOf);
        if (vms.Count < 3 || receiver is not { Success: true })
        {
            Report("hvm, hvmf, hvmd (Applets/Hopper/VM) and receive (Applets/Tools) must build to send a Hopper program to the board.", MessageLevel.Error);
            return false;
        }
        string declared = BuildService.DeclaredName(TextOf(program) ?? "") ?? Path.GetFileNameWithoutExtension(program);
        string name = BiosShell.Unix.ProgramName(declared);
        bool usesFloat = (result.Program!.Flags & 1) != 0;
        var files = vms.Where(v => debug ? v.Name == "hvmd" : v.Name == "hvm" || (usesFloat && v.Name == "hvmf"))
            .Select(v => new PackedFile("/bin/" + v.Name, CardWriter.Executable, v.Result.Image)).ToList();
        files.Add(new PackedFile("/" + name, CardWriter.VMProgram, result.Program.ToBytes()));
        Settings.AppletArguments.TryGetValue(program, out string? arguments);
        string command = (debug ? "hvmd /" : "hvm /") + name + (string.IsNullOrWhiteSpace(arguments) ? "" : " " + arguments.Trim());
        var symbols = debug ? Hopper6502.Hopper.Compiler.HopperSymbols.Parse(result.Symbols) : null;
        HopperRemote? made = null;
        string? why = RealBoard.RunHopper(files, receiver.ToIntelHex(), command,
            symbols == null ? null : send => made = new HopperRemote(symbols, send) { StopAtEntry = stopAtEntry });
        if (why != null)
        {
            Report(why, MessageLevel.Error);
            return false;
        }
        hopperRemote = made;
        seenHopperStops = 0;
        if (hopperRemote != null && pendingHopperRunTo is { } runTo) hopperRemote.RunTo(runTo);
        SyncBreakpoints();
        Mode = debug ? DebugMode.Debugging : DebugMode.Design;      // run without debugging: the board has it, nothing to follow
        Report($"Sending {string.Join(", ", files.Select(f => f.Path))} to the board through receive, then {command}" +
               (debug ? $" ({name} is a debug build)…" : "…"));
        UpdateView();
        return true;
    }

    /// <summary>The real board said something while the IDE runs a Hopper program on it: a stop, or its end.</summary>
    private void OnBoardHopperProgress()
    {
        if (hopperRemote == null || RealBoard.Remote != hopperRemote) return;
        if (hopperRemote.StopCount != seenHopperStops)
        {
            seenHopperStops = hopperRemote.StopCount;
            if (hopperRemote.Stopped && Mode == DebugMode.Debugging) OnHopperStopped(hopperRemote);
        }
        if (hopperRemote.Ended)
        {
            Report("The Hopper program has ended on the board.");
            RealBoard.EndHopper();
            hopperRemote = null;
            Mode = DebugMode.Design;
            SetCurrentLine(null);
            UpdatePanes();
            UpdateView();
        }
    }

    // ---- Starting and stopping ----

    private void OnStartDebugging(object? sender, RoutedEventArgs e)
    {
        if (Mode == DebugMode.Paused && (session != null || HopperStopped))
        {
            Continue();
            return;
        }
        if (Mode == DebugMode.Design) Start(debugging: true);
    }

    private void OnStartWithoutDebugging(object? sender, RoutedEventArgs e)
    {
        if (Mode != DebugMode.Design) StopSession();
        Start(debugging: false);
    }

    private void OnStop(object? sender, RoutedEventArgs e)
    {
        if (session == null && hopperRemote == null) return;      // (a Hopper program on the real board: hvmd is told to end it)
        StopSession();
        Report("Stopped.");
    }

    private void OnRestart(object? sender, RoutedEventArgs e)
    {
        bool debugging = Mode != DebugMode.RunningFree;
        StopSession();
        Start(debugging);
    }

    private void OnBreakAll(object? sender, RoutedEventArgs e)
    {
        if (hopperRemote is { Active: true, Stopped: false })
        {
            hopperRemote.Break();                         // hvmd stops at the program's next line
            return;
        }
        if (session == null || !session.Running) return;
        session.BreakAll();
    }

    /// <summary>
    /// Builds and starts the program on a fresh board: a ROM program is loaded and the board
    /// reset; an applet is uploaded to the BIOS and run by name. With <paramref name="stopAt"/>,
    /// the board stops when the PC first gets there (F10/F11 from design mode stop at the entry).
    /// </summary>
    internal bool Start(bool debugging, ushort? stopAt = null, bool stopAtEntry = false)
    {
        if (RealBoard.IsVisible)
        {
            var current = ActiveDocument;
            if ((current != null ? ProgramFor(current) : lastProgram) is { } hopperProgram && HopperBuild.IsHopper(hopperProgram))
            {
                StopSession();
                return StartHopperOnBoard(hopperProgram, debugging, stopAtEntry);
            }
            Report("The console is the real board's: untick Tools → Real Board Console to run the emulator.", MessageLevel.Error);
            return false;
        }
        StopSession();
        var active = ActiveDocument;
        if ((active != null ? ProgramFor(active) : lastProgram) is { } chosen && HopperBuild.IsHopper(chosen))
            return StartHopper(chosen, debugging, stopAtEntry);
        var result = Build();
        if (result == null) return false;
        string program = lastProgram!;
        var mode = Settings.RunMode;
        if (mode == RunMode.RomProgram && result.IsApplet)
        {
            Report($"{Path.GetFileName(program)} is a BIOS applet (HOPPER_BIOS_APPLET): choose Debug → Run Mode → BIOS applet to run it on the BIOS.", MessageLevel.Error);
            return false;
        }
        if (mode == RunMode.BiosApplet && !result.IsApplet)
        {
            Report($"{Path.GetFileName(program)} is a ROM program: choose Debug → Run Mode → ROM program to run it (Run Mode is BIOS applet).", MessageLevel.Error);
            return false;
        }

        bool v3 = Settings.Board == BoardModel.V3;                          // its files in the flash, its BIOS 0xC000-0xFFFF
        string boardName = HopperBoard.NameOf(Settings.Board);
        int lowestRom = v3 ? HopperSbcV3.WindowBase : HopperSbcV2.RomBase;
        if (mode == RunMode.RomProgram && result.Origin < lowestRom)
        {
            Report(v3
                ? $"{Path.GetFileName(program)} starts at 0x{result.Origin:X4}, but the {boardName}'s flash holds 0xC000-0xFFFF: build it with #define ROM_8K (and banked units for 0xC000)."
                : $"{Path.GetFileName(program)} starts at 0x{result.Origin:X4}, but the {boardName}'s ROM is 8K at 0xE000-0xFFFF: build it with #define ROM_8K.", MessageLevel.Error);
            return false;
        }

        RomImage rom;
        if (mode == RunMode.RomProgram)
        {
            rom = new RomImage(result.Image, result.Origin, result, program);
        }
        else
        {
            var bios = LoadBios();
            if (bios == null) return false;
            if (bios.Origin < lowestRom)
            {
                Report($"The BIOS for applets ({Path.GetFileName(bios.Source)}) starts at 0x{bios.Origin:X4}, but the {boardName}'s ROM is 8K at 0xE000-0xFFFF: " +
                    "use the repository's BIOS (BIOS/BIOS.asm, Tools → BIOS for Applets).", MessageLevel.Error);
                return false;
            }
            rom = bios;
        }

        var board = v3 ? new EmulatorSession(BoardModel.V3, ownThread: Platform.EmulatorThread) { RandomRam = true }
            : new EmulatorSession(BoardModel.V2, clockHz: Settings.V2ClockHz, fastJumper: Settings.V2FastJumperFitted, ownThread: Platform.EmulatorThread) { RandomRam = true };
        try
        {
            if (v3) board.LoadFlash(Settings.FlashFile);                    // first: the BIOS goes over its part
            board.LoadRom(rom.Image, rom.Origin);
            if (!v3) board.LoadCard(Settings.CardFile);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
        {
            board.Dispose();
            Report($"Could not set up the board: {ex.Message}", MessageLevel.Error);
            return false;
        }
        if (!v3 && mode == RunMode.BiosApplet && board.DiskNeedsFormat) FillBlankCard(board);
        if (mode == RunMode.BiosApplet && result.Overlays.Count > 0)
        {
            // its overlays (name.001 ...) beside it, where Overlay.Start looks first
            string stem = BoardShell.ProgramFile(BoardShell.ProgramName(BuildService.DeclaredName(TextOf(program) ?? "") ?? Path.GetFileNameWithoutExtension(program)));
            for (int i = 0; i < result.Overlays.Count; i++)
                if (result.Overlays[i].Size > 0) board.WriteCardFile($"/{stem}.{i + 1:D3}", result.Overlays[i].Image, 0);
        }
        board.Reset();
        session = board;
        BoardText.Text = v3 ? BoardConfig.DescribeV3() : BoardConfig.DescribeV2();
        ShowBoardChoice();
        seenStops = board.StopCount;
        debugMap = mode == RunMode.RomProgram ? new DebugMap(result) : new DebugMap(result, rom.Build);
        Terminal.Model.Clear();
        Mode = debugging ? DebugMode.Debugging : DebugMode.RunningFree;
        SyncBreakpoints();
        frozenProfile = new List<ProfileRow>();
        if (Profiling) StartProfiler();

        if (stopAtEntry)
            stopAt = mode == RunMode.RomProgram
                ? (ushort)(result.Memory[0xFFFC] | (result.Memory[0xFFFD] << 8))
                : (ushort)Assembler.AppletOrigin;

        if (mode == RunMode.BiosApplet)
        {
            string declared = BuildService.DeclaredName(TextOf(program) ?? "") ?? Path.GetFileNameWithoutExtension(program);
            var shell = BoardShell;
            string name = shell.ProgramName(declared);
            if (shell.IsShortened(declared))
                Report($"The program {declared} goes on the board as {shell.ProgramFile(name)}: a program name keeps {shell.MaxProgramName} characters.", MessageLevel.Warning);
            Settings.AppletArguments.TryGetValue(program, out string? arguments);
            uploader = new AppletUploader(name, result.ToIntelHex(), formatFirst: board.DiskNeedsFormat, arguments: arguments, shell: shell);
            copyDescription = null;
            if (uploader.FormatFirst) Report(v3 ? "The emulated flash holds no file system: it is formatted first." : "The emulated CompactFlash card is not formatted: it is formatted first.");
            board.FullSpeed = true; // the upload goes at the host's pace; the applet then runs at the chosen speed
            string where = v3 ? $"the {board.BoardName}, flash {Path.GetFileName(Settings.FlashFile)}"
                : $"the {board.BoardName} at {HopperSbcV2.Megahertz(board.ClockHz)} MHz, card {Path.GetFileName(Settings.CardFile)}";
            Report($"Booting the BIOS ({Path.GetFileName(rom.Source)}, {where}), then uploading {shell.ProgramFile(name)} ({result.Size} bytes) with {shell.Hex(name)}…");
        }
        else
        {
            uploader = null;
            StopInstall();
            board.FullSpeed = Settings.FullSpeed;
            Report(v3
                ? $"Running {Path.GetFileName(program)} as a ROM at 0x{rom.Origin:X4} on the {board.BoardName} (flash {Path.GetFileName(Settings.FlashFile)}){(debugging ? " under the debugger" : "")}."
                : $"Running {Path.GetFileName(program)} as a ROM at 0x{rom.Origin:X4} on the {board.BoardName} at {HopperSbcV2.Megahertz(board.ClockHz)} MHz (card {Path.GetFileName(Settings.CardFile)}){(debugging ? " under the debugger" : "")}.");
        }
        if (stopAt is ushort target) board.RunTo(target);
        else board.Run();
        Terminal.Focus();
        UpdateView();
        return true;
    }

    /// <summary>The BIOS for applets (Tools → BIOS for Applets), assembled or read again only when its files change.</summary>
    private RomImage? LoadBios()
    {
        string? path = string.IsNullOrWhiteSpace(Settings.BiosPath) ? RomImage.FindDefaultBios(null, Settings.Board) : Settings.BiosPath;
        if (path == null)
        {
            Report("No BIOS is set for applets: choose one with Tools → BIOS for Applets (a BIOS .asm or .hex).", MessageLevel.Error);
            return null;
        }
        try
        {
            DateTime stamp = BiosStamp(path);
            string[] defines = Settings.BoardDefines;          // v2: UART_16C550 and the clock's symbol
            string key = string.Join(",", defines);
            if (biosCache != null && SamePath(biosCachePath, path) && stamp == biosCacheTime && key == biosCacheDefines && !BiosFilesOpenAndChanged())
                return biosCache;
            var bios = RomImage.Load(path, TextOf, defines);
            biosCache = bios;
            biosCachePath = path;
            biosCacheTime = stamp;
            biosCacheDefines = key;
            return bios;
        }
        catch (InvalidDataException ex)
        {
            Report($"The BIOS for applets: {ex.Message}", MessageLevel.Error);
            return null;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"The BIOS for applets could not be read: {ex.Message}", MessageLevel.Error);
            return null;
        }
    }

    private DateTime BiosStamp(string path)
    {
        var files = biosCache?.Build?.Files ?? new List<string> { path };
        if (!files.Contains(path, StringComparer.OrdinalIgnoreCase)) files = files.Append(path).ToList();
        return files.Where(HostFiles.Current.FileExists).Select(HostFiles.Current.LastWriteUtc).DefaultIfEmpty().Max();
    }

    private bool BiosFilesOpenAndChanged() =>
        biosCache?.Build?.Files.Any(f => FindDocument(f) is { Changed: true }) ?? false;

    /// <summary>
    /// Keeps the running board's card or flash in its image file if it changed (the browser calls
    /// this every few seconds: a tab closes without the board being stopped).
    /// </summary>
    internal void KeepDiskImage()
    {
        if (session == null) return;
        try
        {
            if (session.HasFlash) session.SaveFlash(Settings.FlashFile);
            else session.SaveCard(Settings.CardFile);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not save the {(session.HasFlash ? "flash" : "CompactFlash card")} image: {ex.Message}", MessageLevel.Warning);
        }
    }

    /// <summary>Stops the board, keeps its card or flash in the image file, and leaves debugging.</summary>
    internal void StopSession()
    {
        if (session != null)
        {
            session.Pause();
            if (session.Profiler != null) frozenProfile = session.ProfileRows();   // the Profile window keeps the last run's
            try
            {
                if (session.HasFlash) session.SaveFlash(Settings.FlashFile);
                else session.SaveCard(Settings.CardFile);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                Report($"Could not save the {(session.HasFlash ? "flash" : "CompactFlash card")} image: {ex.Message}", MessageLevel.Warning);
            }
            session.Dispose();
            session = null;
        }
        if (hopperRemote != null && RealBoard.Remote == hopperRemote) RealBoard.EndHopper();
        hopperRemote = null;
        uploader = null;
        StopInstall();
        Mode = DebugMode.Design;
        BoardText.Text = "";
        ShowBoardChoice();
        SetCurrentLine(null);
        UpdatePanes();
        UpdateView();
    }

    private void Continue()
    {
        if (session == null && !HopperStopped) return;
        SyncBreakpoints();
        if (HopperStopped)
        {
            SetCurrentLine(null);
            Mode = DebugMode.Debugging;
            hopperRemote!.Continue();
            UpdateView();
            return;
        }
        SetCurrentLine(null);
        Mode = DebugMode.Debugging;
        session.Run();
        UpdateView();
    }

    // ---- Stepping ----

    private void OnStepInto(object? sender, RoutedEventArgs e) => BeginStep(StepKind.Into);
    private void OnStepOver(object? sender, RoutedEventArgs e) => BeginStep(StepKind.Over);
    private void OnStepOut(object? sender, RoutedEventArgs e) => BeginStep(StepKind.Out);

    private void BeginStep(StepKind kind)
    {
        if (Mode == DebugMode.Design)
        {
            if (kind != StepKind.Out) Start(debugging: true, stopAtEntry: true);
            return;
        }
        if (Mode != DebugMode.Paused) return;
        if (HopperStopped)
        {
            SyncBreakpoints();
            SetCurrentLine(null);
            Mode = DebugMode.Debugging;
            hopperRemote!.Step(kind);
            UpdateView();
            return;
        }
        if (session == null || debugMap == null) return;
        SyncBreakpoints();
        SetCurrentLine(null);
        Mode = DebugMode.Debugging;
        session.Step(kind, debugMap);
        UpdateView();
    }

    private void OnRunToCursor(object? sender, RoutedEventArgs e)
    {
        var doc = ActiveDocument;
        if (doc?.Path == null) return;
        int line = doc.Editor.TextArea.Caret.Line;
        if (HopperBuild.IsHopper(doc.Path) && (Mode == DebugMode.Design || hopperRemote != null))
        {
            RunHopperToCursor(doc, line);
            return;
        }
        if (Mode == DebugMode.Design)
        {
            // build first to know the address, then start with a stop there
            if (Build() == null) return;
            var map = new DebugMap(lastBuild, biosCache?.Build);
            if (map.BreakpointAddress(doc.Path, line) is not { } spot)
            {
                Report($"There is no code at or below line {line} of {doc.FileName}.", MessageLevel.Warning);
                return;
            }
            Start(debugging: true, stopAt: spot.Address);
            return;
        }
        if (Mode != DebugMode.Paused || session == null || debugMap == null) return;
        if (debugMap.BreakpointAddress(doc.Path, line) is not { } target)
        {
            Report($"There is no code at or below line {line} of {doc.FileName}.", MessageLevel.Warning);
            return;
        }
        SyncBreakpoints();
        SetCurrentLine(null);
        Mode = DebugMode.Debugging;
        session.RunTo(target.Address);
        UpdateView();
    }

    /// <summary>Ctrl+F10 in a Hopper source: runs (or starts and runs) until the program enters the line, or the next with code.</summary>
    private void RunHopperToCursor(SourceDocument doc, int line)
    {
        if (Mode == DebugMode.Design)
        {
            Build();
            if (lastHopper == null) return;
            if (HopperBuild.LineWithCode(lastHopper, doc.Path!, line) is not int at)
            {
                Report($"There is no code at or below line {line} of {doc.FileName}.", MessageLevel.Warning);
                return;
            }
            pendingHopperRunTo = new LineKey(doc.Path!, at);
            Start(debugging: true);
            pendingHopperRunTo = null;
            return;
        }
        if (!HopperStopped || lastHopper == null) return;
        if (HopperBuild.LineWithCode(lastHopper, doc.Path!, line) is not int target || !hopperRemote!.RunTo(new LineKey(doc.Path!, target)))
        {
            Report($"There is no code at or below line {line} of {doc.FileName}.", MessageLevel.Warning);
            return;
        }
        SetCurrentLine(null);
        Mode = DebugMode.Debugging;
        UpdateView();
    }

    // ---- The board's progress, from the timer ----

    private void PumpSession()
    {
        if (session == null) return;
        var bytes = session.TakeOutput();
        if (hopperRemote != null && bytes.Count > 0) bytes = hopperRemote.Filter(bytes);   // hvmd's frames are the debugger's
        if (bytes.Count > 0)
        {
            consoleTools.Received(bytes);
            if (cardInstall != null && cardInstall.Running)
            {
                foreach (byte b in bytes)
                {
                    var reply = cardInstall.OnReceived(b);
                    if (reply.Length > 0) session.Send(reply);
                    if (!cardInstall.Running) break;
                }
                if (!cardInstall.Running)
                {
                    session.FullSpeed = Settings.FullSpeed;
                    bool bin = cardInstallFolder == "/bin";
                    int count = cardInstall.Installed + (bin ? 1 : 0);    // /bin: receive went first, with hex
                    if (cardInstall.Error == null) Report($"Installed {count} files in {cardInstallFolder}.");
                    else Report($"Install {cardInstallFolder} stopped: {cardInstall.Error}", MessageLevel.Error);
                    cardInstall = null;
                    installing = false;
                    UpdateView();
                }
            }
            else if (uploader != null && !uploader.Finished)
            {
                string? reply = uploader.OnOutput(Encoding.ASCII.GetString(bytes.ToArray()));
                if (reply != null) session.Send(reply);
                if (uploader.Stage == UploadStage.Running && copyDescription != null)
                {
                    session.FullSpeed = Settings.FullSpeed;
                    Report(uploader.Payload == null
                        ? $"Copied {copyDescription}."
                        : $"Copied {copyDescription}: {uploader.ResultText.Split('\n').LastOrDefault(l => l.Contains("saved", StringComparison.OrdinalIgnoreCase)) ?? uploader.ResultText}");
                    copyDescription = null;
                    UpdateView();
                }
                else if (uploader.Stage == UploadStage.Running && uploader.OnCard)
                {
                    session.FullSpeed = Settings.FullSpeed;
                    Report($"Started {uploader.RunCommand}.");
                    UpdateView();
                }
                else if (uploader.Stage == UploadStage.Running)
                {
                    session.FullSpeed = Settings.FullSpeed;
                    Report($"Uploaded {uploader.FileName} to the emulated {(session.HasCard ? "card" : "flash")} and started it ({uploader.RunCommand}).");
                    UpdateView();
                }
                else if (uploader.Stage == UploadStage.Failed)
                {
                    session.FullSpeed = Settings.FullSpeed;
                    Report($"The upload of {uploader.FileName} failed: {uploader.FailureText}", MessageLevel.Error);
                    UpdateView();
                }
            }
        }
        if (session.StopCount != seenStops)
        {
            seenStops = session.StopCount;
            if (!session.Running) OnBoardStopped(session.LastStop);
        }
        if (hopperRemote != null && hopperRemote.StopCount != seenHopperStops)
        {
            seenHopperStops = hopperRemote.StopCount;
            if (hopperRemote.Stopped && Mode == DebugMode.Debugging) OnHopperStopped(hopperRemote);
        }
        long now = Environment.TickCount64;
        if (session.Running && Mode != DebugMode.Paused && now - lastPaneRefresh > 250)
        {
            lastPaneRefresh = now;
            UpdatePanes();
            SpeedText.Text = session.FullSpeed ? $"Full speed: {session.MegaHertz:0.0} MHz" : $"{session.MegaHertz:0.00} MHz";
        }
    }

    private void OnBoardStopped(StopReason reason)
    {
        if (session == null) return;
        var cpu = session.Snapshot();
        Mode = DebugMode.Paused;
        var line = debugMap?.LineAt(cpu.PC);
        string method = debugMap?.MethodAt(cpu.PC)?.Name is { } m ? $" in {m}" : "";
        string where = line is { } l ? $"{Path.GetFileName(l.Path)} line {l.Line}" : $"0x{cpu.PC:X4} (no source)";
        string why = reason switch
        {
            StopReason.Breakpoint => "Breakpoint",
            StopReason.Step => "Step",
            StopReason.RunToCursor => "Run to cursor",
            StopReason.BreakAll => "Break All",
            StopReason.Halted => "The CPU stopped (STP)",
            _ => "Paused",
        };
        SetStatus($"{why}: {where}{method}. F5 continues, F10/F11 step, Shift+F5 stops.");
        if (reason == StopReason.Halted) Report($"The CPU executed STP at 0x{cpu.PC:X4}{method}: the program has ended. Shift+F5 stops, Ctrl+Shift+F5 restarts.");
        SetCurrentLine(line, bringIntoView: true);
        UpdatePanes();
        ShowMachineTab();
        SpeedText.Text = "Paused";
        UpdateView();
    }

    /// <summary>The Hopper program has stopped on hvmd (the board runs on, waiting for the debugger).</summary>
    private void OnHopperStopped(HopperRemote remote)
    {
        Mode = DebugMode.Paused;
        var line = remote.CurrentLine;
        string method = remote.CurrentMethod is { } m ? $" in {m}" : "";
        string where = line is { } l ? $"{Path.GetFileName(l.Path)} line {l.Line}" : "(no source)";
        string why = remote.Reason switch
        {
            HopperStop.Breakpoint => "Breakpoint",
            HopperStop.Step or HopperStop.Entry => "Step",
            HopperStop.RunTo => "Run to cursor",
            _ => "Break All",
        };
        SetStatus($"{why}: {where}{method}. F5 continues, F10/F11 step, Shift+F5 stops.");
        SetCurrentLine(line, bringIntoView: true);
        hopperFrame = 0;
        UpdatePanes();
        ShowMachineTab();
        SpeedText.Text = "Paused";
        UpdateView();
    }

    /// <summary>
    /// The Locals pane: the watches, then the selected frame's parameters and live locals, then the
    /// globals, read from the board through hvmd (the same for the emulated board and a real one).
    /// </summary>
    private void RefreshLocals()
    {
        if (!HopperStopped || hopperRemote!.Machine is not { } machine || hopperRemote.Frames.Count == 0)
        {
            LocalsList.ItemsSource = null;
            return;
        }
        var remote = hopperRemote;
        var frame = remote.Frames[Math.Clamp(hopperFrame, 0, remote.Frames.Count - 1)];
        var shown = watches.ToList();
        remote.Inspect(peek =>
        {
            var rows = shown.Select(w => new LocalItem(HopperInspector.Evaluate(w, remote.Symbols, frame, machine, peek), watch: true)).ToList();
            rows.AddRange(HopperInspector.Locals(remote.Symbols, frame, machine, peek).Select(v => new LocalItem(v)));
            rows.AddRange(HopperInspector.Globals(remote.Symbols, machine, peek).Select(v => new LocalItem(v)));
            return rows;
        }, rows =>
        {
            if (hopperRemote == remote && HopperStopped) LocalsList.ItemsSource = rows;
        });
    }

    /// <summary>The rows the Locals pane shows, for tests.</summary>
    internal List<string> LocalsTexts => (LocalsList.ItemsSource as IEnumerable<LocalItem>)?.Select(i => $"{i.Name} = {i.Text} : {i.Type}").ToList() ?? new List<string>();

    /// <summary>Adds a watch (NAME or NAME[i]), for tests and the Watch box.</summary>
    internal void AddWatch(string expression)
    {
        if (string.IsNullOrWhiteSpace(expression) || watches.Contains(expression.Trim())) return;
        watches.Add(expression.Trim());
        RefreshLocals();
    }

    private void OnWatchKeyDown(object? sender, Avalonia.Input.KeyEventArgs e)
    {
        if (e.Key != Avalonia.Input.Key.Enter) return;
        AddWatch(WatchBox.Text ?? "");
        WatchBox.Text = "";
        e.Handled = true;
    }

    private void OnLocalsKeyDown(object? sender, Avalonia.Input.KeyEventArgs e)
    {
        if (e.Key != Avalonia.Input.Key.Delete || LocalsList.SelectedItem is not LocalItem { IsWatch: true } item) return;
        watches.Remove(item.Name);
        RefreshLocals();
        e.Handled = true;
    }

    /// <summary>A frame clicked in the Call Stack: the Locals pane shows its variables.</summary>
    private void OnCallStackSelectionChanged(object? sender, SelectionChangedEventArgs e)
    {
        if (!HopperStopped || CallStackList.SelectedIndex < 0 || CallStackList.SelectedIndex == hopperFrame) return;
        SelectFrame(CallStackList.SelectedIndex);
    }

    /// <summary>Shows a frame of the Hopper call stack in the Locals pane (0 the innermost), for tests and the Call Stack.</summary>
    internal void SelectFrame(int index)
    {
        if (!HopperStopped) return;
        hopperFrame = index;
        if (CallStackList.SelectedIndex != index) CallStackList.SelectedIndex = index;
        ShowHopperRegisters();
        RefreshLocals();
    }

    private void ShowHopperRegisters()
    {
        if (hopperRemote?.Machine is not { } machine) return;
        var frames = hopperRemote.Frames;
        RegistersGroup.Header = "Registers (Hopper VM)";
        RegistersText.Text = HopperInspector.Registers(machine, frames.Count > 0 ? frames[Math.Clamp(hopperFrame, 0, frames.Count - 1)] : null);
    }

    /// <summary>Marks (or clears) the line the program has stopped at, opening its file if need be.</summary>
    private void SetCurrentLine(LineKey? line, bool bringIntoView = false)
    {
        currentLine = line;
        if (line is { } l && bringIntoView && HostFiles.Current.FileExists(l.Path))
        {
            var doc = OpenFile(l.Path);
            if (doc != null) Dispatcher(() => GoToLine(doc.Editor, l.Line, 1));
        }
        ShowCurrentLine();
    }

    private void ShowCurrentLine()
    {
        foreach (var d in documents)
        {
            int number = currentLine is { } l && SamePath(d.Path, l.Path) ? l.Line : 0;
            if (d.Highlighter.CurrentLine == number && d.Margin.CurrentLine == number) continue;
            d.Highlighter.CurrentLine = number;
            d.Margin.CurrentLine = number;
            d.Margin.InvalidateVisual();
            d.Editor.TextArea.TextView.InvalidateLayer(AvaloniaEdit.Rendering.KnownLayer.Background);
        }
    }

    private void OnShowNextStatement(object? sender, RoutedEventArgs e)
    {
        if (currentLine is { } l) SetCurrentLine(l, bringIntoView: true);
    }

    // ---- Breakpoints ----

    private List<int> BreakpointLines(string path)
    {
        if (!Settings.Breakpoints.TryGetValue(path, out var lines)) Settings.Breakpoints[path] = lines = new List<int>();
        return lines;
    }

    private bool HasBreakpoint(SourceDocument doc, int line) =>
        doc.Path != null && Settings.Breakpoints.TryGetValue(doc.Path, out var lines) && lines.Contains(line);

    private void OnToggleBreakpoint(object? sender, RoutedEventArgs e)
    {
        if (ActiveDocument is { } doc) ToggleBreakpoint(doc, doc.Editor.TextArea.Caret.Line);
    }

    internal void ToggleBreakpoint(SourceDocument doc, int line)
    {
        if (doc.Path == null)
        {
            Report("Save the file before setting breakpoints in it.", MessageLevel.Warning);
            return;
        }
        var lines = BreakpointLines(doc.Path);
        if (!lines.Remove(line))
        {
            // put it where the code is (a blank line or comment moves to the next line with code)
            var map = debugMap ?? (lastBuild != null ? new DebugMap(lastBuild, biosCache?.Build) : null);
            int at = HopperBuild.IsHopper(doc.Path)
                ? (lastHopper != null ? HopperBuild.LineWithCode(lastHopper, doc.Path, line) ?? line : line)
                : map?.BreakpointAddress(doc.Path, line)?.Line ?? line;
            if (!lines.Remove(at)) lines.Add(at);
        }
        if (lines.Count == 0) Settings.Breakpoints.Remove(doc.Path);
        RefreshBreakpointMarks();
        SyncBreakpoints();
    }

    private void OnDeleteAllBreakpoints(object? sender, RoutedEventArgs e)
    {
        Settings.Breakpoints.Clear();
        RefreshBreakpointMarks();
        SyncBreakpoints();
    }

    private void RefreshBreakpointMarks()
    {
        foreach (var d in documents)
        {
            d.Margin.InvalidateVisual();
            d.Editor.TextArea.TextView.InvalidateLayer(AvaloniaEdit.Rendering.KnownLayer.Background);
        }
    }

    /// <summary>True when a Hopper program is stopped on hvmd (in its own code, at a line's start).</summary>
    private bool HopperStopped => hopperRemote is { Stopped: true } && Mode == DebugMode.Paused;

    /// <summary>The breakpoints in Hopper sources (.hs).</summary>
    private List<LineKey> HopperBreakpointLines() =>
        Settings.Breakpoints.Where(b => HopperBuild.IsHopper(b.Key)).SelectMany(b => b.Value.Select(line => new LineKey(b.Key, line))).ToList();

    /// <summary>Gives the board the addresses of the breakpoints (none when running without debugging).</summary>
    private void SyncBreakpoints()
    {
        hopperRemote?.SetBreakpoints(HopperBreakpointLines());
        if (session == null || debugMap == null) return;
        if (Mode == DebugMode.RunningFree)
        {
            session.SetBreakpoints(Array.Empty<ushort>());
            return;
        }
        session.SetBreakpoints(BreakpointAddresses(debugMap));
    }

    /// <summary>The addresses of every breakpoint that has code under it.</summary>
    internal List<ushort> BreakpointAddresses(DebugMap map)
    {
        var addresses = new List<ushort>();
        foreach (var (path, lines) in Settings.Breakpoints)
            foreach (int line in lines)
                if (map.BreakpointAddress(path, line) is { } spot) addresses.Add(spot.Address);
        return addresses;
    }

    /// <summary>Keeps breakpoints on their lines when lines are added or removed above them.</summary>
    private void ShiftBreakpoints(SourceDocument doc, AvaloniaEdit.Document.DocumentChangeEventArgs e)
    {
        if (doc.Loading || doc.Path == null || !Settings.Breakpoints.TryGetValue(doc.Path, out var lines) || lines.Count == 0) return;
        int added = e.InsertedText.Text.Count(c => c == '\n');
        int removed = e.RemovedText.Text.Count(c => c == '\n');
        if (added == removed) return;
        int line = doc.Editor.Document.GetLineByOffset(Math.Min(e.Offset, doc.Editor.Document.TextLength)).LineNumber;
        var moved = lines.Select(l =>
        {
            if (l <= line) return l;
            if (removed > 0 && l <= line + removed) return line; // its line was deleted: it lands on the join
            return l + added - removed;
        }).Distinct().ToList();
        lines.Clear();
        lines.AddRange(moved);
    }

    // ---- The profiler ----

    private ProfileView? profileWindow;
    private List<ProfileRow> frozenProfile = new();

    /// <summary>True while Debug → Profile is ticked.</summary>
    internal bool Profiling => ProfileMenu.IsChecked;

    private void OnProfile(object? sender, RoutedEventArgs e) => SetProfiling(ProfileMenu.IsChecked);

    /// <summary>Starts or stops counting cycles per method, and shows the Profile window.</summary>
    internal void SetProfiling(bool on)
    {
        ProfileMenu.IsChecked = on;
        if (on)
        {
            StartProfiler();
            if (profileWindow == null)
            {
                profileWindow = new ProfileView(CurrentProfile, () => { session?.ResetProfile(); frozenProfile.Clear(); });
                profileWindow.Closed += () => profileWindow = null;
                Platform.Windows.Show(profileWindow);
            }
            if (session == null) Report("Profiling: the cycles are counted when the program runs (F5 or Ctrl+F5).");
        }
        else if (session?.Profiler != null)
        {
            frozenProfile = session.ProfileRows();
            session.Profiler = null;
        }
    }

    /// <summary>A profiler for the code in the board now (the program, and the BIOS if it was built from source).</summary>
    private void StartProfiler()
    {
        if (session == null || debugMap == null || session.Profiler != null) return;
        session.Profiler = new Profiler(debugMap.Builds);
    }

    private List<ProfileRow> CurrentProfile() => session?.Profiler != null ? session.ProfileRows() : frozenProfile;

    /// <summary>The Profile window, for tests.</summary>
    internal ProfileView? ProfileWindowForTest => profileWindow;

    // ---- Run mode, speed and the board's buttons ----

    private void OnRunModeChanged(object? sender, RoutedEventArgs e)
    {
        Settings.RunMode = RomModeMenu.IsChecked ? RunMode.RomProgram : RunMode.BiosApplet;
        RomModeMenu.IsChecked = Settings.RunMode == RunMode.RomProgram;
        AppletModeMenu.IsChecked = Settings.RunMode == RunMode.BiosApplet;
    }

    private void OnBoardChanged(object? sender, RoutedEventArgs e) =>
        ChooseBoard(ReferenceEquals(sender, BoardV3Menu) ? BoardModel.V3 : BoardModel.V2);

    /// <summary>Debug → Board: the board the next start runs on.</summary>
    internal void ChooseBoard(BoardModel board)
    {
        bool changed = board != Settings.Board;
        Settings.Board = board;
        ShowBoardChoice();
        if (!changed) return;
        if (session != null && session.Model != board) Report("The board takes effect the next time the program starts.");
        else Report($"The board is the {HopperBoard.NameOf(board)}.");
    }

    private void OnClockChanged(object? sender, RoutedEventArgs e) =>
        ChooseClock(ReferenceEquals(sender, Clock8Menu) ? 8 : ReferenceEquals(sender, Clock10Menu) ? 10 : 14);

    /// <summary>Debug → Clock (v2): 14, 10 or 8 MHz.</summary>
    internal void ChooseClock(int megahertz)
    {
        Settings.V2ClockMHz = megahertz is 8 or 10 ? megahertz : 14;
        ShowBoardChoice();
        if (session != null && session.HasCard && (session.ClockHz != Settings.V2ClockHz || session.FastJumper != Settings.V2FastJumperFitted))
            Report("The clock takes effect the next time the program starts.");
    }

    private void OnFastJumper(object? sender, RoutedEventArgs e) => ChooseFastJumper(FastJumperMenu.IsChecked);

    /// <summary>Debug → Clock (v2) → FAST Jumper Fitted (8 MHz only: 14 and 10 MHz always have it).</summary>
    internal void ChooseFastJumper(bool fitted)
    {
        Settings.V2FastJumper = fitted;
        ShowBoardChoice();
        if (session != null && session.HasCard && session.FastJumper != Settings.V2FastJumperFitted)
            Report("The FAST jumper takes effect the next time the program starts.");
    }

    /// <summary>Shows the board and the v2 clock in the menus, the status bar, the console heading and the title.</summary>
    private void ShowBoardChoice()
    {
        bool v2 = Settings.Board == BoardModel.V2;
        BoardV2Menu.IsChecked = v2;
        BoardV3Menu.IsChecked = Settings.Board == BoardModel.V3;
        Clock14Menu.IsChecked = Settings.V2ClockMHz is not (8 or 10);
        Clock10Menu.IsChecked = Settings.V2ClockMHz == 10;
        Clock8Menu.IsChecked = Settings.V2ClockMHz == 8;
        FastJumperMenu.IsChecked = Settings.V2FastJumperFitted;
        FastJumperMenu.IsEnabled = Settings.V2ClockMHz == 8;
        ClockMenu.IsEnabled = v2;
        // what runs now, else what will run next
        var model = session?.Model ?? Settings.Board;
        long clock = session?.ClockHz ?? (model == BoardModel.V3 ? HopperSbcV3.ClockHzRated : Settings.V2ClockHz);
        bool fast = session?.Model == BoardModel.V2 ? session.FastJumper : Settings.V2FastJumperFitted;
        string jumper = model == BoardModel.V2 && clock < HopperSbcV2.FastClockHz ? (fast ? ", FAST fitted" : ", FAST open") : "";
        BoardModelText.Text = $"{HopperBoard.NameOf(model)}, {HopperSbcV2.Megahertz(clock)} MHz{jumper}";
        if (!RealBoard.IsVisible) ConsoleGroup.Header = $"Console (the board's serial port, {HopperSbcV2.BaudRate} baud)";
        SetTitle(TitleFor(ActiveDocument));
    }

    private void OnFullSpeed(object? sender, RoutedEventArgs e)
    {
        Settings.FullSpeed = FullSpeedMenu.IsChecked;
        if (session != null && (uploader == null || uploader.Finished)) session.FullSpeed = Settings.FullSpeed;
    }

    private void OnResetBoard(object? sender, RoutedEventArgs e)
    {
        if (session == null) return;
        uploader = null;
        StopInstall();
        session.Reset();
        if (!session.Running && Mode == DebugMode.Paused) Continue();
        Report("Reset.");
    }

    private void OnNmi(object? sender, RoutedEventArgs e) => session?.PressNmi();

    private void OnPowerCycle(object? sender, RoutedEventArgs e)
    {
        if (session == null) return;
        uploader = null;
        StopInstall();
        session.PowerCycle();
        Terminal.Model.Clear();
        if (!session.Running && Mode == DebugMode.Paused) Continue();
        Report("Power cycled: RAM cleared, the board restarted.");
    }

    // ---- Tools: the BIOS and the disk images ----

    private async void OnChooseBios(object? sender, RoutedEventArgs e)
    {
        string? chosen = await PickOne(new FilePick("The BIOS that runs applets")
        {
            Kinds = new[] { ("BIOS (Hopper Assembly or Intel HEX)", new[] { "*.asm", "*.hex" }), FilePick.AllFiles },
        });
        if (chosen == null) return;
        Settings.BiosPath = chosen;
        biosCache = null;
        Report($"Applets will run on the BIOS in {chosen}.");
    }

    private void OnDefaultBios(object? sender, RoutedEventArgs e)
    {
        Settings.BiosPath = null;
        biosCache = null;
        Report(RomImage.FindDefaultBios(null, Settings.Board) is { } path
            ? $"Applets will run on the repository's BIOS ({path})."
            : "No repository BIOS for this board (BIOS/BIOS.asm, or BIOS/V3/BIOS.asm for v3) was found above the IDE's folder.", MessageLevel.Info);
    }

    // ---- Applet arguments and copying files to the board ----

    private async void OnAppletArguments(object? sender, RoutedEventArgs e)
    {
        var doc = ActiveDocument;
        string? program = doc != null ? ProgramFor(doc) : lastProgram;
        if (program == null)
        {
            Report("Open an applet first: the arguments are kept for each program.", MessageLevel.Warning);
            return;
        }
        Settings.AppletArguments.TryGetValue(program, out string? current);
        string? answer = await InputDialog.Ask("Applet Arguments",
            $"Typed after the name when {Path.GetFileName(program)} runs (for example hello for vm hello):", current ?? "");
        if (answer == null) return;
        if (string.IsNullOrWhiteSpace(answer)) Settings.AppletArguments.Remove(program);
        else Settings.AppletArguments[program] = answer.Trim();
        Report(string.IsNullOrWhiteSpace(answer)
            ? $"{Path.GetFileName(program)} runs with no arguments."
            : $"{Path.GetFileName(program)} runs as: {BoardShell.ProgramName(BuildService.DeclaredName(TextOf(program) ?? "") ?? "X")} {BoardShell.Arguments(answer)}");
    }

    private void OnBoardFiles(object? sender, RoutedEventArgs e) => OpenBoardFiles();

    /// <summary>Tools → Board Files: the v2 board's CompactFlash card, or the v3 board's flash.</summary>
    internal BoardFilesView OpenBoardFiles()
    {
        var window = Settings.Board == BoardModel.V3
            ? new BoardFilesView(CurrentFlash, path => CopyFileToBoard(path), CurrentFlash, "flash")
            : new BoardFilesView(() => CurrentCard(BoardFileSystem.CardMetadataSectors), path => CopyFileToBoard(path), () => CurrentCard(int.MaxValue), "card");
        Platform.Windows.Show(window);
        return window;
    }

    /// <summary>
    /// The card now (its first <paramref name="sectors"/> sectors): the running v2 board's, else the
    /// image file's, else none.
    /// </summary>
    internal byte[]? CurrentCard(int sectors)
    {
        if (session != null && session.HasCard) return session.CardSnapshot(sectors);
        try
        {
            if (!HostFiles.Current.FileExists(Settings.CardFile)) return null;
            return HostFiles.Current.ReadBytes(Settings.CardFile, (int)Math.Min(int.MaxValue, (long)sectors * CompactFlash.SectorSize));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    /// <summary>The v3 flash now: the running board's, else the image file's, else none.</summary>
    internal byte[]? CurrentFlash()
    {
        if (session != null && session.HasFlash) return session.FlashSnapshot();
        try
        {
            if (!HostFiles.Current.FileExists(Settings.FlashFile)) return null;
            var bytes = HostFiles.Current.ReadBytes(Settings.FlashFile);
            return bytes.Length == Sst39Flash.Size ? bytes : null;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    private void OnRealBoard(object? sender, RoutedEventArgs e) => ShowRealBoard(RealBoardMenu.IsChecked);

    /// <summary>
    /// Tools → Real Board Console: the console area shows the real board (through a COM port) in
    /// place of the emulator's console, while nothing is emulated; the emulator's panes are greyed
    /// and Debug's run and step commands are off. Unticking it closes the port and brings the
    /// emulator's console back.
    /// </summary>
    internal void ShowRealBoard(bool show)
    {
        if (show && session != null) show = false;                  // the emulator has the console
        RealBoardMenu.IsChecked = show;
        if (show == RealBoard.IsVisible) return;
        RealBoard.IsVisible = show;
        EmulatorConsole.IsVisible = !show;
        foreach (var pane in hopperMode ? Array.Empty<Control>() : new Control[] { RegistersGroup, CallStackGroup, LocalsGroup, MemoryGroup })
        {
            pane.IsEnabled = !show;                                   // they show the emulator, not the real board
            pane.Opacity = show ? 0.35 : 1.0;
        }
        UpdateDebugMenus();
        if (show)
        {
            RealBoard.Board = Settings.Board;
            RealBoard.Open();
            ConsoleGroup.Header = "Real board (its serial port, 115200 baud)";
        }
        else
        {
            RealBoard.Shut();
            ShowBoardChoice();
        }
    }

    private async void OnEraseFlash(object? sender, RoutedEventArgs e)
    {
        if (await SaveChangesDialog.Ask("", discardOnly: true, question:
                "Erase the emulated v3 flash disk? Every file on it is lost.") != SaveChangesAnswer.DontSave)
            return;
        if (session != null && session.HasFlash)
        {
            Report("Stop the program first (Shift+F5): the running v3 board holds the flash.", MessageLevel.Warning);
            return;
        }
        try
        {
            if (HostFiles.Current.FileExists(Settings.FlashFile)) HostFiles.Current.Delete(Settings.FlashFile);
            Report($"The v3 flash ({Settings.FlashFile}) was erased: the next run formats it.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not erase {Settings.FlashFile}: {ex.Message}", MessageLevel.Error);
        }
    }

    private async void OnChooseCard(object? sender, RoutedEventArgs e)
    {
        string? chosen = await Platform.PickToSaveAsync(Top, new FilePick("The file the emulated CompactFlash card is kept in")
        {
            SuggestedName = Path.GetFileName(Settings.CardFile),
            StartFolder = Path.GetDirectoryName(Settings.CardFile),
            DefaultExtension = "img",
            OverwritePrompt = false,
            Kinds = new[] { ("CompactFlash card image", new[] { "*.img" }) },
        });
        if (chosen != null) UseCardImage(chosen);
    }

    private async void OnChooseFlash(object? sender, RoutedEventArgs e)
    {
        string? chosen = await Platform.PickToSaveAsync(Top, new FilePick("The file the emulated v3 flash (BIOS and files) is kept in")
        {
            SuggestedName = Path.GetFileName(Settings.FlashFile),
            StartFolder = Path.GetDirectoryName(Settings.FlashFile),
            DefaultExtension = "bin",
            OverwritePrompt = false,
            Kinds = new[] { ("Flash image", new[] { "*.bin" }) },
        });
        if (chosen != null) UseFlashImage(chosen);
    }

    /// <summary>Uses a v3 flash image file from the next start (a missing file is an erased flash, formatted when an applet runs).</summary>
    internal void UseFlashImage(string path)
    {
        Settings.FlashPath = path;
        Report(HostFiles.Current.FileExists(path)
            ? $"The v3 flash image is {path}; it is used the next time a program starts on the v3 board."
            : $"The v3 flash image is {path}: a new, erased flash (made when the v3 board first stops).");
    }

    /// <summary>Uses a card image file from the next start, creating a blank 32 MB card when it is not there.</summary>
    internal void UseCardImage(string path)
    {
        try
        {
            bool existed = HostFiles.Current.FileExists(path);
            if (!existed) EmulatorSession.CreateCardImage(path);
            Settings.CardPath = path;
            Report(existed
                ? $"The CompactFlash card image is {path} ({HostFiles.Current.Length(path) / (1024 * 1024)} MB); it is used the next time a program starts on the v2 board."
                : $"The CompactFlash card image is {path}: a new, blank 32 MB card.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not create {path}: {ex.Message}", MessageLevel.Error);
        }
    }

    private async void OnEraseCard(object? sender, RoutedEventArgs e)
    {
        if (await SaveChangesDialog.Ask("", discardOnly: true, question:
                "Erase the emulated CompactFlash card? Every sector is set to zero.") != SaveChangesAnswer.DontSave)
            return;
        if (session != null && session.HasCard)
        {
            Report("Stop the program first (Shift+F5): the running v2 board holds the card.", MessageLevel.Warning);
            return;
        }
        try
        {
            EmulatorSession.CreateCardImage(Settings.CardFile);
            Report($"The CompactFlash card ({Settings.CardFile}) was erased.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not erase {Settings.CardFile}: {ex.Message}", MessageLevel.Error);
        }
    }


    /// <summary>True when the board runs with the BIOS at its prompt and no upload is under way; else says why.</summary>
    [System.Diagnostics.CodeAnalysis.MemberNotNullWhen(true, nameof(session))]
    private bool ReadyToCopy(string what)
    {
        if (session == null || !session.Running)
        {
            Report($"Start the board first (Ctrl+F5 runs a program on the BIOS) and wait for its prompt, then {what}.", MessageLevel.Warning);
            return false;
        }
        if (installing || (uploader != null && !uploader.Finished))
        {
            Report("Wait for the upload under way to finish.", MessageLevel.Warning);
            return false;
        }
        if (!Terminal.Model.AtPrompt())
        {
            Report("The board is not at the BIOS prompt (a program is running, or a command is half typed): " +
                $"end the program (Ctrl+C in the Console) or finish the line, then {what}.", MessageLevel.Warning);
            return false;
        }
        return true;
    }

    private void OnInstallBin(object? sender, RoutedEventArgs e) => InstallBin();

    private void OnInstallUsr(object? sender, RoutedEventArgs e) => InstallUsr();

    private ReceiveInstall? cardInstall;                                // Install /bin or /usr under way
    private string cardInstallFolder = "";                              // which: "/bin" or "/usr"

    /// <summary>
    /// Tools → Install /usr: puts the sources (<see cref="UsrFiles"/>) in /usr/src and the units
    /// asm uses in /usr/include on the running v2 board, with mkdir and receive (Install /bin puts
    /// those in /bin). Existing copies are replaced.
    /// </summary>
    internal bool InstallUsr()
    {
        if (!ReadyToCopy("install /usr")) return false;
        if (!session!.HasCard)
        {
            Report("Install /usr is for the v2 board: the v3 BIOS keeps the old shell, without folders.", MessageLevel.Warning);
            return false;
        }
        var leftOut = new List<string>();
        var files = UsrFiles.Find(null, leftOut);
        if (UsrFiles.LeftOutMessage(leftOut) is { } skipped) Report(skipped, MessageLevel.Warning);
        if (files.Count == 0)
        {
            Report("No samples were found (Applets/C/Samples and Applets/VM/Samples above the IDE's folder).", MessageLevel.Error);
            return false;
        }
        installing = true;
        cardInstall = ReceiveInstall.Usr(files);
        cardInstallFolder = "/usr";
        Report($"Installing {files.Count} files in /usr ({files.Sum(f => f.Data.Length):N0} bytes, packed to {cardInstall.StreamLength:N0} for the line) with receive: {string.Join(", ", files.Select(f => f.Path[(f.Path.LastIndexOf('/') + 1)..]))}…");
        session.FullSpeed = true;
        session.Send(cardInstall.Start());
        UpdateView();
        return true;
    }

    /// <summary>The Install /bin under way, from its build to its last upload (for tests).</summary>
    internal Task? InstallBuild { get; private set; }

    /// <summary>
    /// Tools → Install /bin: builds the programs for /bin (<see cref="BinPrograms"/>) and installs
    /// each on the running v2 board with the BIOS's <c>hex /bin/name</c>, one after another, as a
    /// person would at a terminal. Existing copies are replaced.
    /// </summary>
    internal bool InstallBin()
    {
        if (!ReadyToCopy("install /bin")) return false;
        if (!session!.HasCard)
        {
            Report("Install /bin is for the v2 board: the v3 BIOS keeps the old shell, without /bin.", MessageLevel.Warning);
            return false;
        }
        installing = true;
        Report("Building the programs for /bin (a few seconds)…");
        SetStatus("Building the programs for /bin…");
        Cursor = new Avalonia.Input.Cursor(Avalonia.Input.StandardCursorType.Wait);
        // the build runs off the UI thread: open editors' text is taken now, the rest read from disk
        var open = OpenPaths.OfType<string>().Distinct().ToDictionary(p => p, p => TextOf(p));
        string? Read(string p) => open.TryGetValue(p, out string? t) ? t : HostFiles.TryReadText(p);
        InstallBuild = InstallBuilt(Task.Run(() => BinPrograms.Build(Read)));
        return true;
    }

    private async Task InstallBuilt(Task<(List<BinProgram> Programs, List<string> Errors)> build)
    {
        var (programs, errors) = await build;
        Cursor = null;
        if (session == null || !session.Running)
        {
            StopInstall();
            return;
        }
        foreach (string error in errors) Report($"Not installed: {error}", MessageLevel.Warning);
        if (programs.Count == 0)
        {
            StopInstall();
            Report("No programs for /bin were found (Applets/Commands above the IDE's folder).", MessageLevel.Error);
            return;
        }
        var install = ReceiveInstall.Bin(programs, formatFirst: session.DiskNeedsFormat);
        if (install == null)
        {
            StopInstall();
            Report("Install /bin needs receive (Applets/Tools/receive.asm), which did not build.", MessageLevel.Error);
            return;
        }
        cardInstall = install;
        cardInstallFolder = "/bin";
        Report($"Installing {programs.Count} programs in /bin: receive with the BIOS hex command, then the rest through it " +
            $"({install.Files.Sum(f => f.Data.Length):N0} bytes, packed to {install.StreamLength:N0} for the line): {string.Join(", ", programs.Select(p => p.Name))}…");
        session.FullSpeed = true;
        session.Send(install.Start());
        UpdateView();
    }

    private void StopInstall()
    {
        installing = false;
        cardInstall = null;
    }

    private bool installing;                                            // Install /bin or /usr under way, from its build

    private async void OnCopyFileToBoard(object? sender, RoutedEventArgs e)
    {
        string? chosen = await PickOne(new FilePick("Copy a file to the emulated board's disk"));
        if (chosen != null) CopyFileToBoard(chosen);
    }

    /// <summary>
    /// Saves a file from the PC on the emulated card or flash, through the BIOS: uploads the RECEIVE
    /// applet (Applets/Tools/receive.asm) with HEX, runs RECEIVE NAME and sends the file as hex.
    /// The board must be running with the BIOS at its prompt.
    /// </summary>
    internal bool CopyFileToBoard(string hostPath, string? boardName = null)
    {
        if (!ReadyToCopy("copy the file")) return false;
        byte[] bytes;
        try
        {
            bytes = HostFiles.Current.ReadBytes(hostPath);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not read {hostPath}: {ex.Message}", MessageLevel.Error);
            return false;
        }
        if (AppletUploader.IsIntelHex(hostPath, bytes))
        {
            // a program: install it with the BIOS hex command (its HEX text may be far bigger than
            // the program, and bigger than a file can be)
            var shell = BoardShell;
            string program = boardName ?? shell.ProgramName(Path.GetFileNameWithoutExtension(hostPath));
            string hexText = Encoding.ASCII.GetString(bytes);
            int size = AppletUploader.HexProgramSize(hexText);
            if (size > 0x7FFF)
            {
                Report($"{Path.GetFileName(hostPath)} holds a program of {size} bytes: a BIOS file holds at most 32767.", MessageLevel.Error);
                return false;
            }
            uploader = new AppletUploader(program, hexText, formatFirst: session.DiskNeedsFormat, run: false, shell: shell);
            copyDescription = $"{Path.GetFileName(hostPath)} to the board as the program {shell.ProgramFile(program)}";
            session.FullSpeed = true;
            session.Send("\r");
            Report($"Installing {Path.GetFileName(hostPath)} ({size} bytes of program) on the board as {shell.ProgramFile(program)} with the BIOS hex command…");
            UpdateView();
            return true;
        }
        if (bytes.Length > 0x7FFF)
        {
            Report($"{Path.GetFileName(hostPath)} is {bytes.Length} bytes: a BIOS file holds at most 32767. " +
                "To put a program on the board, copy its .hex file (hex installs it) or run it with Ctrl+F5.", MessageLevel.Error);
            return false;
        }
        string? receive = RomImage.FindApplet(Path.Combine("Tools", "receive.asm"));
        if (receive == null)
        {
            Report("Applets/Tools/receive.asm was not found above the IDE's folder; it copies files to the board.", MessageLevel.Error);
            return false;
        }
        var tool = BuildService.Build(receive, TextOf);
        if (!tool.Success)
        {
            Report($"Applets/Tools/receive.asm does not build: {tool.Messages.First(m => !m.IsWarning)}", MessageLevel.Error);
            return false;
        }
        string name = boardName ?? BoardShell.DataFileName(hostPath);
        uploader = new AppletUploader(BoardShell.ReceiveName, tool.ToIntelHex(), formatFirst: session.DiskNeedsFormat,
            arguments: name, payload: AppletUploader.ReceivePayload(bytes), shell: BoardShell);
        copyDescription = $"{Path.GetFileName(hostPath)} to the board as {name}";
        session.FullSpeed = true;
        session.Send("\r"); // a fresh prompt to start from
        Report($"Copying {Path.GetFileName(hostPath)} ({bytes.Length} bytes) to the board as {name}…");
        UpdateView();
        return true;
    }

    /// <summary>
    /// A blank v2 card gets a file system with /bin already filled (ls, cc, edit ...) and the C
    /// runtime in /usr/include/c, so the shell's commands and cc work from the first run. If they do not build, the BIOS formats the
    /// card as before and /bin starts empty.
    /// </summary>
    private void FillBlankCard(EmulatorSession board)
    {
        var (programs, errors) = BinPrograms.Build(TextOf);
        foreach (string error in errors) Report($"Not put in /bin: {error}", MessageLevel.Warning);
        if (programs.Count == 0) return;
        try
        {
            var cRuntime = UsrFiles.CRuntime();
            board.FillCard(programs, cRuntime);
            Report($"The emulated CompactFlash card was blank: it now has a file system, with {string.Join(", ", programs.Select(p => p.Name))} in /bin"
                + (cRuntime.Count > 0 ? $" and the C runtime in {UsrFiles.CRuntimeFolder}." : "."));
        }
        catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
        {
            Report($"Could not fill /bin on the card: {ex.Message}", MessageLevel.Warning);
        }
    }

    /// <summary>The shell of the board in the settings: v3's BIOS keeps the old one.</summary>
    private BiosShell BoardShell => Settings.Board == BoardModel.V3 ? BiosShell.Classic : BiosShell.Unix;

    // ---- The console ----

    private void OnTerminalSend(byte[] bytes)
    {
        if (consoleTools.Busy) return;                   // XMODEM has the line
        if (session == null)
        {
            SetStatus("The board is not running: F5 or Ctrl+F5 starts the program.");
            return;
        }
        if (hopperRemote?.KeysLines(bytes) is { } keys) foreach (string k in keys) session.Send(k + "\r");   // the program on hvmd takes its keys from the debugger
        else session.Send(bytes);
    }

    private async void OnConsoleCopy(object? sender, RoutedEventArgs e)
    {
        if (Clipboard != null) await Clipboard.SetTextAsync(Terminal.SelectedText);
        Terminal.ClearSelection();
    }

    private async void OnConsolePaste(object? sender, RoutedEventArgs e)
    {
        var (text, problem) = await ConsolePaste.ReadAsync(Clipboard == null ? null : Clipboard.GetTextAsync);
        if (problem != null) SetStatus(problem);
        if (string.IsNullOrEmpty(text)) return;
        if (session == null)
        {
            SetStatus("The board is not running: F5 or Ctrl+F5 starts the program.");
            return;
        }
        var bytes = TerminalModel.PasteBytes(text, Terminal.Model.Extended);
        if (hopperRemote?.KeysLines(bytes) is { } keys) foreach (string k in keys) session.Send(k + "\r");
        else session.Send(bytes);
        SetStatus($"Pasting {bytes.Length} characters at the serial port's pace (the BIOS's XON/XOFF is honoured).");
    }

    // ---- Panes: registers, call stack, memory, zero page ----

    private void UpdatePanes()
    {
        RegistersGroup.Header = "Registers";
        if (HopperStopped)
        {
            // stopped under hvmd: the Hopper VM's registers, call stack, locals and memory, through hvmd
            CallStackList.ItemsSource = hopperRemote!.CallStack.Select(f => new StackItem(f)).ToList();
            CallStackList.SelectedIndex = Math.Clamp(hopperFrame, 0, hopperRemote.Frames.Count - 1);
            ShowHopperRegisters();
            RefreshLocals();
            if (session == null)
            {
                var remote = hopperRemote;
                ushort start = memoryAddress;
                remote.Inspect(peek => Enumerable.Range(0, 256).Select(i => peek(start + i) ?? 0).Select(b => (byte)b).ToArray(),
                    bytes => { if (hopperRemote == remote) MemoryText.Text = HexDump(start, bytes); });
                ZeroPageText.Text = "The board's zero page: Memory at 0x0000.";
                return;
            }
            MemoryText.Text = HexDump(memoryAddress, 256);
            ZeroPageText.Text = ZeroPageDescription();
            return;
        }
        LocalsList.ItemsSource = null;
        if (session == null)
        {
            RegistersText.Text = "(not running)";
            CallStackList.ItemsSource = null;
            if (lastBuild == null) MemoryText.Text = ZeroPageText.Text = "";
            SpeedText.Text = "";
            return;
        }
        var cpu = session.Snapshot();
        RegistersText.Text = RegistersDescription(cpu, session.ClockHz);
        if (debugMap != null)
            CallStackList.ItemsSource = session.CallStack(debugMap).Select(f => new StackItem(f)).ToList();
        MemoryText.Text = HexDump(memoryAddress, 256);
        ZeroPageText.Text = ZeroPageDescription();
    }

    /// <summary>The registers and flags as text (flags set in capitals).</summary>
    internal static string RegistersDescription(CpuSnapshot c, long clockHz = 8_000_000)
    {
        const string names = "NV-BDIZC";
        var flags = new StringBuilder();
        for (int bit = 7; bit >= 0; bit--)
        {
            bool set = (c.P & (1 << bit)) != 0;
            flags.Append(set ? names[7 - bit] : char.ToLowerInvariant(names[7 - bit]));
        }
        var sb = new StringBuilder();
        sb.AppendLine($"PC  {c.PC:X4}");
        sb.AppendLine($"A   {c.A:X2}   {c.A,3}");
        sb.AppendLine($"X   {c.X:X2}   {c.X,3}");
        sb.AppendLine($"Y   {c.Y:X2}   {c.Y,3}");
        sb.AppendLine($"SP  {c.SP:X2}");
        sb.AppendLine($"P   {c.P:X2}");
        sb.AppendLine($"    {flags}");
        sb.AppendLine();
        sb.AppendLine($"Cycles {c.Cycles:N0}");
        sb.Append($"Time   {c.Cycles / (double)clockHz:0.000} s");
        if (c.Stopped) sb.Append("\nSTOPPED (STP)");
        else if (c.Waiting) sb.Append("\nWAITING (WAI)");
        return sb.ToString();
    }

    private string HexDump(ushort start, int count) => session == null ? "" : HexDump(start, session.ReadMemory(start, count));

    private static string HexDump(ushort start, byte[] bytes)
    {
        int count = bytes.Length;
        var sb = new StringBuilder();
        for (int row = 0; row < count; row += 16)
        {
            int address = (start + row) & 0xFFFF;
            sb.Append($"{address:X4}  ");
            for (int i = 0; i < 16; i++) sb.Append(bytes[row + i].ToString("X2")).Append(i == 7 ? "  " : " ");
            sb.Append(' ');
            for (int i = 0; i < 16; i++)
            {
                byte b = bytes[row + i];
                sb.Append(b is >= 0x20 and < 0x7F ? (char)b : '.');
            }
            if (row + 16 < count) sb.AppendLine();
        }
        return sb.ToString();
    }

    private string ZeroPageDescription()
    {
        if (session == null) return "";
        var bytes = session.ReadMemory(0, 256);
        var sb = new StringBuilder();
        for (int a = 0; a < 256; a++)
        {
            var names = debugMap?.ZeroPageNames(a) ?? Array.Empty<string>();
            string name = names.Count == 0 ? "" : names.Count == 1 ? names[0] : $"{names[0]} (+{names.Count - 1})";
            if (a >= 0xF0) name = ViaRegister(a - 0xF0);           // 0xE0-0xEF are named by the BIOS's ZP constants
            sb.Append($"{a:X2}  {bytes[a]:X2}  {bytes[a],3}  {name}");
            if (a < 255) sb.AppendLine();
        }
        return sb.ToString();
    }

    private static string ViaRegister(int r) => r switch
    {
        0 => "VIA ORB/IRB", 1 => "VIA ORA/IRA", 2 => "VIA DDRB", 3 => "VIA DDRA", 4 => "VIA T1C-L", 5 => "VIA T1C-H",
        6 => "VIA T1L-L", 7 => "VIA T1L-H", 8 => "VIA T2C-L", 9 => "VIA T2C-H", 10 => "VIA SR", 11 => "VIA ACR",
        12 => "VIA PCR", 13 => "VIA IFR", 14 => "VIA IER", _ => "VIA ORA (no handshake)",
    };

    private void OnShowMemory(object? sender, RoutedEventArgs e) => ShowMemoryAt(MemoryAddressBox.Text ?? "");

    private void OnMemoryAddressKeyDown(object? sender, Avalonia.Input.KeyEventArgs e)
    {
        if (e.Key != Avalonia.Input.Key.Enter) return;
        ShowMemoryAt(MemoryAddressBox.Text ?? "");
        e.Handled = true;
    }

    private void OnMemoryAtPc(object? sender, RoutedEventArgs e)
    {
        if (session == null) return;
        memoryAddress = (ushort)(session.Snapshot().PC & 0xFFF0);
        MemoryAddressBox.Text = $"0x{memoryAddress:X4}";
        UpdatePanes();
    }

    private void OnMemoryAtSp(object? sender, RoutedEventArgs e)
    {
        memoryAddress = 0x0100;
        MemoryAddressBox.Text = "0x0100";
        UpdatePanes();
    }

    /// <summary>Shows memory at an address typed as 0x0B00, $0B00, 2816 or a symbol from the build.</summary>
    internal void ShowMemoryAt(string text)
    {
        if (ParseAddress(text) is not int address)
        {
            SetStatus($"'{text}' is not an address or a symbol of the program.");
            return;
        }
        memoryAddress = (ushort)address;
        UpdatePanes();
    }

    internal int? ParseAddress(string text)
    {
        text = text.Trim();
        if (text.StartsWith("0x", StringComparison.OrdinalIgnoreCase) || text.StartsWith('$'))
        {
            string digits = text.StartsWith('$') ? text[1..] : text[2..];
            return int.TryParse(digits, NumberStyles.HexNumber, null, out int hex) && hex is >= 0 and <= 0xFFFF ? hex : null;
        }
        if (int.TryParse(text, out int value)) return value is >= 0 and <= 0xFFFF ? value : null;
        foreach (var build in debugMap?.Builds ?? (lastBuild != null ? new[] { lastBuild } : Array.Empty<AssemblyResult>()))
        {
            if (build.Symbols.TryGetValue(text, out int symbol)) return symbol;
            if (build.Constants.TryGetValue(text, out long constant) && constant is >= 0 and <= 0xFFFF) return (int)constant;
            var shortMatch = build.Symbols.Keys.FirstOrDefault(k => k.EndsWith("." + text, StringComparison.Ordinal));
            if (shortMatch != null) return build.Symbols[shortMatch];
        }
        return null;
    }

    private void OnCallStackDoubleTapped(object? sender, Avalonia.Input.TappedEventArgs e)
    {
        if (CallStackList.SelectedItem is StackItem { Frame.Line: { } line }) GoTo(line.Path, line.Line, 1);
    }

    // ---- Menus enabled by mode ----

    private void UpdateDebugMenus()
    {
        bool design = Mode == DebugMode.Design, paused = Mode == DebugMode.Paused;
        bool running = (session?.Running ?? false) && !paused;      // a Hopper program paused on hvmd: the board runs on, waiting
        StartMenu.Header = paused ? "_Continue" : "_Start Debugging";
        bool real = RealBoard.IsVisible && !hopperMode;                 // the console is the real board's: nothing to run but a Hopper program
        StartMenu.IsEnabled = (design || paused) && !real;
        StartFreeMenu.IsEnabled = !real;
        StopMenu.IsEnabled = RestartMenu.IsEnabled = !design;
        BreakMenu.IsEnabled = running || hopperRemote is { Active: true, Stopped: false };
        StepIntoMenu.IsEnabled = StepOverMenu.IsEnabled = (design || paused) && !real;
        StepOutMenu.IsEnabled = paused;
        RunToCursorMenu.IsEnabled = (design || paused) && !real;
        ResetMenu.IsEnabled = NmiMenu.IsEnabled = PowerMenu.IsEnabled = session != null;
        CopyToBoardMenu.IsEnabled = running;
        InstallBinMenu.IsEnabled = InstallUsrMenu.IsEnabled = running && session!.HasCard;
        RealBoardMenu.IsEnabled = design;
        if (design) SetStatus(lastBuild == null ? "Ready." : $"Ready. Last build: {Path.GetFileName(lastProgram)}.");
        else if (running) SetStatus(cardInstall != null && cardInstall.Running ? cardInstall.Progress + "…"
            : uploader != null && !uploader.Finished
            ? (copyDescription != null ? $"Copying {copyDescription}…" : $"Uploading {uploader.FileName} to the BIOS…")
            : Mode == DebugMode.RunningFree ? "Running (without debugging). Shift+F5 stops." : "Running. Ctrl+Alt+Break breaks, Shift+F5 stops.");
    }
}
