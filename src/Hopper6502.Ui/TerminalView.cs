using System.Globalization;
using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Automation.Peers;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// Draws a <see cref="TerminalModel"/> as the Reggie video card does: each cell 8 x 16 dots of the
/// card's font (<see cref="VideoFont"/>), each dot <see cref="Scale"/> pixels square, the terminal's
/// own text in the <see cref="Phosphor"/>, and Hopper's bar cursor blinking. It turns the keyboard and
/// the mouse into what a VT100 sends, or with the Reggie extensions on what the Reggie terminal sends
/// (<see cref="ReggieKeys"/>). A status strip below the screen says the mode (VT100 or Reggie, and
/// ^C BREAK) and the last message. With the extensions off, drag to select (copied as the button
/// comes up); the right button copies the selection and clears it, or pastes when nothing is
/// selected (<see cref="CopyOrPaste"/>); Shift+right button opens the menu; Ctrl+Shift+C copies,
/// Ctrl+Shift+V pastes.
/// </summary>
public sealed class TerminalView : Control
{
    private static readonly IBrush SelectionBrush = new SolidColorBrush(Color.FromArgb(0x70, 0x33, 0x99, 0xFF));
    private static readonly IBrush StatusBrush = new SolidColorBrush(Color.FromRgb(0x20, 0x20, 0x20));
    private const double Pad = 4;

    /// <summary>The status strip's height, in pixels, when <see cref="ShowStatus"/>.</summary>
    public const double StatusHeight = 18;

    private readonly Typeface typeface = new(Fonts.Code);
    private (int Row, int Col)? selectStart, selectEnd;
    private long drawnVersion = -1;
    private int scrollOffset;
    private int seenScrollback;
    private WriteableBitmap? screen;
    private uint[] pixels = Array.Empty<uint>();
    private readonly DispatcherTimer blink;
    private bool blinkOn = true;

    /// <summary>
    /// The terminal's UI Automation id. TTLSim's video Recorder looks for it to zoom its copy of the
    /// IDE's window to the console; both terminals (the emulator's and the Real Board Console's)
    /// carry it, and the Recorder takes the one on screen.
    /// </summary>
    public const string RecorderConsoleId = "RecorderConsole";

    public TerminalView()
    {
        AutomationProperties.SetAutomationId(this, RecorderConsoleId);
        Focusable = true;
        ClipToBounds = true;
        Cursor = IbeamCursor;
        RenderOptions.SetBitmapInterpolationMode(this, BitmapInterpolationMode.None);
        // Shift+right-click: Copy (the selection, or the whole screen), Paste (typed into the board), Clear
        var copy = new MenuItem { Header = "_Copy", InputGesture = new KeyGesture(Key.C, KeyModifiers.Control | KeyModifiers.Shift) };
        copy.Click += (_, _) => CopyRequested?.Invoke();
        var paste = new MenuItem { Header = "_Paste", InputGesture = new KeyGesture(Key.V, KeyModifiers.Control | KeyModifiers.Shift) };
        paste.Click += (_, _) => PasteRequested?.Invoke();
        var clear = new MenuItem { Header = "C_lear" };
        clear.Click += (_, _) => ClearScreen();
        ContextMenu = new ContextMenu();
        foreach (var item in new object[] { copy, paste, new Separator(), clear }) ContextMenu.Items.Add(item);
        // the right button copies or pastes (as in Windows' own console), and with the Reggie
        // extensions on it is the program's: the menu only for Shift+right-click with them off
        AddHandler(ContextRequestedEvent, (_, e) => { if (Model.Extended || !shiftRight) e.Handled = true; }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
        blink = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(ScreenRaster.BlinkMilliseconds) };
        blink.Tick += (_, _) =>
        {
            blinkOn = !blinkOn;
            InvalidateVisual();
        };
    }

    private bool shiftRight;

    /// <summary>The screen shown.</summary>
    public TerminalModel Model { get; set; } = new();

