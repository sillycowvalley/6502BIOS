using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// View → Screen: what a monitor on the v3 board's video card shows, 640 x 480 dots, in a window beside the
/// console. It is drawn again when the card's picture changes, as large as the window takes, by whole
/// pixels a dot when it can be. The keys pressed in it are the keyboard's on the board's keyboard and mouse card,
/// by their places, so it types as a US keyboard whatever the PC's layout.
/// </summary>
public sealed class ScreenView : HostedView
{
    private readonly Func<EmulatorSession?> session;
    private readonly Picture picture = new();
    private readonly DispatcherTimer timer;
    private object? drawn;

    /// <param name="session">The machine running now, or null.</param>
    public ScreenView(Func<EmulatorSession?> session)
    {
        this.session = session;
        Title = "Screen and keyboard (the v3 board's cards)";
        Focusable = true;
        FocusAdorner = null;
        OpenSize = new Size(VideoCard.Width + 16, VideoCard.Height + 16);
        MinimumSize = new Size(336, 256);
        Content = new Border { Background = Brushes.Black, Child = picture };
        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(33), DispatcherPriority.Background, (_, _) => Refresh());
    }

    protected override void Opened()
    {
        timer.Start();
        Focus();
    }

    protected override void Closing()
    {
        timer.Stop();
        session()?.Keyboard?.AllKeysUp();
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        Focus();
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        int usage = KeyboardUsage.Of(e.PhysicalKey);
        if (usage == 0 || session()?.Keyboard is not { } keyboard) return;
        keyboard.KeyDown(usage);                // held, the PC repeats it: the card passes over a key already down
        // at full speed the board's own repeat would start before a finger can let go: the PC's repeat serves
        if (session()!.FullSpeed && usage is < 0xE0 or > 0xE7) keyboard.KeyUp(usage);
        e.Handled = true;
    }

    protected override void OnKeyUp(KeyEventArgs e)
    {
        int usage = KeyboardUsage.Of(e.PhysicalKey);
        if (usage == 0 || session()?.Keyboard is not { } keyboard) return;
        keyboard.KeyUp(usage);
        e.Handled = true;
    }

    /// <summary>A key let go in another window would stay down here.</summary>
    protected override void OnLostFocus(Avalonia.Interactivity.RoutedEventArgs e)
    {
        base.OnLostFocus(e);
        session()?.Keyboard?.AllKeysUp();
    }

    /// <summary>Draws the card's picture if it changed.</summary>
    internal void Refresh()
    {
        var machine = session();
        object? now = machine?.ScreenState;
        if (Equals(now, drawn)) return;
        drawn = now;
        picture.Note = machine == null ? "No program is running." : now == null ? "The v2 board has no video card (Debug → Board)." : null;
        if (now != null) machine!.RenderScreen(picture.Dots);
        picture.Show();
    }

    /// <summary>The dots, 0xFFRRGGBB each, or a line of text when there is no picture.</summary>
    private sealed class Picture : Control
    {
        private readonly WriteableBitmap bitmap = new(new PixelSize(VideoCard.Width, VideoCard.Height), new Vector(96, 96), PixelFormat.Bgra8888, AlphaFormat.Opaque);

        public int[] Dots { get; } = new int[VideoCard.Width * VideoCard.Height];

        public string? Note { get; set; } = "No program is running.";

        public Picture() => RenderOptions.SetBitmapInterpolationMode(this, BitmapInterpolationMode.None);

        public void Show()
        {
            using (var buffer = bitmap.Lock())
            {
                for (int row = 0; row < VideoCard.Height; row++)
                    Marshal.Copy(Dots, row * VideoCard.Width, buffer.Address + row * buffer.RowBytes, VideoCard.Width);
            }
            InvalidateVisual();
        }

        public override void Render(DrawingContext context)
        {
            if (Note != null)
            {
                var text = new FormattedText(Note, System.Globalization.CultureInfo.CurrentCulture, FlowDirection.LeftToRight, Typeface.Default, 12, Brushes.LightGray);
                context.DrawText(text, new Point((Bounds.Width - text.Width) / 2, (Bounds.Height - text.Height) / 2));
                return;
            }
            double scale = Math.Min(Bounds.Width / VideoCard.Width, Bounds.Height / VideoCard.Height);
            if (scale >= 1) scale = Math.Floor(scale);
            var size = new Size(VideoCard.Width * scale, VideoCard.Height * scale);
            context.DrawImage(bitmap, new Rect(0, 0, VideoCard.Width, VideoCard.Height),
                new Rect(new Point(Math.Floor((Bounds.Width - size.Width) / 2), Math.Floor((Bounds.Height - size.Height) / 2)), size));
        }
    }
}
