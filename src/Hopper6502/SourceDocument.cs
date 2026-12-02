using Avalonia.Controls;
using AvaloniaEdit;

namespace Hopper6502;

/// <summary>One open file: its tab, its editor and what the IDE remembers about it.</summary>
internal sealed class SourceDocument
{
    public SourceDocument(TextEditor editor, TabItem tab, BreakpointMargin margin, LineHighlighter highlighter)
    {
        Editor = editor;
        Tab = tab;
        Margin = margin;
        Highlighter = highlighter;
    }

    /// <summary>The file (full path), or null for a new file not yet saved.</summary>
    public string? Path { get; set; }

    public TextEditor Editor { get; }
    public TabItem Tab { get; }
    public BreakpointMargin Margin { get; }
    public LineHighlighter Highlighter { get; }

    /// <summary>Marks the word under the cursor wherever it shows.</summary>
    public WordHighlighter WordMarks { get; } = new();
    /// <summary>The file's name on its tab, beside the close cross.</summary>
    public TextBlock HeaderText { get; init; } = new();

    /// <summary>What the place stack calls this tab: its path, or "untitled:N".</summary>
    public string PlaceKey => Path ?? $"untitled:{UntitledNumber}";

    /// <summary>The colouring now in the editor (replaced when View → Dark Mode changes).</summary>
    public AsmColorizer? Colorizer { get; set; }

    /// <summary>The text as last saved or opened: the document is "changed" when it differs.</summary>
    public string SavedText { get; set; } = "";

    /// <summary>Watches the file for saves by another editor.</summary>
    public FileSystemWatcher? Watcher { get; set; }

    /// <summary>Set by the watcher (on its thread); the window's timer reloads.</summary>
    public volatile bool ReloadPending;

    /// <summary>The program this unit was opened from (for building when the unit is active).</summary>
    public string? OwnerProgram { get; set; }

    /// <summary>True while the text is replaced from disk: breakpoints keep their line numbers.</summary>
    public bool Loading { get; set; }

    /// <summary>A number for "Untitled" documents.</summary>
    public int UntitledNumber { get; set; }

    public string Text => Editor.Text ?? "";

    public bool Changed => Text != SavedText;

    public string FileName => Path != null ? System.IO.Path.GetFileName(Path) : $"Untitled{UntitledNumber}.asm";
}
