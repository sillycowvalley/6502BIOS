using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// View → Pins: the sixteen lines of the v3 board's GPIO card, line 15 on the left. An output is a round lamp,
/// lit while it is high; an input is a square switch, filled while it is held high, which a click flips.
/// Under each are its line's number and, dimmer, the BIOS's pin number (line n is pin 16 + n).
/// </summary>
public sealed class PinsView : HostedView
{
    private readonly Func<EmulatorSession?> session;
    private readonly Strip strip;
    private readonly DispatcherTimer timer;

    /// <param name="session">The machine running now, or null.</param>
    public PinsView(Func<EmulatorSession?> session)
    {
        this.session = session;
        Title = "Pins (the v3 board's GPIO card)";
        OpenSize = new Size(620, 124);
        MinimumSize = new Size(460, 114);
        strip = new Strip(line =>
        {
            this.session()?.FlipInput(line);
            Refresh();
        });
        Content = strip;
        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(33), DispatcherPriority.Background, (_, _) => Refresh());
    }

    protected override void Opened()
    {
        Refresh();
        timer.Start();
    }

    protected override void Closing() => timer.Stop();

    /// <summary>Draws the lines if they changed.</summary>
    internal void Refresh()
    {
        var machine = session();
        strip.Show(machine?.Pins, machine == null ? "No program is running." : "The v2 board has no GPIO card (Debug → Board).");
    }

    /// <summary>Where a line's lamp or switch is, for tests.</summary>
    internal Point CentreOf(int line) => strip.TranslatePoint(strip.Cell(line).Center, this) ?? default;

    /// <summary>The cells and the two words in hex, or a line of text when there is no card.</summary>
    private sealed class Strip : Control
    {
        private static readonly IBrush LampOn = new SolidColorBrush(Color.FromRgb(70, 230, 90)), LampOff = new SolidColorBrush(Color.FromRgb(20, 60, 28));
        private static readonly IBrush SwitchOn = new SolidColorBrush(Color.FromRgb(240, 160, 40));
        private static readonly IPen Edge = new Pen(new SolidColorBrush(Color.FromRgb(150, 150, 150)));
        private readonly Action<int> flip;
        private PinsState? state;
        private string note = "";

        public Strip(Action<int> flip) => this.flip = flip;

        public void Show(PinsState? now, string why)
        {
            if (Equals(now, state) && why == note) return;
            state = now;
            note = why;
            InvalidateVisual();
        }

        public Rect Cell(int line)
        {
            double pitch = Math.Min(48, (Bounds.Width - 36) / 16);
            double size = Math.Min(pitch - 6, 30);
            double left = (Bounds.Width - 16 * pitch - 12) / 2;
            return new Rect(left + (15 - line) * pitch + (line < 8 ? 12 : 0) + (pitch - size) / 2, 12, size, size);
        }

        private static FormattedText Text(string text, double size, IBrush? brush = null) =>
            new(text, System.Globalization.CultureInfo.CurrentCulture, FlowDirection.LeftToRight, Typeface.Default, size, brush ?? Brushes.LightGray);

        public override void Render(DrawingContext context)
        {
            context.FillRectangle(new SolidColorBrush(Color.FromRgb(24, 26, 30)), new Rect(Bounds.Size));
            if (state is not { } pins)
            {
                var text = Text(note, 12);
                context.DrawText(text, new Point((Bounds.Width - text.Width) / 2, (Bounds.Height - text.Height) / 2));
                return;
            }
            for (int line = 0; line < 16; line++)
            {
                var cell = Cell(line);
                bool high = (pins.Lines >> line & 1) != 0;
                if ((pins.Direction >> line & 1) != 0) context.DrawEllipse(high ? LampOn : LampOff, Edge, cell.Center, cell.Width / 2, cell.Height / 2);
                else context.DrawRectangle(high ? SwitchOn : null, Edge, cell);
                var number = Text($"{line}", 12);
                context.DrawText(number, new Point(cell.Center.X - number.Width / 2, cell.Bottom + 3));
                var pin = Text($"{16 + line}", 10, Brushes.Gray);
                context.DrawText(pin, new Point(cell.Center.X - pin.Width / 2, cell.Bottom + 19));
            }
            var words = Text($"lines {pins.Lines:X4}   outputs {pins.Direction:X4}   round: an output   square: an input, click to flip it   grey: the pin number", 12);
            context.DrawText(words, new Point((Bounds.Width - words.Width) / 2, Cell(0).Bottom + 40));
        }

        protected override void OnPointerPressed(PointerPressedEventArgs e)
        {
            base.OnPointerPressed(e);
            if (state is not { } pins || !e.GetCurrentPoint(this).Properties.IsLeftButtonPressed) return;
            for (int line = 0; line < 16; line++)
                if (Cell(line).Contains(e.GetPosition(this)) && (pins.Direction >> line & 1) == 0) flip(line);
        }
    }
}
