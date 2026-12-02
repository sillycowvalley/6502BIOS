using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Documents;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;

namespace Hopper6502;

/// <summary>
/// Help → Quick Reference: Hopper Assembly (Docs/Assembler.md) and the BIOS system calls
/// (Docs/API.md), drawn from their Markdown, with a contents list and Find; F1 in the editor
/// opens it at the word under the caret.
/// </summary>
public sealed class QuickReferenceWindow : Window
{
    private static readonly FontFamily Mono = new("Cascadia Mono, Consolas, DejaVu Sans Mono, Menlo, monospace");
    private readonly List<DocBlock> blocks = new();
    private readonly List<Control> rendered = new();
    private readonly ListBox contents = new() { Width = 230 };
    private readonly ScrollViewer scroller = new() { HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled };
    private readonly TextBox findBox = new() { Watermark = "A call, keyword or mnemonic", Width = 220 };
    private readonly TextBlock note = new() { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8, 0, 0, 0) };

    /// <param name="pages">(title, Markdown) of each page, in order.</param>
    public QuickReferenceWindow(IEnumerable<(string Title, string Markdown)> pages)
    {
        Title = "Quick Reference";
        Width = 1000;
        Height = 720;
        MinWidth = 640;
        MinHeight = 400;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;

        var stack = new StackPanel { Margin = new Thickness(14, 8, 14, 14), Spacing = 6 };
        var entries = new List<(string Text, int Block)>();
        foreach (var (title, markdown) in pages)
        {
            foreach (var block in QuickReference.Parse(markdown))
            {
                var control = Render(block);
                if (block.Kind is DocBlockKind.Heading1 or DocBlockKind.Heading2)
                    entries.Add(((block.Kind == DocBlockKind.Heading1 ? "" : "    ") + string.Concat(QuickReference.Inline(block.Text).Select(p => p.Text)), blocks.Count));
                blocks.Add(block);
                rendered.Add(control);
                stack.Children.Add(control);
            }
        }
        scroller.Content = stack;
        contents.ItemsSource = entries.Select(e => e.Text).ToList();
        contents.SelectionChanged += (_, _) =>
        {
            if (contents.SelectedIndex >= 0) Show(entries[contents.SelectedIndex].Block);
        };

        var findButton = new Button { Content = "Find" };
        findButton.Click += (_, _) => Find(findBox.Text ?? "");
        findBox.KeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter) { Find(findBox.Text ?? ""); e.Handled = true; }
        };
        var top = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, Margin = new Thickness(10, 8, 10, 4), Children = { findBox, findButton, note } };

        var left = new Border { Classes = { "view" }, Child = contents, Margin = new Thickness(10, 0, 0, 10) };
        var right = new Border { Classes = { "view" }, Child = scroller, Margin = new Thickness(8, 0, 10, 10) };
        var dock = new DockPanel();
        DockPanel.SetDock(top, Dock.Top);
        DockPanel.SetDock(left, Dock.Left);
        dock.Children.Add(top);
        dock.Children.Add(left);
        dock.Children.Add(right);
        Content = dock;
    }

    /// <summary>The blocks shown, for tests.</summary>
    internal IReadOnlyList<DocBlock> Blocks => blocks;

    /// <summary>The block last shown by Find or the contents, for tests.</summary>
    internal int ShownBlock { get; private set; } = -1;

    /// <summary>Shows the entry for a word (F1, or the Find box). False if there is none.</summary>
    public bool Find(string word)
    {
        word = word.Trim();
        findBox.Text = word;
        int index = QuickReference.Find(blocks, word);
        if (index < 0)
        {
            note.Text = $"Nothing found for '{word}'.";
            return false;
        }
        note.Text = "";
        Show(index);
        return true;
    }

    private void Show(int index)
    {
        ShownBlock = index;
        var control = rendered[index];
        Avalonia.Threading.Dispatcher.UIThread.Post(() =>
        {
            var at = control.TranslatePoint(new Point(0, 0), (Visual)scroller.Content!);
            if (at != null) scroller.Offset = new Vector(0, Math.Max(0, at.Value.Y - 6));
        }, Avalonia.Threading.DispatcherPriority.Background);
    }

    private static Control Render(DocBlock block)
    {
        switch (block.Kind)
        {
            case DocBlockKind.Heading1:
            case DocBlockKind.Heading2:
            case DocBlockKind.Heading3:
                var heading = Text(block.Text);
                heading.FontWeight = FontWeight.Bold;
                heading.FontSize = block.Kind == DocBlockKind.Heading1 ? 22 : block.Kind == DocBlockKind.Heading2 ? 17 : 14;
                heading.Margin = new Thickness(0, block.Kind == DocBlockKind.Heading3 ? 6 : 12, 0, 0);
                heading.Bind(TextBlock.ForegroundProperty, heading.GetResourceObservable("Win7Caption"));
                return heading;
            case DocBlockKind.Code:
                var code = new Border
                {
                    Padding = new Thickness(8, 6),
                    Child = new SelectableTextBlock { Text = block.Text, FontFamily = Mono, FontSize = 12 },
                };
                code.Bind(Border.BackgroundProperty, code.GetResourceObservable("Win7Margin"));
                return code;
            case DocBlockKind.Table:
                return Table(block.Rows!);
            case DocBlockKind.Bullet:
                var bullet = Text("•  " + block.Text);
                bullet.Margin = new Thickness(12, 0, 0, 0);
                return bullet;
            case DocBlockKind.Rule:
                var rule = new Border { Height = 1, Margin = new Thickness(0, 6) };
                rule.Bind(Border.BackgroundProperty, rule.GetResourceObservable("Win7Line"));
                return rule;
            default:
                return Text(block.Text);
        }
    }

    private static SelectableTextBlock Text(string markdown)
    {
        var block = new SelectableTextBlock { TextWrapping = TextWrapping.Wrap };
        foreach (var (text, code) in QuickReference.Inline(markdown))
            block.Inlines!.Add(code ? new Run(text) { FontFamily = Mono, FontSize = 12 } : new Run(text));
        return block;
    }

    private static Control Table(IReadOnlyList<IReadOnlyList<string>> rows)
    {
        int columns = rows.Max(r => r.Count);
        var grid = new Grid { HorizontalAlignment = HorizontalAlignment.Left };
        for (int c = 0; c < columns; c++) grid.ColumnDefinitions.Add(new ColumnDefinition(c == columns - 1 ? GridLength.Star : GridLength.Auto));
        for (int r = 0; r < rows.Count; r++)
        {
            grid.RowDefinitions.Add(new RowDefinition(GridLength.Auto));
            for (int c = 0; c < rows[r].Count; c++)
            {
                var cell = Text(rows[r][c]);
                cell.Margin = new Thickness(0, 1, 18, 1);
                if (r == 0) cell.FontWeight = FontWeight.Bold;
                Grid.SetRow(cell, r);
                Grid.SetColumn(cell, c);
                grid.Children.Add(cell);
            }
        }
        return new Border { Child = grid, Padding = new Thickness(0, 2), MaxWidth = 900, HorizontalAlignment = HorizontalAlignment.Left };
    }
}
