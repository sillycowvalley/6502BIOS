using System.Globalization;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Automation.Peers;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;

namespace Hopper6502;

/// <summary>
/// Draws a <see cref="TerminalModel"/> (80 x 25 cells in a monospaced font, the ANSI colours)
/// and turns the keyboard into what a VT100 sends: printable characters, Enter as CR, the
/// arrows and editing keys as escape sequences, Ctrl+letter (and Ctrl+/ [ \ ] 6 2) as control characters (Ctrl+C is
/// 0x03). Drag to select; Ctrl+Shift+C copies, Ctrl+Shift+V pastes.
/// </summary>
public sealed class TerminalView : Control
{
    /// <summary>
    /// The 16 colours, in the order ANSI numbers them (black, red, green, yellow, blue, magenta, cyan,
    /// white, then bright). A classic green phosphor screen: white (the default text) and green are
    /// the phosphor's green, their bright forms (bold) a lighter green; the other colours stay.
    /// </summary>
    public static readonly Color[] Palette =
    {
        Color.FromRgb(0x0C, 0x0C, 0x0C), Color.FromRgb(0xC5, 0x0F, 0x1F), Phosphor, Color.FromRgb(0xC1, 0x9C, 0x00),
        Color.FromRgb(0x00, 0x37, 0xDA), Color.FromRgb(0x88, 0x17, 0x98), Color.FromRgb(0x3A, 0x96, 0xDD), Phosphor,
        Color.FromRgb(0x76, 0x76, 0x76), Color.FromRgb(0xE7, 0x48, 0x56), BrightPhosphor, Color.FromRgb(0xF9, 0xF1, 0xA5),
        Color.FromRgb(0x3B, 0x78, 0xFF), Color.FromRgb(0xB4, 0x00, 0x9E), Color.FromRgb(0x61, 0xD6, 0xD6), BrightPhosphor,
    };

    /// <summary>The green of a P1 phosphor screen, and its bright (bold) form.</summary>
    public static Color Phosphor => Color.FromRgb(0x33, 0xFF, 0x33);
    public static Color BrightPhosphor => Color.FromRgb(0xAA, 0xFF, 0xAA);

    private static readonly IBrush[] PaletteBrushes = Palette.Select(c => (IBrush)new SolidColorBrush(c)).ToArray();
    private static readonly IBrush SelectionBrush = new SolidColorBrush(Color.FromArgb(0x70, 0x33, 0x99, 0xFF));
    private const double Pad = 4;

