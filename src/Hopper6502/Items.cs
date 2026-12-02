using Avalonia.Media;

namespace Hopper6502;

/// <summary>A line in Messages: its text, and the place in a source it is about (double-click goes there).</summary>
public sealed class MessageItem
{
    private static readonly IBrush ErrorBrush = new SolidColorBrush(Color.FromRgb(0xC0, 0x20, 0x20));
    private static readonly IBrush WarningBrush = new SolidColorBrush(Color.FromRgb(0xA0, 0x60, 0x10));

    public MessageItem(string text, string? path = null, int line = 0, int column = 0, MessageLevel level = MessageLevel.Info)
    {
        Text = text;
        Path = path;
        Line = line;
        Column = column;
        Level = level;
    }

    public string Text { get; }
    public string? Path { get; }
    public int Line { get; }
    public int Column { get; }
    public MessageLevel Level { get; }

    /// <summary>Errors red, warnings brown, the rest in the theme's text colour.</summary>
    public IBrush? Brush => Level switch
    {
        MessageLevel.Error => ErrorBrush,
        MessageLevel.Warning => WarningBrush,
        _ => null,
    };

    public override string ToString() => Text;
}

public enum MessageLevel { Info, Warning, Error }

/// <summary>A line in Call Stack.</summary>
public sealed class StackItem
{
    public StackItem(StackFrame frame)
    {
        Frame = frame;
        Text = frame.Line is { } l ? $"{frame.Method}  line {l.Line}" : $"{frame.Method}  0x{frame.Address:X4}";
        Tip = frame.Line is { } k ? $"{System.IO.Path.GetFileName(k.Path)}, line {k.Line}, at 0x{frame.Address:X4}" : $"0x{frame.Address:X4}";
    }

    public StackFrame Frame { get; }
    public string Text { get; }
    public string Tip { get; }
}
