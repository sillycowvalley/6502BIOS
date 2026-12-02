using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using AvaloniaEdit.Editing;
using AvaloniaEdit.Rendering;

namespace Hopper6502;

/// <summary>
/// The margin left of the line numbers: a red dot on each line with a breakpoint and a yellow
/// arrow on the line the program has stopped at; a click beside a line asks for its breakpoint
/// to be set or cleared.
/// </summary>
public sealed class BreakpointMargin : AbstractMargin
{
    private static readonly IBrush Dot = new SolidColorBrush(Color.FromRgb(0xD0, 0x30, 0x30));
    private static readonly IBrush Arrow = new SolidColorBrush(Color.FromRgb(0xFF, 0xD0, 0x30));
    private static readonly IPen ArrowEdge = new Pen(new SolidColorBrush(Color.FromRgb(0x80, 0x60, 0x00)), 1);

    /// <summary>Whether a line (from 1) has a breakpoint.</summary>
    public Func<int, bool> HasBreakpoint { get; set; } = _ => false;

    /// <summary>The line (from 1) the program has stopped at, or 0.</summary>
    public int CurrentLine { get; set; }

    /// <summary>A click beside a line (from 1).</summary>
    public event Action<int>? LineClicked;

    public BreakpointMargin() => Cursor = new Cursor(StandardCursorType.Hand);

    protected override Size MeasureOverride(Size availableSize) => new(18, 0);

    protected override void OnTextViewChanged(TextView? oldTextView, TextView? newTextView)
    {
        if (oldTextView != null) oldTextView.VisualLinesChanged -= OnVisualLinesChanged;
        base.OnTextViewChanged(oldTextView, newTextView);
        if (newTextView != null) newTextView.VisualLinesChanged += OnVisualLinesChanged;
        InvalidateVisual();
    }

    private void OnVisualLinesChanged(object? sender, EventArgs e) => InvalidateVisual();

    public override void Render(DrawingContext context)
    {
        // The theme's margin colour (Win7.axaml), so the margin follows View → Dark Mode.
        var back = this.TryFindResource("Win7Margin", ActualThemeVariant, out var found) && found is IBrush brush
            ? brush : Brushes.Transparent;
        context.FillRectangle(back, new Rect(Bounds.Size));
        var view = TextView;
        if (view == null || !view.VisualLinesValid) return;
        foreach (var line in view.VisualLines)
        {
            int number = line.FirstDocumentLine.LineNumber;
            double y = line.VisualTop - view.VerticalOffset + line.Height / 2;
            if (HasBreakpoint(number)) context.DrawEllipse(Dot, null, new Point(9, y), 5.5, 5.5);
            if (number == CurrentLine)
            {
                var g = new StreamGeometry();
                using (var ctx = g.Open())
                {
                    ctx.BeginFigure(new Point(3, y - 3), true);
                    ctx.LineTo(new Point(9, y - 3));
                    ctx.LineTo(new Point(9, y - 6));
                    ctx.LineTo(new Point(16, y));
                    ctx.LineTo(new Point(9, y + 6));
                    ctx.LineTo(new Point(9, y + 3));
                    ctx.LineTo(new Point(3, y + 3));
                    ctx.EndFigure(true);
                }
                context.DrawGeometry(Arrow, ArrowEdge, g);
            }
        }
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        var view = TextView;
        if (view == null) return;
        var line = view.GetVisualLineFromVisualTop(e.GetPosition(view).Y + view.VerticalOffset);
        if (line != null) LineClicked?.Invoke(line.FirstDocumentLine.LineNumber);
        e.Handled = true;
    }
}

/// <summary>Shades the line the program has stopped at (yellow), breakpoint lines (pale red) and the line with an error (pink).</summary>
public sealed class LineHighlighter : IBackgroundRenderer
{
    private static readonly IBrush CurrentBrush = new SolidColorBrush(Color.FromArgb(0x70, 0xFF, 0xE0, 0x40));
    private static readonly IBrush BreakpointBrush = new SolidColorBrush(Color.FromArgb(0x38, 0xD0, 0x30, 0x30));
    private static readonly IBrush ErrorBrush = new SolidColorBrush(Color.FromArgb(0x50, 0xFF, 0x40, 0x40));

    /// <summary>The line the program has stopped at (from 1), or 0.</summary>
    public int CurrentLine { get; set; }

    /// <summary>The line with the error being looked at (from 1), or 0.</summary>
    public int ErrorLine { get; set; }

    /// <summary>Whether a line (from 1) has a breakpoint.</summary>
    public Func<int, bool> HasBreakpoint { get; set; } = _ => false;

    public KnownLayer Layer => KnownLayer.Background;

    public void Draw(TextView textView, DrawingContext drawingContext)
    {
        if (!textView.VisualLinesValid) return;
        foreach (var line in textView.VisualLines)
        {
            int number = line.FirstDocumentLine.LineNumber;
            IBrush? brush = number == CurrentLine ? CurrentBrush
                : number == ErrorLine ? ErrorBrush
                : HasBreakpoint(number) ? BreakpointBrush : null;
            if (brush == null) continue;
            drawingContext.FillRectangle(brush,
                new Rect(0, line.VisualTop - textView.VerticalOffset, textView.Bounds.Width, line.Height));
        }
    }
}

/// <summary>
/// The word under the cursor, marked wherever it shows on the screen (as the TTLSim Hopper editor
/// <c>he</c> does): whole words only, letter case counting.
/// </summary>
public sealed class WordHighlighter : IBackgroundRenderer
{
    private static readonly IBrush LightBrush = new SolidColorBrush(Color.FromArgb(0x55, 0x9E, 0xC8, 0xF0));
    private static readonly IBrush DarkBrush = new SolidColorBrush(Color.FromArgb(0x60, 0x3A, 0x6E, 0xA5));

    /// <summary>The word to mark, or "" for none.</summary>
    public string Word { get; set; } = "";

    /// <summary>Dark Mode's colour.</summary>
    public bool Dark { get; set; }

    public KnownLayer Layer => KnownLayer.Selection;

    public void Draw(TextView textView, DrawingContext drawingContext)
    {
        if (Word.Length == 0 || !textView.VisualLinesValid || textView.Document == null) return;
        var brush = Dark ? DarkBrush : LightBrush;
        foreach (var visual in textView.VisualLines)
        {
            var line = visual.FirstDocumentLine;
            string text = textView.Document.GetText(line);
            foreach (int column in WordColumns(text, Word))
            {
                var segment = new AvaloniaEdit.Document.TextSegment { StartOffset = line.Offset + column, Length = Word.Length };
                foreach (var rect in BackgroundGeometryBuilder.GetRectsForSegment(textView, segment))
                    drawingContext.FillRectangle(brush, rect);
            }
        }
    }

    /// <summary>Where <paramref name="word"/> stands whole in <paramref name="line"/> (0-based columns).</summary>
    public static IEnumerable<int> WordColumns(string line, string word)
    {
        static bool Part(char c) => char.IsLetterOrDigit(c) || c == '_';
        if (word.Length == 0) yield break;
        int at = 0;
        while ((at = line.IndexOf(word, at, StringComparison.Ordinal)) >= 0)
        {
            bool whole = (at == 0 || !Part(line[at - 1])) && (at + word.Length == line.Length || !Part(line[at + word.Length]));
            if (whole) yield return at;
            at += word.Length;
        }
    }
}