    private readonly Typeface typeface = new(Fonts.Code);
    private readonly Typeface boldTypeface = new(Fonts.Code, FontStyle.Normal, FontWeight.Bold);
    private double cellWidth = 8, cellHeight = 16;
    private (int Row, int Col)? selectStart, selectEnd;
    private long drawnVersion = -1;
    private int scrollOffset;
    private int seenScrollback;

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
        Cursor = new Cursor(StandardCursorType.Ibeam);
        Measure();
        // right-click: Copy (the selection, or the whole screen) and Paste (typed into the board)
        var copy = new MenuItem { Header = "_Copy", InputGesture = new KeyGesture(Key.C, KeyModifiers.Control | KeyModifiers.Shift) };
        copy.Click += (_, _) => CopyRequested?.Invoke();
        var paste = new MenuItem { Header = "_Paste", InputGesture = new KeyGesture(Key.V, KeyModifiers.Control | KeyModifiers.Shift) };
        paste.Click += (_, _) => PasteRequested?.Invoke();
        var clear = new MenuItem { Header = "C_lear" };
        clear.Click += (_, _) => { Model.Clear(); Refresh(); };
        ContextMenu = new ContextMenu { ItemsSource = new object[] { copy, paste, new Separator(), clear } };
    }

    /// <summary>The screen shown.</summary>
    public TerminalModel Model { get; set; } = new();

    /// <summary>Raised with the bytes a key press sends.</summary>
    public event Action<byte[]>? Send;

    /// <summary>Raised for Ctrl+Shift+C (the window copies) and Ctrl+Shift+V (the window pastes).</summary>
    public event Action? CopyRequested, PasteRequested;

    public static readonly StyledProperty<double> TerminalFontSizeProperty =
        AvaloniaProperty.Register<TerminalView, double>(nameof(TerminalFontSize), 13);

    public double TerminalFontSize
    {
        get => GetValue(TerminalFontSizeProperty);
        set => SetValue(TerminalFontSizeProperty, value);
    }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == TerminalFontSizeProperty)
        {
            Measure();
            InvalidateMeasure();
        }
    }

    private void Measure()
    {
        var probe = new FormattedText(new string('M', 10), CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
            typeface, TerminalFontSize, Brushes.White);
        cellWidth = Math.Max(4, probe.WidthIncludingTrailingWhitespace / 10);
        cellHeight = Math.Max(8, Math.Ceiling(probe.Height));
    }

    /// <summary>Repaints if the screen changed since it was last drawn.</summary>
    public void Refresh()
    {
        if (Model.Version != drawnVersion) InvalidateVisual();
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
    /// Published to UI Automation, which a plain Control is not, so its <see cref="RecorderConsoleId"/>
    /// and its place on screen can be found.
    /// </summary>
    protected override AutomationPeer OnCreateAutomationPeer() => new ControlAutomationPeer(this);

    protected override Size MeasureOverride(Size availableSize) =>
        new(Model.Columns * cellWidth + Pad * 2, Model.Rows * cellHeight + Pad * 2);

    public override void Render(DrawingContext context)
    {
        drawnVersion = Model.Version;
        var m = Model;
        context.FillRectangle(PaletteBrushes[TerminalModel.DefaultBackground], new Rect(Bounds.Size));
        // while scrolled back, lines arriving below don't move what is being read
        if (scrollOffset > 0 && m.Scrollback.Count > seenScrollback) scrollOffset += m.Scrollback.Count - seenScrollback;
        seenScrollback = m.Scrollback.Count;
        if (scrollOffset > m.Scrollback.Count) scrollOffset = m.Scrollback.Count;
        for (int r = 0; r < m.Rows; r++)
        {
            var line = DisplayRow(r);
            double y = Pad + r * cellHeight;
            // backgrounds, in runs of one colour
            int c = 0;
            while (c < m.Columns)
            {
                byte back = line[c].Colours.Back;
                int start = c;
                while (c < m.Columns && line[c].Colours.Back == back) c++;
                if (back != TerminalModel.DefaultBackground)
                    context.FillRectangle(PaletteBrushes[back & 15], new Rect(Pad + start * cellWidth, y, (c - start) * cellWidth, cellHeight));
            }
            // text, in runs of one look; each run is drawn at its cells' place so columns stay true
            c = 0;
            while (c < m.Columns)
            {
                var cell = line[c];
                int start = c;
                var key = (cell.Colours.Fore, cell.Bold, cell.Underline);
                var chars = new System.Text.StringBuilder();
                while (c < m.Columns && (line[c].Colours.Fore, line[c].Bold, line[c].Underline) == key)
                {
                    chars.Append(line[c].Char == '\0' ? ' ' : line[c].Char);
                    c++;
                }
                string text = chars.ToString();
                if (text.Trim().Length == 0 && !key.Underline) continue;
                byte fore = key.Fore;
                if (key.Bold && fore < 8) fore += 8;
                var brush = PaletteBrushes[fore & 15];
                // one glyph run per run of cells, laid out by cell so a proportional fallback font still lines up
                for (int i = 0; i < text.Length; i++)
                {
                    if (text[i] == ' ') continue;
                    int j = i;
                    while (j < text.Length && text[j] != ' ') j++;
                    var ft = new FormattedText(text[i..j], CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                        key.Bold ? boldTypeface : typeface, TerminalFontSize, brush);
                    double x = Pad + (start + i) * cellWidth;
                    if (Math.Abs(ft.WidthIncludingTrailingWhitespace - (j - i) * cellWidth) > 0.5 * cellWidth)
                    {
                        for (int k = i; k < j; k++)
                        {
                            var one = new FormattedText(text[k].ToString(), CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                                key.Bold ? boldTypeface : typeface, TerminalFontSize, brush);
                            context.DrawText(one, new Point(Pad + (start + k) * cellWidth, y));
                        }
                    }
                    else
                    {
                        context.DrawText(ft, new Point(x, y));
                    }
                    i = j;
                }
                if (key.Underline)
                    context.DrawLine(new Pen(brush, 1), new Point(Pad + start * cellWidth, y + cellHeight - 1.5),
                        new Point(Pad + c * cellWidth, y + cellHeight - 1.5));
            }
        }
        DrawSelection(context);
        if (scrollOffset > 0)
        {
            var note = new FormattedText($" {scrollOffset} line(s) back: scroll down or type to return ", CultureInfo.InvariantCulture,
                FlowDirection.LeftToRight, typeface, TerminalFontSize * 0.85, PaletteBrushes[0]);
            var box = new Rect(Bounds.Width - note.WidthIncludingTrailingWhitespace - Pad - 2, Pad, note.WidthIncludingTrailingWhitespace + 2, note.Height + 2);
            context.FillRectangle(PaletteBrushes[11], box);
            context.DrawText(note, box.TopLeft + new Point(1, 1));
        }
        if (m.CursorVisible && scrollOffset == 0)
        {
            int col = Math.Min(m.CursorCol, m.Columns - 1);
            var rect = new Rect(Pad + col * cellWidth, Pad + m.CursorRow * cellHeight, cellWidth, cellHeight);
            var brush = PaletteBrushes[15];
            if (IsFocused)
                context.FillRectangle(new SolidColorBrush(Color.FromArgb(0xA0, 0xF2, 0xF2, 0xF2)), rect.WithY(rect.Bottom - 3).WithHeight(3));
            else
                context.DrawRectangle(null, new Pen(brush, 1), rect.Deflate(0.5));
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
    /// True when the program asked for mouse events (ESC[?1000h or 1002h) and the view shows the
    /// live screen: the event goes to the program. Shift held keeps the view's own selection and
    /// scrolling, as in xterm.
    /// </summary>
    private bool Reporting(PointerEventArgs e) =>
        Model.Mouse != TerminalModel.MouseMode.Off && scrollOffset == 0 && (e.KeyModifiers & KeyModifiers.Shift) == 0;

    private void SendMouse(string? report)
    {
        if (report != null) Send?.Invoke(report.Select(c => (byte)c).ToArray());
    }

    private (int Row, int Col) CellAt(Point p) =>
        (Math.Clamp((int)((p.Y - Pad) / cellHeight), 0, Model.Rows - 1), Math.Clamp((int)((p.X - Pad) / cellWidth), 0, Model.Columns - 1));

    protected override void OnPointerWheelChanged(PointerWheelEventArgs e)
    {
        base.OnPointerWheelChanged(e);
        if (Reporting(e))
        {
            var (row, col) = CellAt(e.GetPosition(this));
            if (e.Delta.Y != 0) SendMouse(Model.MouseReport(e.Delta.Y > 0 ? 64 : 65, row, col));
            e.Handled = true;
            return;
        }
        ScrollOffset += (int)Math.Round(e.Delta.Y * 3);
        e.Handled = true;
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        Focus();
        if (Reporting(e))
        {
            var props = e.GetCurrentPoint(this).Properties;
            mouseButton = props.IsLeftButtonPressed ? 0 : props.IsMiddleButtonPressed ? 1 : props.IsRightButtonPressed ? 2 : -1;
            if (mouseButton < 0) return;
            var (row, col) = mouseCell = CellAt(e.GetPosition(this));
            SendMouse(Model.MouseReport(mouseButton, row, col));
            e.Pointer.Capture(this);
            e.Handled = true;
            return;
        }
        if (!e.GetCurrentPoint(this).Properties.IsLeftButtonPressed) return;
        selectStart = selectEnd = CellAt(e.GetPosition(this));
        e.Pointer.Capture(this);
        InvalidateVisual();
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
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
    }

    protected override void OnGotFocus(GotFocusEventArgs e)
    {
        base.OnGotFocus(e);
        InvalidateVisual();
    }

    protected override void OnLostFocus(Avalonia.Interactivity.RoutedEventArgs e)
    {
        base.OnLostFocus(e);
        InvalidateVisual();
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e.Handled) return;
        if (e.Key is Key.PageUp or Key.PageDown && (e.KeyModifiers & KeyModifiers.Shift) != 0)
        {
            ScrollOffset += e.Key == Key.PageUp ? Model.Rows - 1 : -(Model.Rows - 1);
            e.Handled = true;
            return;
        }
        if (e.Key is not (Key.LeftShift or Key.RightShift or Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt))
            ScrollOffset = 0;
        var m = e.KeyModifiers;
        bool ctrl = (m & KeyModifiers.Control) != 0, shift = (m & KeyModifiers.Shift) != 0, alt = (m & KeyModifiers.Alt) != 0;
        if (ctrl && shift && e.Key == Key.C) { CopyRequested?.Invoke(); e.Handled = true; return; }
        if (ctrl && shift && e.Key == Key.V) { PasteRequested?.Invoke(); e.Handled = true; return; }
        TerminalKey? special = e.Key switch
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
            Key.F1 => TerminalKey.F1, Key.F2 => TerminalKey.F2, Key.F3 => TerminalKey.F3, Key.F4 => TerminalKey.F4,
            Key.F5 => TerminalKey.F5, Key.F6 => TerminalKey.F6, Key.F7 => TerminalKey.F7, Key.F8 => TerminalKey.F8,
            Key.F9 => TerminalKey.F9, Key.F10 => TerminalKey.F10, Key.F11 => TerminalKey.F11, Key.F12 => TerminalKey.F12,
            _ => null,
        };
        if (special is TerminalKey k)
        {
            Emit(TerminalModel.KeySequence(k));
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

    private void Emit(string sequence)
    {
        if (sequence.Length > 0) Send?.Invoke(sequence.Select(c => (byte)c).ToArray());
    }
}
