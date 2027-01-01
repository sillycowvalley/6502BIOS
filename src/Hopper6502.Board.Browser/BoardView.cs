using System.Runtime.InteropServices.JavaScript;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Shapes;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The board page, three columns: the contents on the left (the infosheets in groups, a link to
/// the IDE, the YouTube playlist), the chosen sheet in the middle (<see cref="SheetView"/>), and
/// the machine on the right: its controls, the console and a monitor panel. The board runs here,
/// from the page's timer, at 16 MHz (BoardRelease.ClockHz) unless Flat out is chosen.
/// </summary>
public sealed class BoardView : UserControl
{
    /// <summary>
    /// The contents, by group: an infosheet (a .png in sheets/, shown in the middle), a document
    /// (a page in docs/, DocPage, opened in a tab of its own) or a file to download (files/). Everything is served from
    /// the page's own site: the repository is private.
    /// </summary>
    public static readonly (string Group, (string Title, string Target)[] Entries)[] Groups =
    {
        ("Hopper 6502 SBC", new[]
        {
            ("The board", "Board_Quick_Reference.png"),
            ("Memory map", "Memory_Quick_Reference.png"),
            ("65C02", "65C02_Quick_Reference.png"),
        }),
        ("Build your own board", new[]
        {
            ("Kitchen sink (zip)", KitchenSink),
            ("Bring-up guide", "HopperSBCv2_Bring_Up_Cheat_Sheet.png"),
            ("Parts list (PDF)", "files/HopperSBCv2_BOM.pdf"),
            ("Schematic (PDF)", "files/HopperSBCv2.pdf"),
            ("Gerbers (zip)", "files/HopperSBCv2.zip"),
            ("Decoder GAL", "HopperSBCv2_Decoder_GAL.png"),
            ("Wait state GAL", "HopperSBCv2_Wait_State_GAL.png"),
            ("GAL files (zip)", "files/hopper-gal.zip"),
            ("Bring-up ROMs (zip)", "files/hopper-bringup-roms.zip"),
            ("BIOS, 14.7456 MHz (.bin)", "files/hopper-bios-14mhz.bin"),
            ("BIOS, 16 MHz (.bin)", "files/hopper-bios-16mhz.bin"),
            ("BIOS, 10 MHz (.bin)", "files/hopper-bios-10mhz.bin"),
            ("BIOS, 8 MHz (.bin)", "files/hopper-bios-8mhz.bin"),
            ("EasyEDA source", "files/HopperSBCv2.epro2"),
        }),
        ("BIOS", new[]
        {
            ("Using the BIOS", "BIOS_Usage_Quick_Reference.png"),
            ("Commands", "Commands_Quick_Reference.png"),
            ("File system", "File_System_Quick_Reference.png"),
            ("System calls", "BIOS_API_Quick_Reference.png"),
        }),
        ("Programming", new[]
        {
            ("Applets", "Applets_Quick_Reference.png"),
            ("edit", "EDIT_Quick_Reference.png"),
            ("C compiler", "C_Compiler_Quick_Reference.png"),
            ("VM and vasm", "VM_Quick_Reference.png"),
            ("Folio", "Folio_Quick_Reference.png"),
            ("asm on the board", "Board_Assembler_Quick_Reference.png"),
            ("Integer BASIC", "Integer_BASIC_Quick_Reference.png"),
            ("GIBL", "GIBL_Quick_Reference.png"),
            ("Pascal compiler", "Pascal_Quick_Reference.png"),
            ("Pascal-P4", "Pascal_P4_Quick_Reference.png"),
            ("turbo", "Turbo_Quick_Reference.png"),
            ("Hopper Assembly", "Hopper_Assembly_Quick_Reference.png"),
        }),
        ("Benchmarks", new[]
        {
            ("Sieve", "Sieve_History.png"),
            ("Interface Age", "InterfaceAge_History.png"),
            ("C compilers", "C_Compilers_Shootout.png"),
        }),
        ("Documentation", new[]
        {
            ("cc: C on the board", "docs/cc.html"),
            ("The C language", "docs/c.html"),
            ("asm: assembly", "docs/asm.html"),
            ("BIOS system calls", "docs/api.html"),
            ("The shell", "docs/shell.html"),
        }),
    };

    /// <summary>Everything in Build your own board, in one zip.</summary>
    private const string KitchenSink = "files/hopper-kitchen-sink.zip";

    /// <summary>The sheet a first visit opens.</summary>
    public const string FirstSheet = "BIOS_Usage_Quick_Reference.png";

    /// <summary>The Hopper 6502 videos.</summary>
    public const string Playlist = "https://www.youtube.com/playlist?list=PLBRFIcZ88VKU";

    // the page's colours (Reggie-16's)
    private static readonly IBrush Paper = Brush("#F4F2EE"), Contents = Brush("#2B2F36"), ContentsText = Brush("#D8DCE2"),
        Muted = Brush("#8C96A3"), Hover = Brush("#3A404A"), Chosen = Brush("#4A6FA5"), MachineBack = Brush("#1F2227"),
        ButtonBorder = Brush("#B8B4AC"), Panel = Brush("#2E333B"), PanelBorder = Brush("#3A4049"), Changed = Brush("#FFD54F"),
        Danger = Brush("#C62828"), Navy = Brush("#0F1B2D"), NavyBorder = Brush("#34507A"), Gold = Brush("#FDE68A");

    // the longest a tick runs the board, so the page still draws and takes keys (as the IDE in the browser)
    private static readonly TimeSpan EmulatorBudget = TimeSpan.FromMilliseconds(40);

    private readonly BoardDrive drive;
    private readonly EmulatorSession session;
    private readonly BoardConsoles consoles;
    private readonly TerminalView terminal = new() { Margin = new Thickness(6), ShowStatus = false };

    /// <summary>The console's mode, VT100 or Reggie (and ^C BREAK), in the chip under it.</summary>
    private readonly TextBlock modeText = Text("VT100", 12, Muted);
    private readonly SheetView sheetView = new();
    private readonly TextBlock zoomText = new() { Width = 46, VerticalAlignment = VerticalAlignment.Center, Foreground = Brush("#55524C") };
    private readonly Dictionary<string, Bitmap> bitmaps = new();
    private readonly Dictionary<string, Border> sheetItems = new();
    private readonly HttpClient http = new();
    private readonly Border confirm;
    private Border newerRelease = new();
    private readonly TextBlock status = Text("", 13, Muted);
    private readonly TextBlock rate = Text("", 14, ContentsText), times = Text("", 14, ContentsText), core = Text("", 14, ContentsText);
    private readonly TextBlock clocks = Mono(""), machineTime = Mono(""), cardWrites = Mono(""), driveFree = Mono("");
    private readonly Dictionary<string, TextBlock> registers = new();
    private readonly Dictionary<char, Border> flags = new();
    private readonly Border pauseChip, runChip, clockChip, flatChip;
    private string? currentSheet;
    private CpuSnapshot lastShown;
    private int savedWrites;
    private bool saving;
    private DateTime lastSaveCheck, lastMonitor;
    private long monitorCycles;
    private double busyMs, monitorBusy;

    public BoardView(BoardDrive drive)
    {
        this.drive = drive;
        http.BaseAddress = PageAddress();
        session = new EmulatorSession(clockHz: BoardRelease.ClockHz, ownThread: false) { RandomRam = true };
        session.LoadRom(drive.Rom, drive.RomOrigin);
        session.LoadCardImage(drive.Card);
        savedWrites = drive.FirstVisit ? -1 : 0;                     // a first visit keeps the release card at once
        session.Reset();
        session.Run();

        consoles = new BoardConsoles(session.Send, WriteReal, () => showingReal, () => realInstall is { Running: true });
        terminal.Model = emulatedConsole;
        terminal.Send += consoles.Send;
        terminal.BreakRequested += () =>
        {
            if (!showingReal) session.SendBreak();
            else if (realInstall is not { Running: true }) realLink?.SendBreak();
        };
        emulatedConsole.Reply += text => session.Send(text);
        realConsole.Reply += text => WriteReal(System.Text.Encoding.ASCII.GetBytes(text));
        terminal.CopyRequested += async () =>
        {
            if (TopLevel.GetTopLevel(this)?.Clipboard is { } clipboard) await clipboard.SetTextAsync(terminal.SelectedText);
            terminal.ClearSelection();
        };
        terminal.PasteRequested += Paste;
        AddHandler(PointerPressedEvent, OnPagePointerPressed, Avalonia.Interactivity.RoutingStrategies.Tunnel);

        (pauseChip, runChip) = (Chip("Pause", TogglePause), Chip("Reset", OnReset));
        (clockChip, flatChip) = (Chip($"{HopperSbcV2.Megahertz(BoardRelease.ClockHz)} MHz", () => SetFlatOut(false)), Chip("Flat out", () => SetFlatOut(true)));
        confirm = ConfirmPanel();

        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("230,*,Auto") };
        var contents = ContentsPane();
        var sheets = SheetPane();
        var machine = MachinePane();
        Grid.SetColumn(sheets, 1);
        Grid.SetColumn(machine, 2);
        grid.Children.Add(contents);
        grid.Children.Add(sheets);
        grid.Children.Add(machine);
        Content = grid;
        Background = Paper;

        status.Text = !drive.Kept ? "This browser keeps nothing: your files last until the page closes."
            : drive.FirstVisit ? "A fresh drive, kept in this browser."
            : "Your drive, kept in this browser.";
        ShowSheet(FirstSheet);
        UpdateChips();
        var timer = new DispatcherTimer(TimeSpan.FromMilliseconds(15), DispatcherPriority.Background, OnTick);
        timer.Start();
        AttachedToVisualTree += (_, _) => terminal.Focus();
        _ = ConsoleMarker.FollowAsync(terminal);
        _ = PageKeys.WatchAsync((code, modifiers) => BrowserKeys.BoardPagePasses(code, modifiers, terminal.IsFocused));
    }

    // ---- Building the page ----

    private static IBrush Brush(string colour) => new SolidColorBrush(Color.Parse(colour));

    private static TextBlock Text(string text, double size, IBrush colour, FontWeight weight = FontWeight.Normal) =>
        new() { Text = text, FontSize = size, Foreground = colour, FontWeight = weight, VerticalAlignment = VerticalAlignment.Center };

    private static TextBlock Mono(string text) =>
        new() { Text = text, FontFamily = Fonts.Code, FontSize = 14, Foreground = ContentsText, VerticalAlignment = VerticalAlignment.Center };

    /// <summary>A flat button as Reggie-16's: white with a grey border, blue when chosen.</summary>
    private static Border Chip(string text, Action click, double size = 14)
    {
        var label = new TextBlock { Text = text, FontSize = size, Foreground = Brushes.Black, VerticalAlignment = VerticalAlignment.Center };
        var chip = new Border
        {
            Child = label,
            Background = Brushes.White,
            BorderBrush = ButtonBorder,
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(4),
            Padding = new Thickness(11, 4),
            Cursor = new Cursor(StandardCursorType.Hand),
        };
        OnClick(chip, click);
        return chip;
    }

    private static void SetChosen(Border chip, bool chosen)
    {
        chip.Background = chosen ? Chosen : Brushes.White;
        chip.BorderBrush = chosen ? Chosen : ButtonBorder;
        if (chip.Child is TextBlock label) label.Foreground = chosen ? Brushes.White : Brushes.Black;
    }

    /// <summary>
    /// Runs an action on a click: a press and a release over the same control. Acting on the
    /// press let a link open a tab before the release, so the page never saw it, kept the pointer
    /// captured by that link, and sent the next click (on Refresh, say) to the link again.
    /// </summary>
    private static void OnClick(Control control, Action click)
    {
        bool pressed = false;
        control.PointerPressed += (_, e) =>
        {
            if (!e.GetCurrentPoint(control).Properties.IsLeftButtonPressed) return;
            pressed = true;
            e.Handled = true;
        };
        control.PointerReleased += (_, e) =>
        {
            if (!pressed) return;
            pressed = false;
            e.Pointer.Capture(null);
            e.Handled = true;
            if (new Rect(control.Bounds.Size).Contains(e.GetPosition(control))) click();
        };
        control.PointerCaptureLost += (_, _) => pressed = false;
    }

    /// <summary>Chips joined into one row, as a segmented button.</summary>
    private static StackPanel Joined(params Border[] chips)
    {
        for (int i = 0; i < chips.Length; i++)
        {
            chips[i].CornerRadius = new CornerRadius(i == 0 ? 4 : 0, i == chips.Length - 1 ? 4 : 0, i == chips.Length - 1 ? 4 : 0, i == 0 ? 4 : 0);
            if (i > 0) chips[i].Margin = new Thickness(-1, 0, 0, 0);
        }
        var row = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var chip in chips) row.Children.Add(chip);
        return row;
    }

    private Control ContentsPane()
    {
        var list = new StackPanel { Margin = new Thickness(10, 0, 10, 12) };
        list.Children.Add(new TextBlock
        {
            Text = "Hopper 6502 SBC, BIOS and applets",
            FontSize = 19, FontWeight = FontWeight.Bold, Foreground = Brushes.White, TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 14, 0, 4),
        });
        foreach (var (group, entries) in Groups)
        {
            list.Children.Add(Heading(group));
            if (entries[0].Target == KitchenSink)
            {
                list.Children.Add(Tree(entries[0].Title, entries.Skip(1).Select(EntryItem).ToList()));
                continue;
            }
            foreach (var entry in entries) list.Children.Add(EntryItem(entry));
            if (group == Groups[0].Group) list.Children.Add(PlaylistTile());
        }
        return new Border
        {
            Background = Contents,
            Child = new ScrollViewer { Content = list, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled },
        };
    }

    /// <summary>An entry of the contents: a sheet shows in the middle; a document opens in a tab; a file downloads.</summary>
    private Border EntryItem((string Title, string Target) entry)
    {
        var (title, target) = entry;
        if (target.EndsWith(".png", StringComparison.Ordinal))
        {
            var sheet = Item(title, () => ShowSheet(target));
            sheetItems[target] = sheet;
            return sheet;
        }
        if (target.EndsWith(".html", StringComparison.Ordinal))
        {
            var page = Item(title + "  ↗", () => Open(new Uri(http.BaseAddress!, target)));
            ToolTip.SetTip(page, "Opens in a new tab");
            return page;
        }
        var item = Item(title + "  ↓", () => Download(target));
        ToolTip.SetTip(item, "Download");
        return item;
    }

    /// <summary>
    /// The kitchen sink as the root of a tree: its name downloads everything in one zip, the
    /// arrow folds and unfolds its branches (the same files one at a time), with a line down
    /// their left as a tree's.
    /// </summary>
    private Control Tree(string title, List<Border> branches)
    {
        var arrow = new Avalonia.Controls.Shapes.Path
        {
            Data = Geometry.Parse("M0,0 L9,0 L4.5,6 Z"), Fill = Muted, Width = 9, Height = 6, Margin = new Thickness(0, 0, 9, 0),
            VerticalAlignment = VerticalAlignment.Center, RenderTransform = new RotateTransform(0),
        };
        var fold = new Border { Child = arrow, Background = Brushes.Transparent, Cursor = new Cursor(StandardCursorType.Hand), Padding = new Thickness(4, 4, 0, 4) };
        var root = Item(title + "  ↓", () => Download(KitchenSink));
        ToolTip.SetTip(root, "Everything below in one download");
        var children = new StackPanel();
        foreach (var branch in branches)
        {
            if (branch.Child is TextBlock text) text.FontSize = 12.5;   // the zip's parts, a size down
            branch.Padding = new Thickness(6, 3);
            children.Children.Add(branch);
        }
        var under = new Border
        {
            Child = children, BorderBrush = PanelBorder, BorderThickness = new Thickness(1, 0, 0, 0),
            Margin = new Thickness(13, 0, 0, 4), Padding = new Thickness(14, 0, 0, 0),
        };
        OnClick(fold, () =>
        {
            under.IsVisible = !under.IsVisible;
            arrow.RenderTransform = new RotateTransform(under.IsVisible ? 0 : -90);
        });
        var top = new DockPanel();
        DockPanel.SetDock(fold, Dock.Left);
        top.Children.Add(fold);
        top.Children.Add(root);
        return new StackPanel { Children = { top, under } };
    }

    private static TextBlock Heading(string text) =>
        new() { Text = text.ToUpperInvariant(), FontSize = 11.5, FontWeight = FontWeight.SemiBold, Foreground = Muted, LetterSpacing = 0.8, Margin = new Thickness(0, 16, 0, 3) };

    private static Border Item(string text, Action click)
    {
        var item = new Border
        {
            Child = new TextBlock { Text = text, FontSize = 13.5, Foreground = ContentsText },
            Padding = new Thickness(8, 3),
            CornerRadius = new CornerRadius(3),
            Background = Brushes.Transparent,
            Cursor = new Cursor(StandardCursorType.Hand),
        };
        item.PointerEntered += (_, _) => { if (item.Tag == null) item.Background = Hover; };
        item.PointerExited += (_, _) => { if (item.Tag == null) item.Background = Brushes.Transparent; };
        OnClick(item, click);
        return item;
    }

    /// <summary>The tile at the foot of the contents that opens the YouTube playlist.</summary>
    private Control PlaylistTile()
    {
        var chip = new Border
        {
            Background = Brush("#1D2D47"), BorderBrush = NavyBorder, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(12),
            Padding = new Thickness(9, 2), HorizontalAlignment = HorizontalAlignment.Left,
            Child = ChipText(),
        };
        Bitmap? photo = null;
        try { photo = new Bitmap(AssetLoader.Open(new Uri("avares://Hopper6502.Board.Browser/Assets/board-photo.jpg"))); } catch (Exception) { }
        var play = new Border
        {
            Width = 48, Height = 34, CornerRadius = new CornerRadius(9), Background = Brush("#FF4B3A"),
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
            Child = new Avalonia.Controls.Shapes.Path { Data = Geometry.Parse("M0,0 L13,7.5 L0,15 Z"), Fill = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(3, 0, 0, 0) },
        };
        var picture = new Border
        {
            Height = 140, CornerRadius = new CornerRadius(6), ClipToBounds = true, Margin = new Thickness(0, 8, 0, 0), Background = Navy,
            Child = new Panel { Children = { new Image { Source = photo, Stretch = Stretch.UniformToFill }, play } },
        };
        var caption = new StackPanel
        {
            Margin = new Thickness(0, 7, 0, 0),
            Children = { Text("Watch on YouTube", 14, Gold, FontWeight.Bold), Text("The Hopper 6502 playlist", 12, Brush("#B9C6DC")) },
        };
        var tile = new Border
        {
            Margin = new Thickness(0, 16, 0, 0), Padding = new Thickness(10), Background = Navy, BorderBrush = NavyBorder,
            BorderThickness = new Thickness(2), CornerRadius = new CornerRadius(8), Cursor = new Cursor(StandardCursorType.Hand),
            Child = new StackPanel { Children = { chip, picture, caption } },
        };
        tile.PointerEntered += (_, _) => tile.BorderBrush = Brush("#FF4B3A");
        tile.PointerExited += (_, _) => tile.BorderBrush = NavyBorder;
        OnClick(tile, () => Open(new Uri(Playlist)));
        ToolTip.SetTip(tile, "The Hopper 6502 videos on YouTube, in a tab of their own");
        return tile;
    }

    private static TextBlock ChipText()
    {
        var text = new TextBlock { FontSize = 11.5, FontWeight = FontWeight.Bold };
        text.Inlines!.Add(new Avalonia.Controls.Documents.Run("HOPPER 6502") { Foreground = Brushes.White });
        text.Inlines.Add(new Avalonia.Controls.Documents.Run(" + ") { Foreground = Gold });
        text.Inlines.Add(new Avalonia.Controls.Documents.Run("BIOS") { Foreground = Brushes.White });
        return text;
    }

    private Control SheetPane()
    {
        var fit = Chip("Fit", () => sheetView.Fit());
        var hint = Text("wheel or pinch to zoom · drag to move · double-click to fit", 13, Brush("#8A8780"));
        var newTab = new Border
        {
            Padding = new Thickness(5), CornerRadius = new CornerRadius(4), Background = Brushes.Transparent, Cursor = new Cursor(StandardCursorType.Hand),
            HorizontalAlignment = HorizontalAlignment.Right,
            Child = new Avalonia.Controls.Shapes.Path
            {
                Data = Geometry.Parse("M10,2 H16 V8 M16,2 L8,10 M14,11 V16 H2 V4 H7"),
                Stroke = Chosen, StrokeThickness = 1.8, StrokeLineCap = PenLineCap.Round, StrokeJoin = PenLineJoin.Round, Width = 18, Height = 18,
            },
        };
        newTab.PointerEntered += (_, _) => newTab.Background = Brush("#E2DDD3");
        newTab.PointerExited += (_, _) => newTab.Background = Brushes.Transparent;
        OnClick(newTab, () => { if (currentSheet != null) Open(new Uri(http.BaseAddress!, "sheets/" + currentSheet)); });
        ToolTip.SetTip(newTab, "Open the sheet in a tab of its own");
        var bar = new DockPanel { Margin = new Thickness(12, 8), LastChildFill = false };
        var left = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12, Children = { fit, zoomText, hint } };
        DockPanel.SetDock(left, Dock.Left);
        DockPanel.SetDock(newTab, Dock.Right);
        bar.Children.Add(left);
        bar.Children.Add(newTab);
        sheetView.ZoomChanged += () => zoomText.Text = $"{Math.Round(sheetView.Zoom * 100)}%";
        var pane = new DockPanel { ClipToBounds = true, MinWidth = 160, Background = Paper };
        DockPanel.SetDock(bar, Dock.Top);
        pane.Children.Add(bar);
        pane.Children.Add(sheetView);
        return pane;
    }

    private Control MachinePane()
    {
        var refresh = Chip("Refresh", OnRefresh);
        ToolTip.SetTip(refresh, "Puts this release's /bin and /usr on the drive. Your own files stay.");
        var pave = Chip("Pave over", () => ShowConfirm(true));
        ToolTip.SetTip(pave, "Wipes the drive back to a fresh one: your own files are lost.");
        emulatorControls.Children.Add(Joined(pauseChip, runChip));
        emulatorControls.Children.Add(Joined(clockChip, flatChip));
        consoleChoice.Children.Add(Joined(emulatedChip, realChip));
        var right = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10, Children = { consoleChoice, connectSlot } };
        var controls = new DockPanel { LastChildFill = false };
        DockPanel.SetDock(emulatorControls, Dock.Left);
        DockPanel.SetDock(right, Dock.Right);
        controls.Children.Add(emulatorControls);
        controls.Children.Add(right);
        driveRow.Children.Add(Text("Drive: kept in this browser", 14, Muted));
        driveRow.Children.Add(refresh);
        driveRow.Children.Add(pave);
        realButtons.Children.Add(Text("Your board's card:", 14, RealBoard));
        var noticeRefresh = Chip("Refresh", OnRefresh, 13);
        newerRelease = new Border
        {
            Margin = new Thickness(0, 10, 0, 0), Padding = new Thickness(10, 5), CornerRadius = new CornerRadius(4),
            Background = Brush("#3A3320"), BorderBrush = Brush("#C9A227"), BorderThickness = new Thickness(1),
            IsVisible = drive.Stamp.NewerRelease, HorizontalAlignment = HorizontalAlignment.Left,
            Child = new StackPanel
            {
                Orientation = Orientation.Horizontal, Spacing = 10,
                Children = { Text("A newer release is out: Refresh updates /bin and /usr (your files are kept).", 13.5, Gold), noticeRefresh },
            },
        };
        screen.Child = terminal;
        var termBar = new DockPanel { Margin = new Thickness(0, 5, 0, 0) };
        screen.SizeChanged += (_, e) => termBar.MaxWidth = e.NewSize.Width;      // a long status wraps under the console, never widens the pane
        var vt = new Border
        {
            Background = Panel, BorderBrush = PanelBorder, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(3), Padding = new Thickness(8, 1),
            Child = modeText,
        };
        DockPanel.SetDock(vt, Dock.Right);
        status.TextWrapping = TextWrapping.Wrap;
        termBar.Children.Add(vt);
        termBar.Children.Add(status);

        // Each view's rows share a cell with the other's, so switching never moves the console.
        var stack = new StackPanel { Margin = new Thickness(14, 12, 14, 12), Children = { controls, Shared(driveRow, realButtons), newerRelease, screen, termBar, Shared(monitorPanel, RealBoardPanel()) } };
        return new Border
        {
            Background = MachineBack,
            ClipToBounds = true,
            Child = new Panel { Children = { new ScrollViewer { Content = stack, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled }, confirm } },
        };
    }

    // ---- The console: the emulated board's, or your own board's once it is connected ----

    private readonly TerminalModel emulatedConsole = new(), realConsole = new();
    /// <summary>The console's switch, Emulated board | Your board, at the top beside Disconnect while connected.</summary>
    private readonly StackPanel consoleChoice = new() { Orientation = Orientation.Horizontal, IsVisible = false };

    /// <summary>Pause, Reset, 16 MHz, Flat out: the emulated board's, hidden while the console shows yours.</summary>
    private readonly StackPanel emulatorControls = new() { Orientation = Orientation.Horizontal, Spacing = 10 };
    private Border? emulatedChipField, realChipField;
    private Border emulatedChip => emulatedChipField ??= Chip("Emulated board", () => ShowConsole(real: false), 13);
    private Border realChip => realChipField ??= Chip("Your board", () => ShowConsole(real: true), 13);
    private bool showingReal;

    /// <summary>The console's frame: blue for the emulated board, pale orange for your own.</summary>
    private readonly Border screen = new()
    {
        Background = Brush("#0C0C0C"), BorderBrush = Chosen, BorderThickness = new Thickness(2), CornerRadius = new CornerRadius(4),
        Margin = new Thickness(0, 10, 0, 0), HorizontalAlignment = HorizontalAlignment.Left,
    };

    /// <summary>Your own board's colour: the console's frame and the chosen "Your board" while it shows.</summary>
    private static readonly IBrush RealBoard = Brush("#F2A65A");

    /// <summary>Shows a board's console: keys go to the board shown, and the other keeps running.</summary>
    private void ShowConsole(bool real)
    {
        showingReal = real && realLink != null;
        terminal.Model = showingReal ? realConsole : emulatedConsole;
        terminal.ClearSelection();
        terminal.InvalidateVisual();
        consoleChoice.IsVisible = realLink != null;
        SetChosen(emulatedChip, !showingReal);
        SetChosen(realChip, showingReal);
        if (showingReal)
        {
            realChip.Background = RealBoard;
            realChip.BorderBrush = RealBoard;
            ((TextBlock)realChip.Child!).Foreground = Brushes.Black;
        }
        screen.BorderBrush = showingReal ? RealBoard : Chosen;
        ShowPanels();
        terminal.Focus();
    }

    /// <summary>Pastes the clipboard into the board the console shows, or says why the browser would not give it.</summary>
    private async void Paste()
    {
        var clipboard = TopLevel.GetTopLevel(this)?.Clipboard;
        string? problem = await consoles.PasteAsync(clipboard == null ? null : clipboard.GetTextAsync, terminal.Model.Extended);
        if (problem != null) (showingReal ? realStatus : status).Text = problem;
    }

    /// <summary>
    /// A right-click anywhere on the page does what it does in the console that shows (copies its
    /// selection, or pastes when there is none) and gives it the keys.
    /// Over the console the console decides (it copies or pastes, Shift+right opens its menu, or the program
    /// has the mouse); elsewhere Shift+right does nothing.
    /// </summary>
    private void OnPagePointerPressed(object? sender, PointerPressedEventArgs e)
    {
        if (!e.GetCurrentPoint(this).Properties.IsRightButtonPressed) return;
        if (e.Source is Visual source && (source == terminal || terminal.IsVisualAncestorOf(source))) return;
        e.Handled = true;
        if ((e.KeyModifiers & KeyModifiers.Shift) != 0) return;
        terminal.Focus();
        terminal.CopyOrPaste();
    }

    // ---- The real board: Install /bin and Install /usr over Web Serial ----

    private ISerialLink? realLink;
    private ReceiveInstall? realInstall;
    private string realWhat = "";
    private readonly TextBlock realStatus = new() { FontSize = 13.5, Foreground = ContentsText, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 8, 0, 0) };
    private readonly StackPanel realButtons = new() { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new Thickness(0, 10, 0, 0), Opacity = 0, IsHitTestVisible = false };
    private readonly StackPanel driveRow = new() { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new Thickness(0, 10, 0, 0) };

    /// <summary>
    /// Your own board on its USB serial port (Web Serial, Chrome and Edge): Install /bin and
    /// Install /usr from this release, as the IDE's Real Board Console does (ReleaseInstall).
    /// </summary>
    private readonly Border connectSlot = new();
    private Border realPanel = new();
    private Control? monitorField;
    private Control monitorPanel => monitorField ??= MonitorPanel();

    /// <summary>
    /// Your own board, once connected (Connect is at the top right): Install /bin and Install
    /// /usr from this release, in place of the emulator's monitor, so it all fits without
    /// scrolling.
    /// </summary>
    private Control RealBoardPanel()
    {
        var title = Text("YOUR BOARD (USB SERIAL)", 11.5, RealBoard, FontWeight.SemiBold);
        var help = new TextBlock
        {
            Text = "Fill its card from this release with the buttons above the console: Install /bin, then Install /usr (your files on it stay). The board at its prompt, the card formatted.",
            FontSize = 13, Foreground = Muted, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 6, 0, 0), MaxWidth = 640, HorizontalAlignment = HorizontalAlignment.Left,
        };
        realPanel = new Border
        {
            Margin = new Thickness(0, 10, 0, 0), Padding = new Thickness(14, 8), Background = Brush("#262A31"),
            BorderBrush = RealBoard, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(4),
            Child = new StackPanel { Children = { title, help, realStatus } },
            Opacity = 0, IsHitTestVisible = false,
        };
        ShowRealButtons();
        return realPanel;
    }

    private void ShowRealButtons()
    {
        while (realButtons.Children.Count > 1) realButtons.Children.RemoveAt(1);   // the label stays
        bool connected = realLink != null;
        ShowPanels();
        if (!WebSerialLink.Available)
        {
            var note = Text("Connect a board: Chrome or Edge", 13, Muted);
            ToolTip.SetTip(note, "This browser cannot reach a serial port (Web Serial): use Chrome or Edge on a computer.");
            connectSlot.Child = note;
            return;
        }
        if (!connected)
        {
            var connect = Chip("Connect", () => _ = ConnectReal());
            ToolTip.SetTip(connect, "Your own board on its USB serial port: the console becomes its.");
            connectSlot.Child = connect;
            return;
        }
        var disconnect = Chip("Disconnect", DisconnectReal);
        disconnect.Background = RealBoard;
        disconnect.BorderBrush = RealBoard;
        connectSlot.Child = disconnect;
        if (realInstall is not { Running: true })
        {
            realButtons.Children.Add(Chip("Install /bin", () => StartReal("/bin")));
            realButtons.Children.Add(Chip("Install /usr", () => StartReal("/usr")));
        }
        else realButtons.Children.Add(Text("installing…", 14, Muted));
    }

    /// <summary>
    /// What sits round the console follows the machine it shows: the emulated board's drive row
    /// (Refresh, Pave over, the newer-release notice), status line and monitor, or your board's Install row
    /// and transfer panel.
    /// </summary>
    private void ShowPanels()
    {
        Show(driveRow, !showingReal);
        Show(emulatorControls, !showingReal);
        newerRelease.IsVisible = drive.Stamp.NewerRelease;
        Show(newerRelease, !showingReal);
        Show(monitorPanel, !showingReal);
        Show(status, !showingReal);                                      // the emulated drive's news
        Show(realButtons, showingReal);
        Show(realPanel, showingReal);
    }

    /// <summary>
    /// Shows or hides a part of one view without taking it out of the layout: it keeps its place,
    /// so the two views are the same size and the console stays put when you switch.
    /// </summary>
    private static void Show(Control part, bool shown)
    {
        part.Opacity = shown ? 1 : 0;
        part.IsHitTestVisible = shown;
    }

    /// <summary>Two parts in one cell, the emulated board's and yours: the cell is the taller one's height.</summary>
    private static Grid Shared(Control emulated, Control real)
    {
        emulated.VerticalAlignment = VerticalAlignment.Top;
        real.VerticalAlignment = VerticalAlignment.Top;
        return new Grid { Children = { emulated, real } };
    }

    private async Task ConnectReal()
    {
        try
        {
            realLink = await WebSerialLink.OpenAsync(HopperSbcV2.BaudRate);
            realLink.Received += OnRealReceived;
            realConsole.Clear();
            ShowConsole(real: true);
            WriteReal("\r"u8.ToArray());                                   // a fresh prompt to show
            realStatus.Text = "Connected. Install /bin first (Install /usr needs its mkdir and receive).";
        }
        catch (OperationCanceledException)
        {
            status.Text = "No port chosen.";
        }
        catch (IOException ex)
        {
            status.Text = $"The port did not open: {ex.Message}";
        }
        ShowRealButtons();
    }

    private void DisconnectReal()
    {
        realLink?.Dispose();
        realLink = null;
        realInstall = null;
        status.Text = "Disconnected: the console is the emulated board's again.";
        ShowConsole(real: false);
        ShowRealButtons();
    }

    private void StartReal(string what)
    {
        if (realLink == null) return;
        var card = drive.ReleaseCard();
        realInstall = what == "/bin" ? ReleaseInstall.Bin(card) : ReleaseInstall.Usr(card);
        realWhat = what;
        if (realInstall == null)
        {
            realStatus.Text = "This release has no /bin/receive to install with.";
            return;
        }
        WriteReal(realInstall.Start());
        realStatus.Text = realInstall.Progress + "…";
        ShowRealButtons();
    }

    private void OnRealReceived(byte[] bytes)
    {
        realConsole.Feed(bytes);
        if (realInstall is not { Running: true } install) return;
        foreach (byte b in bytes)
        {
            WriteReal(install.OnReceived(b));
            if (!install.Running) break;
        }
        if (install.Running)
        {
            realStatus.Text = install.Progress + "…";
            return;
        }
        int count = install.Installed + (realWhat == "/bin" ? 1 : 0);                   // /bin: receive went first, with hex
        realStatus.Text = install.Error == null ? $"Installed {count} {(realWhat == "/bin" ? "programs" : "files")} in {realWhat}." : $"Install {realWhat} stopped: {install.Error}";
        ShowRealButtons();
    }

    private void WriteReal(byte[] bytes)
    {
        if (bytes.Length == 0 || realLink == null) return;
        try
        {
            realLink.Write(bytes);
        }
        catch (IOException ex)
        {
            status.Text = $"The port failed: {ex.Message}. The console is the emulated board's again.";
            realLink.Dispose();
            realLink = null;
            realInstall = null;
            ShowConsole(real: false);
            ShowRealButtons();
        }
    }

    /// <summary>The monitor: the board's speed, its time, the drive, and the CPU's registers and flags.</summary>
    private Control MonitorPanel()
    {
        var speedRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 26, Children = { rate, times, core } };
        var counts = new Grid { ColumnDefinitions = new ColumnDefinitions("Auto,Auto,40,Auto,Auto"), RowDefinitions = new RowDefinitions("Auto,Auto"), Margin = new Thickness(0, 6, 0, 0) };
        void Cell(Control c, int row, int col)
        {
            Grid.SetRow(c, row);
            Grid.SetColumn(c, col);
            c.Margin = new Thickness(0, 0, 14, 0);
            counts.Children.Add(c);
        }
        Cell(Text("Clocks", 14, Muted), 0, 0); Cell(clocks, 0, 1);
        Cell(Text("Machine time", 14, Muted), 1, 0); Cell(machineTime, 1, 1);
        Cell(Text("Card writes", 14, Muted), 0, 3); Cell(cardWrites, 0, 3 + 1);
        Cell(Text("Drive free", 14, Muted), 1, 3); Cell(driveFree, 1, 4);

        var flagRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 5, Margin = new Thickness(0, 0, 24, 0), VerticalAlignment = VerticalAlignment.Center };
        foreach (char f in "NV-BDIZC")
        {
            if (f == '-') continue;
            var chip = new Border
            {
                CornerRadius = new CornerRadius(3), Padding = new Thickness(7, 1), Background = Panel,
                Child = new TextBlock { Text = f.ToString(), FontFamily = Fonts.Code, FontSize = 13, Foreground = Brush("#6F7883") },
            };
            flags[f] = chip;
            flagRow.Children.Add(chip);
        }
        var regRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 18, VerticalAlignment = VerticalAlignment.Center };
        foreach (string name in new[] { "A", "X", "Y", "SP", "PC" })
        {
            var value = Mono("");
            registers[name] = value;
            regRow.Children.Add(new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Children = { Text(name, 14, Muted), value } });
        }
        // The flags and the registers share a line (wrapping only in a narrow window), so the
        // monitor stays short and the page keeps a good shape.
        var cpuRow = new WrapPanel { Margin = new Thickness(0, 8, 0, 0), Children = { flagRow, regRow } };
        return new Border
        {
            Margin = new Thickness(0, 10, 0, 0), Padding = new Thickness(14, 8), Background = Brush("#262A31"),
            BorderBrush = PanelBorder, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(4),
            Child = new StackPanel { Children = { speedRow, counts, cpuRow } },
        };
    }

    private Border ConfirmPanel()
    {
        var yes = Chip("Pave over", OnPaveOver);
        yes.Background = Danger;
        yes.BorderBrush = Danger;
        ((TextBlock)yes.Child!).Foreground = Brushes.White;
        var no = Chip("Cancel", () => ShowConfirm(false));
        var box = new StackPanel
        {
            Spacing = 10,
            Margin = new Thickness(18),
            Children =
            {
                Text("Pave over the drive?", 16, Brushes.White, FontWeight.SemiBold),
                new TextBlock { Text = "Your own files are lost. The drive goes back to a fresh one, with /bin and /usr.", TextWrapping = TextWrapping.Wrap, MaxWidth = 300, FontSize = 14, Foreground = ContentsText },
                new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Right, Children = { no, yes } },
            },
        };
        return new Border
        {
            IsVisible = false,
            Background = new SolidColorBrush(Color.FromArgb(0xA0, 0, 0, 0)),
            Child = new Border
            {
                Background = Panel, BorderBrush = Chosen, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(4),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Child = box,
            },
        };
    }

    private static Uri PageAddress()
    {
        try
        {
            string? href = JSHost.GlobalThis.GetPropertyAsJSObject("location")?.GetPropertyAsString("href");
            if (href != null) return new Uri(new Uri(href), ".");
        }
        catch (JSException)
        {
        }
        return new Uri("http://localhost/");
    }

    /// <summary>Downloads a file the site serves (files/), as a link with the download attribute does.</summary>
    private void Download(string target)
    {
        string name = target[(target.LastIndexOf('/') + 1)..];
        if (!PageDownload.Save(new Uri(http.BaseAddress!, target).ToString(), name)) Open(new Uri(http.BaseAddress!, target));
    }

    private async void Open(Uri uri)
    {
        if (TopLevel.GetTopLevel(this)?.Launcher is { } launcher) await launcher.LaunchUriAsync(uri);
    }

    // ---- The board ----

    /// <summary>Runs the board, moves its output to the console, refreshes the monitor, and keeps the card once it has changed.</summary>
    private void OnTick(object? sender, EventArgs e)
    {
        var started = DateTime.UtcNow;
        session.Advance(EmulatorBudget);
        busyMs += (DateTime.UtcNow - started).TotalMilliseconds;
        var bytes = session.TakeOutput();
        if (bytes.Count > 0) emulatedConsole.Feed(bytes);
        terminal.Refresh();
        if (modeText.Text != terminal.ModeText) modeText.Text = terminal.ModeText;
        var now = DateTime.UtcNow;
        if (now - lastMonitor >= TimeSpan.FromMilliseconds(100)) UpdateMonitor(now);
        if (now - lastSaveCheck < TimeSpan.FromSeconds(1)) return;
        lastSaveCheck = now;
        if (!saving && session.CardSectorsWritten != savedWrites) _ = SaveCard();
    }

    private void UpdateMonitor(DateTime now)
    {
        var cpu = session.Snapshot();
        double seconds = (now - lastMonitor).TotalSeconds;
        if (lastMonitor != default && seconds < 5)
        {
            // smoothed over about a second
            double mhz = (cpu.Cycles - monitorCycles) / seconds / 1e6;
            monitorBusy = 0.9 * monitorBusy + 0.1 * Math.Min(1, busyMs / 1000 / seconds);
            SetRate(mhz);
        }
        lastMonitor = now;
        monitorCycles = cpu.Cycles;
        busyMs = 0;
        clocks.Text = $"{cpu.Cycles,14:N0}";
        machineTime.Text = $"{cpu.Cycles / (double)session.ClockHz,12:N2} s";
        cardWrites.Text = $"{session.CardSectorsWritten,8:N0}";
        var header = session.ReadCardSector(0);
        driveFree.Text = header[0] == 'H' && header[1] == 'F' && header[2] == '4' ? $"{(header[5] | header[6] << 8) * 512 / 1048576.0,6:0.0} MB" : "unformatted";
        Show("A", $"{cpu.A:X2}", cpu.A != lastShown.A);
        Show("X", $"{cpu.X:X2}", cpu.X != lastShown.X);
        Show("Y", $"{cpu.Y:X2}", cpu.Y != lastShown.Y);
        Show("SP", $"{cpu.SP:X2}", cpu.SP != lastShown.SP);
        Show("PC", $"{cpu.PC:X4}", false);
        string names = "NV-BDIZC";
        for (int bit = 7; bit >= 0; bit--)
        {
            char f = names[7 - bit];
            if (!flags.TryGetValue(f, out var chip)) continue;
            bool on = (cpu.P & (1 << bit)) != 0;
            chip.Background = on ? Chosen : Panel;
            ((TextBlock)chip.Child!).Foreground = on ? Brushes.White : Brush("#6F7883");
        }
        lastShown = cpu;
    }

    private double shownMhz;

    private void SetRate(double mhz)
    {
        shownMhz = shownMhz == 0 ? mhz : 0.8 * shownMhz + 0.2 * mhz;
        double board = session.ClockHz / 1e6;
        SetBold(rate, $"{shownMhz:0.00}", " MHz");
        SetBold(times, $"{shownMhz / board:0.00}×", $" a {board:0.####} MHz board");
        SetBold(core, "core ", $"{monitorBusy * 100:0}%", " of the time");
    }

    private static void SetBold(TextBlock block, params string[] parts)
    {
        block.Inlines!.Clear();
        for (int i = 0; i < parts.Length; i++)
        {
            bool bold = parts.Length == 3 ? i == 1 : i == 0;
            block.Inlines.Add(new Avalonia.Controls.Documents.Run(parts[i]) { FontWeight = bold ? FontWeight.Bold : FontWeight.Normal, Foreground = bold ? Brushes.White : ContentsText });
        }
    }

    private void Show(string name, string value, bool changed)
    {
        registers[name].Text = value;
        registers[name].Foreground = changed ? Changed : ContentsText;
    }

    private async Task SaveCard()
    {
        saving = true;
        try
        {
            int writes = session.CardSectorsWritten;
            if (await drive.SaveAsync(session.CardSnapshot()) is { } problem)
                status.Text = $"Your drive could not be kept: {problem}";
            savedWrites = writes;
        }
        finally
        {
            saving = false;
        }
    }

    private void UpdateChips()
    {
        SetChosen(pauseChip, !session.Running);
        SetChosen(runChip, false);
        SetChosen(clockChip, !session.FullSpeed);
        SetChosen(flatChip, session.FullSpeed);
    }

    private void TogglePause()
    {
        if (session.Running) session.Pause(); else session.Run();
        UpdateChips();
        terminal.Focus();
    }

    private void OnReset()
    {
        session.Reset();
        if (!session.Running) session.Run();
        UpdateChips();
        terminal.Focus();
    }

    private void SetFlatOut(bool flatOut)
    {
        session.FullSpeed = flatOut;
        UpdateChips();
        terminal.Focus();
    }

    /// <summary>Starts the board again on a card (after Refresh or Pave over) and keeps the card.</summary>
    private void Restart(byte[] card)
    {
        session.Pause();
        session.LoadCardImage(card);
        session.PowerCycle();
        emulatedConsole.Clear();
        session.Run();
        savedWrites = -1;                                                // keep it at the next check
        _ = drive.FilledAsync();                                         // /bin and /usr are this release's now
        ShowPanels();
        UpdateChips();
        terminal.Focus();
    }

    private void OnRefresh()
    {
        var (card, leftOut) = drive.Refresh(session.CardSnapshot());
        Restart(card);
        status.Text = leftOut.Count == 0 ? "Refreshed: /bin and /usr are this release's; your files are kept."
            : $"Refreshed, but these did not fit and are gone: {string.Join(", ", leftOut)}";
    }

    private void OnPaveOver()
    {
        ShowConfirm(false);
        Restart(drive.ReleaseCard());
        status.Text = "Paved over: a fresh drive, with /bin and /usr.";
    }

    private void ShowConfirm(bool show)
    {
        confirm.IsVisible = show;
        if (!show) terminal.Focus();
    }

    // ---- The infosheets ----

    private async void ShowSheet(string file)
    {
        if (currentSheet != null && sheetItems.TryGetValue(currentSheet, out var before))
        {
            before.Tag = null;
            before.Background = Brushes.Transparent;
            ((TextBlock)before.Child!).Foreground = ContentsText;
        }
        currentSheet = file;
        if (sheetItems.TryGetValue(file, out var item))
        {
            item.Tag = "chosen";
            item.Background = Chosen;
            ((TextBlock)item.Child!).Foreground = Brushes.White;
        }
        if (!bitmaps.TryGetValue(file, out var bitmap))
        {
            sheetView.Note = "Loading…";
            sheetView.Sheet = null;
            try
            {
                await using var stream = await http.GetStreamAsync("sheets/" + file);
                using var copy = new MemoryStream();
                await stream.CopyToAsync(copy);
                copy.Position = 0;
                bitmap = new Bitmap(copy);
                bitmaps[file] = bitmap;
            }
            catch (Exception ex) when (ex is HttpRequestException or ArgumentException or InvalidOperationException)
            {
                sheetView.Note = $"The sheet could not be loaded: {ex.Message}";
                sheetView.InvalidateVisual();
                return;
            }
            if (currentSheet != file) return;
        }
        sheetView.Sheet = bitmap;
        terminal.Focus();
    }
}
