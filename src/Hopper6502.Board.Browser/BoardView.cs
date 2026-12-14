using System.Runtime.InteropServices.JavaScript;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The board page: the infosheets on the left (a list to pick one, the sheet fitted to its pane
/// and zoomed with the buttons or Ctrl+wheel), the emulated board's console on the right with
/// Refresh and Pave over above it. The board runs here, from the page's timer, at its own 14 MHz.
/// </summary>
public sealed class BoardView : UserControl
{
    /// <summary>The infosheets the page shows (Docs/Infographics), in the list's order.</summary>
    public static readonly (string Title, string File)[] Sheets =
    {
        ("Using the BIOS", "BIOS_Usage_Quick_Reference.png"),
        ("Applets", "Applets_Quick_Reference.png"),
        ("BIOS system calls", "BIOS_API_Quick_Reference.png"),
        ("Hopper Assembly", "Hopper_Assembly_Quick_Reference.png"),
        ("Memory map", "Memory_Quick_Reference.png"),
        ("The board", "Board_Quick_Reference.png"),
        ("65C02", "65C02_Quick_Reference.png"),
        ("Sieve history", "Sieve_History.png"),
        ("Interface Age history", "InterfaceAge_History.png"),
    };

    // the longest a tick runs the board, so the page still draws and takes keys (as the IDE in the browser)
    private static readonly TimeSpan EmulatorBudget = TimeSpan.FromMilliseconds(40);

    private readonly BoardDrive drive;
    private readonly EmulatorSession session;
    private readonly TerminalView terminal = new() { Margin = new Thickness(6) };
    private readonly TextBlock status = new() { Margin = new Thickness(8, 3), VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis };
    private readonly TextBlock speed = new() { Margin = new Thickness(8, 3), VerticalAlignment = VerticalAlignment.Center };
    private readonly ListBox sheetList = new();
    private readonly ScrollViewer sheetScroller = new() { HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto, VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto };
    private readonly Image sheetImage = new() { Stretch = Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top };
    private readonly TextBlock sheetNote = new() { Margin = new Thickness(12), Foreground = Brushes.DimGray };
    private readonly Dictionary<string, Bitmap> bitmaps = new();
    private readonly Border confirm;
    private readonly HttpClient http = new();
    private double zoom = 1;
    private int savedWrites;
    private bool saving;
    private DateTime lastSaveCheck;

    public BoardView(BoardDrive drive)
    {
        this.drive = drive;
        http.BaseAddress = PageAddress();
        session = new EmulatorSession(BoardModel.V2, ownThread: false);
        session.LoadRom(drive.Rom, drive.RomOrigin);
        session.LoadCardImage(drive.Card);
        savedWrites = drive.FirstVisit ? -1 : 0;                     // a first visit keeps the release card at once
        session.Reset();
        session.Run();

        terminal.Send += bytes => session.Send(bytes);
        terminal.Model.Reply += text => session.Send(text);
        terminal.CopyRequested += async () =>
        {
            if (TopLevel.GetTopLevel(this)?.Clipboard is { } clipboard) await clipboard.SetTextAsync(terminal.SelectedText);
            terminal.ClearSelection();
        };
        terminal.PasteRequested += async () =>
        {
            if (TopLevel.GetTopLevel(this)?.Clipboard is { } clipboard && await clipboard.GetTextAsync() is { Length: > 0 } text)
                session.Send(TerminalModel.PasteBytes(text));
        };

        // ---- the infosheets (left) ----
        sheetList.ItemsSource = Sheets.Select(s => s.Title).ToList();
        sheetList.SelectionChanged += (_, _) => ShowSheet();
        var sheetsHeader = new TextBlock { Text = "Infosheets", FontWeight = FontWeight.SemiBold, Margin = new Thickness(8, 6) };
        var list = new DockPanel { Width = 170 };
        DockPanel.SetDock(sheetsHeader, Dock.Top);
        list.Children.Add(sheetsHeader);
        list.Children.Add(sheetList);

        var fit = Button("Fit", () => SetZoom(1));
        var smaller = Button("−", () => SetZoom(zoom / 1.25));
        var larger = Button("+", () => SetZoom(zoom * 1.25));
        var open = Button("Open in a new tab", OpenSheet);
        var sheetBar = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, Margin = new Thickness(6, 4), Children = { fit, smaller, larger, open } };
        sheetScroller.Content = new Panel { Children = { sheetImage, sheetNote } };
        sheetScroller.SizeChanged += (_, _) => FitImage();
        sheetScroller.AddHandler(PointerWheelChangedEvent, OnSheetWheel, RoutingStrategies.Tunnel);
        sheetScroller.DoubleTapped += (_, _) => SetZoom(1);
        var sheetPane = new DockPanel { ClipToBounds = true, MinWidth = 120 };
        DockPanel.SetDock(sheetBar, Dock.Top);
        sheetPane.Children.Add(sheetBar);
        sheetPane.Children.Add(new Border { BorderBrush = Brushes.SteelBlue, BorderThickness = new Thickness(1, 1, 1, 0), Background = Brushes.White, Child = sheetScroller });

        // ---- the board (right) ----
        var refresh = Button("Refresh", OnRefresh);
        ToolTip.SetTip(refresh, "Puts this release's /bin and /usr on the drive. Your own files stay.");
        var pave = Button("Pave over", () => ShowConfirm(true));
        ToolTip.SetTip(pave, "Wipes the drive back to a fresh one: your own files are lost.");
        var title = new TextBlock { Text = "Hopper 6502 SBC v2", FontWeight = FontWeight.SemiBold, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(4, 0, 12, 0) };
        var boardBar = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, Margin = new Thickness(6, 4), Children = { title, refresh, pave } };
        var statusBar = new DockPanel { Background = new SolidColorBrush(Color.FromRgb(0xDC, 0xE8, 0xF6)) };
        DockPanel.SetDock(speed, Dock.Right);
        statusBar.Children.Add(speed);
        statusBar.Children.Add(status);
        var screen = new Border { Background = Brushes.Black, Child = terminal };

        confirm = ConfirmPanel();
        var boardPane = new DockPanel { ClipToBounds = true };
        DockPanel.SetDock(boardBar, Dock.Top);
        DockPanel.SetDock(statusBar, Dock.Bottom);
        boardPane.Children.Add(boardBar);
        boardPane.Children.Add(statusBar);
        boardPane.Children.Add(new Panel { Children = { screen, confirm } });

        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("Auto,*,Auto") };
        Grid.SetColumn(sheetPane, 1);
        Grid.SetColumn(boardPane, 2);
        grid.Children.Add(list);
        grid.Children.Add(sheetPane);
        grid.Children.Add(boardPane);
        Content = grid;
        Background = new SolidColorBrush(Color.FromRgb(0xDC, 0xE8, 0xF6));

        status.Text = !drive.Kept ? "This browser keeps nothing: your files last until the page closes."
            : drive.FirstVisit ? "A fresh drive, with /bin and /usr. It is kept in this browser."
            : "Your drive, kept in this browser.";
        sheetList.SelectedIndex = 0;
        var timer = new DispatcherTimer(TimeSpan.FromMilliseconds(15), DispatcherPriority.Background, OnTick);
        timer.Start();
        AttachedToVisualTree += (_, _) => terminal.Focus();
    }

    private static Button Button(string text, Action click)
    {
        var button = new Button { Content = text, Padding = new Thickness(10, 2), VerticalAlignment = VerticalAlignment.Center };
        button.Click += (_, _) => click();
        return button;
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

    // ---- The board ----

    /// <summary>Runs the board, moves its output to the console, and keeps the card once it has changed (checked each second).</summary>
    private void OnTick(object? sender, EventArgs e)
    {
        session.Advance(EmulatorBudget);
        var bytes = session.TakeOutput();
        if (bytes.Count > 0) terminal.Model.Feed(bytes);
        terminal.Refresh();
        var now = DateTime.UtcNow;
        if (now - lastSaveCheck < TimeSpan.FromSeconds(1)) return;
        lastSaveCheck = now;
        speed.Text = $"{session.MegaHertz:0.0} MHz";
        if (!saving && session.CardSectorsWritten != savedWrites) _ = SaveCard();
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

    /// <summary>Starts the board again on a card (after Refresh or Pave over) and keeps the card.</summary>
    private void Restart(byte[] card)
    {
        session.Pause();
        session.LoadCardImage(card);
        session.PowerCycle();
        terminal.Model.Clear();
        session.Run();
        savedWrites = -1;                                                // keep it at the next check
        terminal.Focus();
    }

    private void OnRefresh()
    {
        var (card, leftOut) = drive.Refresh(session.CardSnapshot());
        Restart(card);
        status.Text = leftOut.Count == 0 ? "Refreshed: /bin and /usr are this release's; your own files are kept."
            : $"Refreshed, but these did not fit and are gone: {string.Join(", ", leftOut)}";
    }

    private void OnPaveOver()
    {
        ShowConfirm(false);
        Restart(drive.ReleaseCard());
        status.Text = "Paved over: a fresh drive, with /bin and /usr.";
    }

    private Border ConfirmPanel()
    {
        var yes = Button("Pave over", OnPaveOver);
        var no = Button("Cancel", () => ShowConfirm(false));
        var box = new StackPanel
        {
            Spacing = 10,
            Margin = new Thickness(16),
            Children =
            {
                new TextBlock { Text = "Pave over the drive?", FontWeight = FontWeight.SemiBold, FontSize = 15 },
                new TextBlock { Text = "Your own files are lost.\nThe drive goes back to a fresh one,\nwith /bin and /usr.", TextWrapping = TextWrapping.Wrap },
                new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Right, Children = { yes, no } },
            },
        };
        return new Border
        {
            IsVisible = false,
            Background = new SolidColorBrush(Color.FromArgb(0x99, 0, 0, 0)),
            Child = new Border
            {
                Background = Brushes.White,
                BorderBrush = Brushes.SteelBlue,
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(4),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                Child = box,
            },
        };
    }

    private void ShowConfirm(bool show)
    {
        confirm.IsVisible = show;
        if (!show) terminal.Focus();
    }

    // ---- The infosheets ----

    private async void ShowSheet()
    {
        int index = sheetList.SelectedIndex;
        if (index < 0) return;
        string file = Sheets[index].File;
        zoom = 1;
        if (!bitmaps.TryGetValue(file, out var bitmap))
        {
            sheetImage.Source = null;
            sheetNote.Text = "Loading…";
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
                sheetNote.Text = $"The sheet could not be loaded: {ex.Message}";
                return;
            }
            if (sheetList.SelectedIndex != index) return;
        }
        sheetNote.Text = "";
        sheetImage.Source = bitmap;
        FitImage();
        sheetScroller.Offset = default;
        terminal.Focus();
    }

    private void SetZoom(double value)
    {
        zoom = Math.Clamp(value, 1, 6);
        FitImage();
    }

    private void FitImage()
    {
        double width = sheetScroller.Bounds.Width - 2;
        if (width <= 0) return;
        sheetImage.Width = width * zoom;
    }

    private void OnSheetWheel(object? sender, PointerWheelEventArgs e)
    {
        if ((e.KeyModifiers & (KeyModifiers.Control | KeyModifiers.Meta)) == 0) return;
        var point = e.GetPosition(sheetImage);
        double before = zoom;
        SetZoom(zoom * (e.Delta.Y > 0 ? 1.15 : 1 / 1.15));
        double ratio = zoom / before;
        // zoom about the pointer: the point under it stays under it
        var inView = e.GetPosition(sheetScroller);
        sheetScroller.Offset = new Vector(Math.Max(0, point.X * ratio - inView.X), Math.Max(0, point.Y * ratio - inView.Y));
        e.Handled = true;
    }

    private async void OpenSheet()
    {
        int index = sheetList.SelectedIndex;
        if (index < 0 || TopLevel.GetTopLevel(this)?.Launcher is not { } launcher) return;
        await launcher.LaunchUriAsync(new Uri(http.BaseAddress!, "sheets/" + Sheets[index].File));
    }
}
