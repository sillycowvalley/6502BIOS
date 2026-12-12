using Avalonia.Media;
using AvaloniaEdit.Document;
using AvaloniaEdit.Rendering;

namespace Hopper6502;

/// <summary>
/// Colours Hopper Assembly in the editor from <see cref="AsmClassifier"/>, in Visual Studio's
/// classic colours (and its dark theme's when dark): comments green, strings dark red, numbers
/// dark green, keywords blue, mnemonics dark blue, conditions purple, registers brown,
/// directives grey, types teal.
/// </summary>
public sealed class AsmColorizer : DocumentColorizingTransformer
{
    private readonly Dictionary<AsmKind, IBrush> brushes;
    private TextDocument? document;
    private bool[] blockStarts = Array.Empty<bool>();
    private bool stale = true;

    public AsmColorizer(bool dark) => brushes = BrushesFor(dark);

    /// <summary>The colour of each kind.</summary>
    public static Dictionary<AsmKind, IBrush> BrushesFor(bool dark)
    {
        IBrush B(string light, string night) => new SolidColorBrush(Color.Parse(dark ? night : light));
        return new Dictionary<AsmKind, IBrush>
        {
            [AsmKind.Comment] = B("#008000", "#6A9955"),
            [AsmKind.String] = B("#A31515", "#CE9178"),
            [AsmKind.Number] = B("#098658", "#B5CEA8"),
            [AsmKind.Keyword] = B("#0000FF", "#569CD6"),
            [AsmKind.Mnemonic] = B("#1F3F8F", "#9CDCFE"),
            [AsmKind.Condition] = B("#8B008B", "#C586C0"),
            [AsmKind.Register] = B("#8B4513", "#D7BA7D"),
            [AsmKind.Directive] = B("#808080", "#9B9B9B"),
            [AsmKind.Type] = B("#2B91AF", "#4EC9B0"),
        };
    }

    protected override void ColorizeLine(DocumentLine line)
    {
        var doc = CurrentContext.Document;
        if (!ReferenceEquals(doc, document))
        {
            if (document != null) document.Changed -= OnChanged;
            document = doc;
            document.Changed += OnChanged;
            stale = true;
        }
        if (stale || blockStarts.Length != doc.LineCount)
        {
            var lines = new List<string>(doc.LineCount);
            foreach (var l in doc.Lines) lines.Add(doc.GetText(l));
            blockStarts = AsmClassifier.BlockCommentStarts(lines);
            stale = false;
        }
        bool inBlock = line.LineNumber - 1 < blockStarts.Length && blockStarts[line.LineNumber - 1];
        string text = doc.GetText(line);
        foreach (var span in AsmClassifier.ClassifyLine(text, ref inBlock))
        {
            if (!brushes.TryGetValue(span.Kind, out var brush)) continue;
            int start = line.Offset + span.Start;
            ChangeLinePart(start, start + span.Length, element => element.TextRunProperties.SetForegroundBrush(brush));
        }
    }

    private void OnChanged(object? sender, DocumentChangeEventArgs e) => stale = true;
}