    /// <summary>Raised with the bytes a key press sends.</summary>
    public event Action<byte[]>? Send;

    /// <summary>Raised for Ctrl+Shift+C (the window copies) and Ctrl+Shift+V (the window pastes), and by <see cref="CopyOrPaste"/>.</summary>
    public event Action? CopyRequested, PasteRequested;

    public static readonly StyledProperty<int> ScaleProperty =
        AvaloniaProperty.Register<TerminalView, int>(nameof(Scale), 1, coerce: (_, v) => Math.Clamp(v, MinScale, MaxScale));

    public const int MinScale = 1, MaxScale = 4;

    /// <summary>The display's pixels a dot of the font, 1 to 4: whole pixels, so every dot is the same size.</summary>
    public int Scale
    {
        get => GetValue(ScaleProperty);
        set => SetValue(ScaleProperty, value);
    }

    public static readonly StyledProperty<Phosphor> PhosphorProperty =
        AvaloniaProperty.Register<TerminalView, Phosphor>(nameof(Phosphor), Phosphor.Green);

    /// <summary>The colour of text that names none of its own.</summary>
    public Phosphor Phosphor
    {
        get => GetValue(PhosphorProperty);
        set => SetValue(PhosphorProperty, value);
    }

    public static readonly StyledProperty<bool> ShowStatusProperty =
        AvaloniaProperty.Register<TerminalView, bool>(nameof(ShowStatus), true);

    /// <summary>Whether the status strip (the last message, and the mode) shows below the screen.</summary>
    public bool ShowStatus
    {
        get => GetValue(ShowStatusProperty);
        set => SetValue(ShowStatusProperty, value);
    }

    private string status = "";

    /// <summary>The status strip's message, the latest, until the next replaces it.</summary>
    public string Status
    {
        get => status;
        set
        {
            status = value ?? "";
            InvalidateVisual();
        }
    }

    /// <summary>The mode, as the status strip shows it: VT100 or Reggie, and ", ^C BREAK" while Ctrl+C goes as a BREAK.</summary>
    public string ModeText => (Model.Extended ? "Reggie" : "VT100") + (Model.BreakForInterrupt ? ", ^C BREAK" : "");

    /// <summary>A cell's size in pixels.</summary>
    public double CellWidth => ScreenRaster.CellWidth * Scale;
    public double CellHeight => ScreenRaster.CellHeight * Scale;
    private double cellWidth => CellWidth;
    private double cellHeight => CellHeight;

