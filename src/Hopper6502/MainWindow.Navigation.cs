using Avalonia.Input;
using Avalonia.Interactivity;
using AvaloniaEdit;

namespace Hopper6502;

/// <summary>
/// Moving around the sources as the TTLSim Hopper editor <c>he</c> does: a right-click on a
/// <c>uses</c> line opens its file, on a name goes to its definition; leaving a place by a jump
/// pushes it, Ctrl+Backspace goes back and Ctrl+Tab swaps with the last place; the title names
/// the program in brackets while another file is shown; the word under the cursor is marked
/// wherever it shows.
/// </summary>
public partial class MainWindow
{
    private readonly PlaceStack places = new();

    /// <summary>The place stack (for tests).</summary>
    internal PlaceStack Places => places;

    /// <summary>For tests: the status bar's text, and the commands as the keys give them.</summary>
    internal string Status => StatusText.Text ?? "";
    internal void GoToDefinition() => OnGoToDefinition(this, new RoutedEventArgs());
    internal void GoBack() => OnGoBack(this, new RoutedEventArgs());
    internal void SwapPlace() => OnSwapPlace(this, new RoutedEventArgs());

    /// <summary>Wires a new editor tab: right-click goes, the caret marks its word.</summary>
    private void WireNavigation(SourceDocument doc)
    {
        var editor = doc.Editor;
        editor.TextArea.TextView.BackgroundRenderers.Add(doc.WordMarks);
        editor.TextArea.TextView.AddHandler(PointerPressedEvent, (_, e) =>
        {
            if (!e.GetCurrentPoint(editor).Properties.IsRightButtonPressed) return;
            // the caret goes where the right-click was, then on to the uses file or the definition
            if (editor.GetPositionFromPoint(e.GetPosition(editor)) is { } position)
                editor.TextArea.Caret.Position = position;
            e.Handled = true;
            Dispatcher(() => OnGoToDefinition(this, new RoutedEventArgs()));
        }, RoutingStrategies.Tunnel);
        editor.TextArea.Caret.PositionChanged += (_, _) => MarkWordUnderCaret(doc);
    }

    private void MarkWordUnderCaret(SourceDocument doc)
    {
        var caret = doc.Editor.TextArea.Caret;
        if (caret.Line < 1 || caret.Line > doc.Editor.Document.LineCount) return;
        string text = doc.Editor.Document.GetText(doc.Editor.Document.GetLineByNumber(caret.Line));
        string word = IdentifierAt(text, caret.Column - 1);
        if (word == doc.WordMarks.Word) return;
        doc.WordMarks.Word = word;
        doc.Editor.TextArea.TextView.InvalidateLayer(AvaloniaEdit.Rendering.KnownLayer.Selection);
    }

    /// <summary>The identifier (no dots) at a column of a line, or "" (numbers are not marked).</summary>
    internal static string IdentifierAt(string line, int column)
    {
        static bool Part(char c) => char.IsLetterOrDigit(c) || c == '_';
        column = Math.Clamp(column, 0, line.Length);
        int start = column, end = column;
        while (start > 0 && Part(line[start - 1])) start--;
        while (end < line.Length && Part(line[end])) end++;
        string word = line[start..end];
        return word.Length > 0 && (char.IsLetter(word[0]) || word[0] == '_') ? word : "";
    }

    /// <summary>Where the active tab is: its file, the first line shown and the caret.</summary>
    private EditorPlace? CurrentPlace()
    {
        if (ActiveDocument is not { } doc) return null;
        var editor = doc.Editor;
        var top = editor.TextArea.TextView.GetDocumentLineByVisualTop(editor.VerticalOffset);
        var caret = editor.TextArea.Caret;
        return new EditorPlace(doc.PlaceKey, top?.LineNumber ?? 1, caret.Line, caret.Column);
    }

    /// <summary>Pushes the place being left by a jump (Open, New, a uses line, Go To Definition).</summary>
    private void LeavingPlace()
    {
        if (CurrentPlace() is { } here) places.Push(here);
    }

    /// <summary>Ctrl+Backspace: back to the last place left.</summary>
    private void OnGoBack(object? sender, RoutedEventArgs e)
    {
        if (CurrentPlace() is not { } here) return;
        if (places.Back(here) is { } target) ShowPlace(target);
        else SetStatus("No place to go back to.");
    }

    /// <summary>Ctrl+Tab: this place and the last swap; pressed again, it comes back.</summary>
    private void OnSwapPlace(object? sender, RoutedEventArgs e)
    {
        if (CurrentPlace() is not { } here) return;
        if (places.Swap(here) is { } target) ShowPlace(target);
        else SetStatus("No other place yet.");
    }

    /// <summary>Shows a place as it was left: its tab, the same first line at the top, the caret.</summary>
    private void ShowPlace(EditorPlace place)
    {
        SourceDocument? doc = place.File.StartsWith("untitled:", StringComparison.Ordinal)
            ? documents.FirstOrDefault(d => d.PlaceKey == place.File)
            : File.Exists(place.File) ? OpenFile(place.File) : null;
        if (doc == null)
        {
            places.Forget(place.File);
            SetStatus($"{Path.GetFileName(place.File)} is no longer open.");
            return;
        }
        Tabs.SelectedItem = doc.Tab;
        var editor = doc.Editor;
        Dispatcher(() =>
        {
            int line = Math.Clamp(place.Line, 1, editor.Document.LineCount);
            var docLine = editor.Document.GetLineByNumber(line);
            editor.TextArea.Caret.Offset = docLine.Offset + Math.Clamp(place.Column - 1, 0, docLine.Length);
            int top = Math.Clamp(place.TopLine, 1, editor.Document.LineCount);
            editor.ScrollToVerticalOffset(editor.TextArea.TextView.GetVisualTopByDocumentLine(top));
            editor.TextArea.Focus();
        });
        UpdateView();
    }

    /// <summary>The title: the file shown and, while it is not the program, the program in brackets.</summary>
    private string TitleFor(SourceDocument? doc)
    {
        string board = Settings.Board switch
        {
            Hopper6502.Emu.BoardModel.V2 => " (SBC v2)",
            Hopper6502.Emu.BoardModel.V3 => " (SBC v3)",
            _ => " (SBC v1)",
        };
        if (doc == null) return "Hopper 6502 IDE" + board;
        string title = $"{doc.FileName}{(doc.Changed ? " *" : "")}";
        string? program = ProgramFor(doc);
        if (program != null && !string.Equals(Path.GetFullPath(program), doc.Path is { } p ? Path.GetFullPath(p) : "", StringComparison.OrdinalIgnoreCase))
            title += $" [{Path.GetFileName(program)}]";
        return title + " - Hopper 6502 IDE" + board;
    }

    /// <summary>True for a word that declares nothing: a keyword, a type, a mnemonic, a register or a condition.</summary>
    internal static bool IsReservedWord(string word) => AsmClassifier.Classify(word) != AsmKind.Text;
}
