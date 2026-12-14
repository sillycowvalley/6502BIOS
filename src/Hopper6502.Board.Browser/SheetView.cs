using Avalonia;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Control = Avalonia.Controls.Control;

namespace Hopper6502;

/// <summary>
/// An infosheet, browsed as a map: fitted to the pane's width to begin with (a little space
/// round it); the wheel or a pinch zooms about the pointer, a drag moves it, a double-click fits
/// it again. The sheet is held to the pane: one smaller than the pane stays inside it, a larger
/// one moves until the space at its edge is a tenth of its own size on that side.
/// </summary>
public sealed class SheetView : Control
{
    private const double Edge = 12;
    private Bitmap? sheet;
    private double zoom = 1;                  // against the fitted size
    private Vector offset;                    // from the fitted corner
    private Point? dragFrom;
    private double pinchStart = 1;

    public SheetView()
    {
        ClipToBounds = true;
        Focusable = false;
        RenderOptions.SetBitmapInterpolationMode(this, Avalonia.Media.Imaging.BitmapInterpolationMode.HighQuality);
        GestureRecognizers.Add(new PinchGestureRecognizer());
        AddHandler(Gestures.PinchEvent, OnPinch);
        AddHandler(Gestures.PinchEndedEvent, (_, _) => pinchStart = zoom);
    }

    /// <summary>The zoom against the fitted size (1 is fitted), for the bar's percentage.</summary>
    public double Zoom => zoom;

    /// <summary>Raised when the zoom changes.</summary>
    public event Action? ZoomChanged;

    /// <summary>What to say while there is no sheet ("Loading…").</summary>
    public string Note { get; set; } = "";

    public Bitmap? Sheet
    {
        get => sheet;
        set
        {
            sheet = value;
            Fit();
        }
    }

    /// <summary>Fits the sheet to the pane's width again.</summary>
    public void Fit()
    {
        zoom = 1;
        offset = default;
        ZoomChanged?.Invoke();
        InvalidateVisual();
    }

    private double FitScale => sheet == null ? 1 : Math.Max(0.01, (Bounds.Width - 2 * Edge) / sheet.Size.Width);

    /// <summary>The sheet's place in the pane.</summary>
    private Rect Placed()
    {
        if (sheet == null) return default;
        double scale = FitScale * zoom;
        double width = sheet.Size.Width * scale, height = sheet.Size.Height * scale;
        double baseX = (Bounds.Width - sheet.Size.Width * FitScale) / 2;
        return new Rect(baseX + offset.X, Edge + offset.Y, width, height);
    }

    /// <summary>Moves the offset so the sheet keeps to the pane.</summary>
    private void Hold()
    {
        if (sheet == null) return;
        var r = Placed();
        double Clamp(double at, double size, double pane, double fitted)
        {
            double low, high;
            if (size <= pane) { low = 0; high = pane - size; }
            else { low = pane - size - size / 10; high = size / 10; }
            return Math.Clamp(at, low, high) - fitted;
        }
        double baseX = (Bounds.Width - sheet.Size.Width * FitScale) / 2;
        double x = Clamp(r.X, r.Width, Bounds.Width, baseX);
        double y = r.Height <= Bounds.Height - Edge ? 0 : Clamp(r.Y, r.Height, Bounds.Height, Edge);
        offset = new Vector(x, y);
    }

    private void ZoomAbout(Point at, double newZoom)
    {
        if (sheet == null) return;
        newZoom = Math.Clamp(newZoom, 0.25, 8);
        var r = Placed();
        double ratio = newZoom / zoom;
        // the point under the pointer stays under it
        double newX = at.X - (at.X - r.X) * ratio, newY = at.Y - (at.Y - r.Y) * ratio;
        zoom = newZoom;
        double baseX = (Bounds.Width - sheet.Size.Width * FitScale) / 2;
        offset = new Vector(newX - baseX, newY - Edge);
        Hold();
        ZoomChanged?.Invoke();
        InvalidateVisual();
    }

    protected override void OnPointerWheelChanged(PointerWheelEventArgs e)
    {
        base.OnPointerWheelChanged(e);
        if (Math.Abs(e.Delta.X) > Math.Abs(e.Delta.Y) && (e.KeyModifiers & KeyModifiers.Control) == 0)
        {
            offset += new Vector(e.Delta.X * 40, 0);           // a sideways wheel moves it
            Hold();
            InvalidateVisual();
        }
        else ZoomAbout(e.GetPosition(this), zoom * Math.Pow(1.1, e.Delta.Y));
        e.Handled = true;
    }

    private void OnPinch(object? sender, PinchEventArgs e)
    {
        ZoomAbout(new Point(e.ScaleOrigin.X * Bounds.Width, e.ScaleOrigin.Y * Bounds.Height), pinchStart * e.Scale);
        e.Handled = true;
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        if (e.ClickCount == 2) { Fit(); e.Handled = true; return; }
        dragFrom = e.GetPosition(this);
        e.Pointer.Capture(this);
        Cursor = new Cursor(StandardCursorType.SizeAll);
        e.Handled = true;
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
        if (dragFrom is not Point from) return;
        var now = e.GetPosition(this);
        offset += now - from;
        dragFrom = now;
        Hold();
        InvalidateVisual();
    }

    protected override void OnPointerReleased(PointerReleasedEventArgs e)
    {
        base.OnPointerReleased(e);
        dragFrom = null;
        e.Pointer.Capture(null);
        Cursor = Cursor.Default;
    }

    protected override void OnSizeChanged(Avalonia.Controls.SizeChangedEventArgs e)
    {
        base.OnSizeChanged(e);
        Hold();
        InvalidateVisual();
    }

    public override void Render(DrawingContext context)
    {
        context.FillRectangle(new SolidColorBrush(Color.Parse("#E9E6DF")), new Rect(Bounds.Size));
        if (sheet == null)
        {
            var text = new FormattedText(Note, System.Globalization.CultureInfo.InvariantCulture, FlowDirection.LeftToRight, Typeface.Default, 14, new SolidColorBrush(Color.Parse("#8A8780")));
            context.DrawText(text, new Point(Edge * 2, Edge * 2));
            return;
        }
        var r = Placed();
        context.FillRectangle(new SolidColorBrush(Color.FromArgb(0x30, 0, 0, 0)), r.Translate(new Vector(2, 3)));
        context.DrawImage(sheet, new Rect(sheet.Size), r);
    }
}