    /// <summary>The screen blanked and its scrollback forgotten, in the terminal only; the modes stay.</summary>
    public void ClearScreen()
    {
        Model.Clear();
        ClearSelection();
        Refresh();
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == ScaleProperty || change.Property == ShowStatusProperty) InvalidateMeasure();
        if (change.Property == PhosphorProperty) InvalidateVisual();
    }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        blink.Start();
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnDetachedFromVisualTree(e);
        blink.Stop();
    }

    /// <summary>Repaints if the screen changed since it was last drawn.</summary>
    public void Refresh()
    {
        if (Model.Version == drawnVersion) return;
        UpdateArrow();
        InvalidateVisual();
    }

    /// <summary>How many lines the view is scrolled back into the scrollback (0 = the live screen).</summary>
    public int ScrollOffset
    {
        get => scrollOffset;
        set
        {
            int clamped = Math.Clamp(value, 0, Model.Scrollback.Count);
            if (clamped == scrollOffset) return;
            scrollOffset = clamped;
            seenScrollback = Model.Scrollback.Count;
            InvalidateVisual();
        }
    }

    /// <summary>The cells shown on a row of the view: from the scrollback when scrolled back, else the screen.</summary>
    private TerminalCell[] DisplayRow(int row)
    {
        int index = Model.Scrollback.Count - scrollOffset + row;
        return index < Model.Scrollback.Count ? Model.Scrollback[index] : Model.RowCells(index - Model.Scrollback.Count);
    }

    /// <summary>True when part of the screen is selected.</summary>
    public bool HasSelection => selectStart != null && selectEnd != null && selectStart != selectEnd;

    /// <summary>The selected text, or the whole screen when nothing is selected.</summary>
    public string SelectedText
    {
        get
        {
            if (!HasSelection)
            {
                var all = Enumerable.Range(0, Model.Rows).Select(r => TerminalModel.TextOf(DisplayRow(r))).ToList();
                while (all.Count > 0 && all[^1].Length == 0) all.RemoveAt(all.Count - 1);
                return string.Join(Environment.NewLine, all);
            }
            var (a, b) = (selectStart!.Value, selectEnd!.Value);
            if (b.Row < a.Row || (b.Row == a.Row && b.Col < a.Col)) (a, b) = (b, a);
            var lines = new List<string>();
            for (int r = a.Row; r <= b.Row; r++)
            {
                var row = DisplayRow(r);
                int from = r == a.Row ? a.Col : 0, to = r == b.Row ? b.Col : Model.Columns - 1;
                lines.Add(TerminalModel.TextOf(row[from..(to + 1)]));
            }
            return string.Join(Environment.NewLine, lines);
        }
    }

    public void ClearSelection()
    {
        selectStart = selectEnd = null;
        InvalidateVisual();
    }

    /// <summary>
    /// What the right button does: with a selection, copies it and clears it; with none, pastes.
    /// Never both, so the next right-click is the paste.
    /// </summary>
    public void CopyOrPaste()
    {
        if (!HasSelection)
        {
            PasteRequested?.Invoke();
            return;
        }
        CopyRequested?.Invoke();   // takes the text before it returns
        ClearSelection();
    }

    /// <summary>
    /// Published to UI Automation, which a plain Control is not, so its <see cref="RecorderConsoleId"/>
    /// and its place on screen can be found.
    /// </summary>
    protected override AutomationPeer OnCreateAutomationPeer() => new ControlAutomationPeer(this);

    protected override Size MeasureOverride(Size availableSize) =>
        new(Model.Columns * cellWidth + Pad * 2, Model.Rows * cellHeight + Pad * 2 + (ShowStatus ? StatusHeight : 0));

    public override void Render(DrawingContext context)
    {
        if (Model.Version != drawnVersion) blinkOn = true;   // the cursor shows just after a change
        drawnVersion = Model.Version;
        var m = Model;
        context.FillRectangle(new SolidColorBrush(Color.FromUInt32(0xFF000000u | TerminalColours.Background)), new Rect(Bounds.Size));
        // while scrolled back, lines arriving below don't move what is being read
        if (scrollOffset > 0 && m.Scrollback.Count > seenScrollback) scrollOffset += m.Scrollback.Count - seenScrollback;
        seenScrollback = m.Scrollback.Count;
        if (scrollOffset > m.Scrollback.Count) scrollOffset = m.Scrollback.Count;

        int width = m.Columns * ScreenRaster.CellWidth, height = m.Rows * ScreenRaster.CellHeight;
        if (screen == null || screen.PixelSize.Width != width || screen.PixelSize.Height != height)
        {
            screen?.Dispose();
            screen = new WriteableBitmap(new PixelSize(width, height), new Vector(96, 96), PixelFormat.Bgra8888, AlphaFormat.Opaque);
            pixels = new uint[width * height];
        }
        (int, int)? cursor = m.CursorVisible && scrollOffset == 0 && (blinkOn || !IsFocused) ? (m.CursorRow, m.CursorCol) : null;
        ScreenRaster.Draw(DisplayRow, m.Rows, m.Columns, m.GlyphOf, VideoFont.Card, pixels, Phosphor, cursor);
        using (var buffer = screen.Lock())
        {
            for (int r = 0; r < height; r++)
                Marshal.Copy((int[])(object)pixels, r * width, buffer.Address + r * buffer.RowBytes, width);
        }
        context.DrawImage(screen, new Rect(0, 0, width, height), new Rect(Pad, Pad, width * Scale, height * Scale));

        DrawSelection(context);
        if (scrollOffset > 0)
        {
            var note = new FormattedText($" {scrollOffset} line(s) back: scroll down or type to return ", CultureInfo.InvariantCulture,
                FlowDirection.LeftToRight, typeface, 11, Brushes.Black);
            var box = new Rect(Bounds.Width - note.WidthIncludingTrailingWhitespace - Pad - 2, Pad, note.WidthIncludingTrailingWhitespace + 2, note.Height + 2);
            context.FillRectangle(Brushes.Khaki, box);
            context.DrawText(note, box.TopLeft + new Point(1, 1));
        }
        if (ShowStatus)
        {
            double top = Pad * 2 + m.Rows * cellHeight;
            var strip = new Rect(0, top, Bounds.Width, StatusHeight);
            context.FillRectangle(StatusBrush, strip);
            var mode = new FormattedText(ModeText, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, typeface, 11, Brushes.LightGray);
            double modeX = Bounds.Width - Pad - mode.WidthIncludingTrailingWhitespace;
            context.DrawText(mode, new Point(modeX, top + (StatusHeight - mode.Height) / 2));
            if (status.Length > 0)
            {
                var text = new FormattedText(status, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, typeface, 11, Brushes.LightGray)
                {
                    MaxTextWidth = Math.Max(1, modeX - Pad * 3), MaxLineCount = 1, Trimming = TextTrimming.CharacterEllipsis,
                };
                context.DrawText(text, new Point(Pad, top + (StatusHeight - text.Height) / 2));
            }
        }
    }

    private void DrawSelection(DrawingContext context)
    {
        if (!HasSelection) return;
        var (a, b) = (selectStart!.Value, selectEnd!.Value);
        if (b.Row < a.Row || (b.Row == a.Row && b.Col < a.Col)) (a, b) = (b, a);
        for (int r = a.Row; r <= b.Row; r++)
        {
            int from = r == a.Row ? a.Col : 0, to = r == b.Row ? b.Col : Model.Columns - 1;
            context.FillRectangle(SelectionBrush, new Rect(Pad + from * cellWidth, Pad + r * cellHeight, (to - from + 1) * cellWidth, cellHeight));
        }
    }

    /// <summary>The mouse button held while the program is told about the mouse (-1: none), and the cell last reported.</summary>
    private int mouseButton = -1;
    private (int Row, int Col) mouseCell;

    /// <summary>
    /// True when the program asked for xterm mouse events (ESC[?1000h or 1002h), the Reggie extensions
    /// are off and the view shows the live screen: the event goes to the program. Shift held keeps the
    /// view's own selection and scrolling, as in xterm.
    /// </summary>
    private bool Reporting(PointerEventArgs e) =>
        !Model.Extended && Model.Mouse != TerminalModel.MouseMode.Off && scrollOffset == 0 && (e.KeyModifiers & KeyModifiers.Shift) == 0;

    private void SendMouse(string? report)
    {
        if (report != null) Send?.Invoke(report.Select(c => (byte)c).ToArray());
    }

    private (int Row, int Col) CellAt(Point p) =>
        (Math.Clamp((int)((p.Y - Pad) / cellHeight), 0, Model.Rows - 1), Math.Clamp((int)((p.X - Pad) / cellWidth), 0, Model.Columns - 1));

    /// <summary>Raised for Ctrl+C while a program has asked for it as a BREAK (`CSI ? 83 h`); with no handler 0x03 goes.</summary>
    public event Action? BreakRequested;

    private readonly HeldKeys held = new();
    private readonly PointerMoves moves = new();
    private readonly ClickTracker clicks = new();
    private DispatcherTimer? moveTimer;
    private bool pointerDown;
    private static Cursor? hiddenArrow;

    private static TerminalModifiers ModifiersOf(KeyModifiers m) =>
        ((m & KeyModifiers.Alt) != 0 ? TerminalModifiers.Alt : 0)
        | ((m & KeyModifiers.Control) != 0 ? TerminalModifiers.Control : 0)
        | ((m & KeyModifiers.Shift) != 0 ? TerminalModifiers.Shift : 0);

    /// <summary>An Avalonia key as the encoders name it, or null for one they do not know.</summary>
    public static TerminalKey? KeyOf(Key key) => key switch
    {
        Key.Enter => TerminalKey.Enter,
        Key.Back => TerminalKey.Backspace,
        Key.Tab => TerminalKey.Tab,
        Key.Escape => TerminalKey.Escape,
        Key.Up => TerminalKey.Up,
        Key.Down => TerminalKey.Down,
        Key.Right => TerminalKey.Right,
        Key.Left => TerminalKey.Left,
        Key.Home => TerminalKey.Home,
        Key.End => TerminalKey.End,
        Key.Insert => TerminalKey.Insert,
        Key.Delete => TerminalKey.Delete,
        Key.PageUp => TerminalKey.PageUp,
        Key.PageDown => TerminalKey.PageDown,
        Key.Space => TerminalKey.Space,
        Key.OemQuestion => TerminalKey.Slash,
        >= Key.F1 and <= Key.F12 => TerminalKey.F1 + (key - Key.F1),
        >= Key.A and <= Key.Z => TerminalKey.A + (key - Key.A),
        >= Key.D0 and <= Key.D9 => TerminalKey.D0 + (key - Key.D0),
        _ => null,
    };

    private void Emit(string? sequence)
    {
        if (!string.IsNullOrEmpty(sequence)) Send?.Invoke(sequence.Select(c => (byte)c).ToArray());
    }

    /// <summary>The arrow over the screen: hidden while the console has the keyboard and a program asks for moves (it draws its own pointer).</summary>
    private void UpdateArrow()
    {
        bool hide = IsFocused && Model.SendsMoves;
        if (hide)
        {
            try
            {
                // StandardCursorType.None shows the ordinary arrow on Windows: a transparent pixel instead
                hiddenArrow ??= new Cursor(new Avalonia.Media.Imaging.WriteableBitmap(new PixelSize(1, 1), new Vector(96, 96),
                    Avalonia.Platform.PixelFormat.Bgra8888, Avalonia.Platform.AlphaFormat.Premul), new PixelPoint(0, 0));
            }
            catch (Exception)
            {
                hiddenArrow ??= new Cursor(StandardCursorType.None);
            }
        }
        var wanted = hide ? hiddenArrow! : Model.Extended ? ArrowCursor : IbeamCursor;
        if (Cursor != wanted) Cursor = wanted;
    }

    private static readonly Cursor ArrowCursor = new(StandardCursorType.Arrow), IbeamCursor = new(StandardCursorType.Ibeam);

    protected override void OnPointerWheelChanged(PointerWheelEventArgs e)
    {
        base.OnPointerWheelChanged(e);
        e.Handled = true;
        if (Model.Extended)
        {
            var (row, col) = CellAt(e.GetPosition(this));
            Emit(ReggieKeys.Wheel((int)Math.Round(e.Delta.Y), ModifiersOf(e.KeyModifiers), col, row));
            return;
        }
        if (Reporting(e))
        {
            var (row, col) = CellAt(e.GetPosition(this));
            if (e.Delta.Y != 0) SendMouse(Model.MouseReport(e.Delta.Y > 0 ? 64 : 65, row, col));
            return;
        }
        ScrollOffset += (int)Math.Round(e.Delta.Y * 3);
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        Focus();
        var point = e.GetCurrentPoint(this);
        if (Model.Extended)
        {
            // the mouse is the program's: Hopper's Click and ClickRight, the second press of a double click d = 1
            var (row, col) = CellAt(point.Position);
            bool right = point.Properties.IsRightButtonPressed;
            if (!right && !point.Properties.IsLeftButtonPressed) return;
            bool second = clicks.Press(col, row, Environment.TickCount64);
            Emit(ReggieKeys.Pointer(right, ModifiersOf(e.KeyModifiers), col, row, false, second));
            pointerDown = true;
            e.Pointer.Capture(this);
            e.Handled = true;
            return;
        }
        if (Reporting(e))
        {
            var props = point.Properties;
            mouseButton = props.IsLeftButtonPressed ? 0 : props.IsMiddleButtonPressed ? 1 : props.IsRightButtonPressed ? 2 : -1;
            if (mouseButton < 0) return;
            var (row, col) = mouseCell = CellAt(point.Position);
            SendMouse(Model.MouseReport(mouseButton, row, col));
            e.Pointer.Capture(this);
            e.Handled = true;
            return;
        }
        shiftRight = point.Properties.IsRightButtonPressed && (e.KeyModifiers & KeyModifiers.Shift) != 0;
        if (point.Properties.IsRightButtonPressed)
        {
            if (!shiftRight) CopyOrPaste();   // Shift+right opens the menu
            return;
        }
        if (!point.Properties.IsLeftButtonPressed) return;
        ClearSelection();
        selectStart = selectEnd = CellAt(point.Position);
        selecting = true;
        e.Pointer.Capture(this);
        InvalidateVisual();
    }

    private bool selecting;

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
        if (Model.Extended)
        {
            UpdateArrow();
            var (row, col) = CellAt(e.GetPosition(this));
            long now = Environment.TickCount64;
            Emit(moves.Moved(Model, ModifiersOf(e.KeyModifiers), col, row, now));
            if (moves.Wait(now) is int wait)
            {
                moveTimer ??= new DispatcherTimer();
                moveTimer.Stop();
                moveTimer.Interval = TimeSpan.FromMilliseconds(Math.Max(1, wait));
                moveTimer.Tick -= OnMoveDue;
                moveTimer.Tick += OnMoveDue;
                moveTimer.Start();
            }
            return;
        }
        if (mouseButton >= 0)
        {
            var cell = CellAt(e.GetPosition(this));
            if (cell != mouseCell) SendMouse(Model.MouseReport(mouseButton, cell.Row, cell.Col, motion: true));
            mouseCell = cell;
            return;
        }
        if (selectStart == null || !e.GetCurrentPoint(this).Properties.IsLeftButtonPressed) return;
        selectEnd = CellAt(e.GetPosition(this));
        InvalidateVisual();
    }

    private void OnMoveDue(object? sender, EventArgs e)
    {
        moveTimer?.Stop();
        Emit(moves.Due(Model, Environment.TickCount64));
    }

    protected override void OnPointerReleased(PointerReleasedEventArgs e)
    {
        base.OnPointerReleased(e);
        if (mouseButton >= 0)
        {
            var (row, col) = CellAt(e.GetPosition(this));
            SendMouse(Model.MouseReport(mouseButton, row, col, release: true));
            mouseButton = -1;
        }
        e.Pointer.Capture(null);
        if (Model.Extended && pointerDown)
        {
            var (row, col) = CellAt(e.GetPosition(this));
            bool right = e.InitialPressMouseButton == MouseButton.Right;
            Emit(ReggieKeys.Pointer(right, ModifiersOf(e.KeyModifiers), col, row, true, false));
            e.Handled = true;
        }
        pointerDown = false;
        if (selecting)
        {
            selecting = false;
            if (HasSelection) TopLevel.GetTopLevel(this)?.Clipboard?.SetTextAsync(SelectedText);   // copied as the button comes up, as in Tera Term
        }
    }

    protected override void OnGotFocus(GotFocusEventArgs e)
    {
        base.OnGotFocus(e);
        UpdateArrow();
        InvalidateVisual();
    }

    protected override void OnLostFocus(Avalonia.Interactivity.RoutedEventArgs e)
    {
        base.OnLostFocus(e);
        Emit(held.ReleaseAll(Model));      // their own releases will never come
        UpdateArrow();
        InvalidateVisual();
    }

    protected override void OnKeyUp(KeyEventArgs e)
    {
        base.OnKeyUp(e);
        if (KeyOf(e.Key) is TerminalKey key) Emit(held.Release(key, Model));
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e.Handled) return;
        if (!Model.Extended && e.Key is Key.PageUp or Key.PageDown && (e.KeyModifiers & KeyModifiers.Shift) != 0)
        {
            ScrollOffset += e.Key == Key.PageUp ? Model.Rows - 1 : -(Model.Rows - 1);
            e.Handled = true;
            return;
        }
        if (e.Key is not (Key.LeftShift or Key.RightShift or Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt))
        {
            ScrollOffset = 0;
            if (HasSelection && e.KeyModifiers != (KeyModifiers.Control | KeyModifiers.Shift)) ClearSelection();   // a key clears the selection (but the copy keys)
        }
        var m = e.KeyModifiers;
        bool ctrl = (m & KeyModifiers.Control) != 0, shift = (m & KeyModifiers.Shift) != 0, alt = (m & KeyModifiers.Alt) != 0;
        if (ctrl && shift && e.Key == Key.C) { CopyRequested?.Invoke(); e.Handled = true; return; }
        if (ctrl && shift && e.Key == Key.V) { PasteRequested?.Invoke(); e.Handled = true; return; }
        var modifiers = ModifiersOf(m);
        TerminalKey? known = KeyOf(e.Key);
        if (known is TerminalKey pressed) held.Press(pressed);
        if (known is TerminalKey c && ReggieKeys.SendsBreak(c, modifiers, Model))
        {
            if (BreakRequested != null) BreakRequested.Invoke();
            else Send?.Invoke(new byte[] { 0x03 });
            e.Handled = true;
            return;
        }
        if (Model.Extended)
        {
            // Hopper's keys with every modifier as CSI = n k; a printable character (no modifier but
            // Shift, or AltGr) comes through OnTextInput as itself
            if (known is not TerminalKey k) return;
            bool altGr = ctrl && alt && k is >= TerminalKey.A and <= TerminalKey.Space;
            if (altGr) return;
            if (ReggieKeys.HopperSequence(k, modifiers) is string sequence)
            {
                Emit(sequence);
                e.Handled = true;
            }
            return;
        }
        if (known is TerminalKey special && special < TerminalKey.A)
        {
            Emit(ReggieKeys.Vt100(special, ctrl));
            e.Handled = true;
            return;
        }
        if (ctrl && !alt && e.Key >= Key.A && e.Key <= Key.Z)
        {
            byte? b = TerminalModel.ControlByte((char)('A' + (e.Key - Key.A)));
            if (b != null) Send?.Invoke(new[] { b.Value });
            e.Handled = true;
            return;
        }
        if (ctrl && !alt)
        {
            char key = e.Key switch
            {
                Key.OemQuestion => '/',
                Key.OemMinus => '-',
                Key.OemOpenBrackets => '[',
                Key.OemPipe or Key.OemBackslash => '\\',
                Key.OemCloseBrackets => ']',
                Key.D6 => '6',
                Key.D2 or Key.Space => '2',
                _ => '\0',
            };
            if (TerminalModel.ControlPunctuation(key) is byte p)
            {
                Send?.Invoke(new[] { p });            // Ctrl+/ is EDIT's help (0x1F), as Ctrl+?
                e.Handled = true;
            }
        }
    }

    protected override void OnTextInput(TextInputEventArgs e)
    {
        base.OnTextInput(e);
        if (string.IsNullOrEmpty(e.Text)) return;
        var bytes = e.Text.Where(c => c >= 0x20 && c < 0x7F).Select(c => (byte)c).ToArray();
        if (bytes.Length > 0) Send?.Invoke(bytes);
        e.Handled = true;
    }
}
