namespace Hopper6502;

/// <summary>A line in Messages: its text, and the place in a source it is about (double-click goes there).</summary>
public sealed class MessageItem
{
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

    /// <summary>For the message's colour (Win7.axaml styles TextBlock.error and TextBlock.warning).</summary>
    public bool IsError => Level == MessageLevel.Error;

    public bool IsWarning => Level == MessageLevel.Warning;

    public override string ToString() => Text;
}

public enum MessageLevel { Info, Warning, Error }

/// <summary>A line in Call Stack.</summary>
/// <summary>A row of the Locals pane: a variable or a watch, its value and its type.</summary>
public sealed class LocalItem
{
    public LocalItem(HopperValue value, bool watch = false)
    {
        Value = value;
        Name = value.Name;
        Text = value.Value;
        Type = value.Type;
        IsWatch = watch;
        Tip = $"{value.Name} = {value.Value}" + (value.Type.Length > 0 ? $" ({value.Type})" : "");
    }

    public HopperValue Value { get; }
    public string Name { get; }
    public string Text { get; }
    public string Type { get; }
    public bool IsWatch { get; }
    public string Tip { get; }
}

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
