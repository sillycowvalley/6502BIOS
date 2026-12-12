using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

/// <summary>Moving around the sources as the TTLSim editor he does: places, back, swap, the title, word marks, tab crosses.</summary>
public class NavigationTests
{
    private static EditorPlace P(string file, int line) => new(file, line, line, 1);

    [Fact]
    public void BackReturnsThePlacesLeftInTurn()
    {
        var stack = new PlaceStack();
        stack.Push(P("a", 1));
        stack.Push(P("b", 2));
        Assert.Equal(P("b", 2), stack.Back(P("c", 3)));
        Assert.Equal(P("a", 1), stack.Back(P("b", 2)));
        Assert.Null(stack.Back(P("a", 1)));
    }

    [Fact]
    public void SwapPressedTwiceComesBack()
    {
        var stack = new PlaceStack();
        stack.Push(P("a", 1));
        Assert.Equal(P("a", 1), stack.Swap(P("b", 5)));
        Assert.Equal(P("b", 5), stack.Swap(P("a", 1)));
        Assert.Equal(1, stack.Count);
    }

    [Fact]
    public void SwapStraightAfterBackReturnsToWhereBackLeft()
    {
        var stack = new PlaceStack();
        stack.Push(P("a", 1));
        Assert.Equal(P("a", 1), stack.Back(P("b", 7)));
        Assert.Equal(P("b", 7), stack.Swap(P("a", 1)));
        Assert.Equal(P("a", 1), stack.Back(P("b", 7)));
    }

    [Fact]
    public void TheLastSixteenAreKept()
    {
        var stack = new PlaceStack();
        for (int i = 1; i <= 20; i++) stack.Push(P("f", i));
        Assert.Equal(PlaceStack.Capacity, stack.Count);
        EditorPlace? last = null;
        while (stack.Back(P("x", 0)) is { } p) last = p;
        Assert.Equal(P("f", 5), last);
    }

    [Fact]
    public void WordsAreMarkedWhole()
    {
        Assert.Equal(new[] { 7, 17 }, WordHighlighter.WordColumns("LDA ZP.STRL ; ZP STRL", "STRL").ToArray());
        Assert.Equal(new[] { 10 }, WordHighlighter.WordColumns("LDA STRLX STRL", "STRL").ToArray());
        Assert.Equal("STRL", MainWindow.IdentifierAt("STA ZP.STRL", 8));
        Assert.Equal("", MainWindow.IdentifierAt("LDA #123", 6));
        Assert.True(MainWindow.IsReservedWord("LDA"));
        Assert.False(MainWindow.IsReservedWord("greeting"));
    }

    private static MainWindow Open(string path)
    {
        SavedSettings.Detached = true;
        SavedSettings.Current = new AppSettings { RunMode = RunMode.BiosApplet, FullSpeed = true, SaveHex = false };
        var window = new MainWindow(new[] { path });
        window.Show();
        Dispatcher.UIThread.RunJobs();
        return window;
    }

    private static void Caret(MainWindow window, int line, int column)
    {
        var editor = window.ActiveEditor!;
        var docLine = editor.Document.GetLineByNumber(line);
        editor.TextArea.Caret.Offset = docLine.Offset + column - 1;
        Dispatcher.UIThread.RunJobs();
    }

    private static string HelloOnDisk()
    {
        string root = TestPaths.TempFolder();
        void Copy(string from, string to)
        {
            Directory.CreateDirectory(to);
            foreach (string f in Directory.GetFiles(from, "*.asm")) File.Copy(f, Path.Combine(to, Path.GetFileName(f)));
        }
        Copy(Path.Combine(TestPaths.Root, "Applets", "System"), Path.Combine(root, "Applets", "System"));
        Copy(Path.Combine(TestPaths.Root, "Interface"), Path.Combine(root, "Interface"));
        string path = Path.Combine(root, "Applets", "IdeHello.asm");
        File.WriteAllText(path, TestPaths.HelloSource);
        return path;
    }

    [AvaloniaFact]
    public void UsesLinesDefinitionsBackAndSwap()
    {
        string hello = HelloOnDisk();
        var window = Open(hello);
        string[] lines = TestPaths.HelloSource.Split('\n');
        int usesLine = Array.FindIndex(lines, l => l.Contains("\"System/Print\"")) + 1;

        // a uses line opens its file at the top; the title names the program in brackets
        Caret(window, usesLine, 10);
        window.GoToDefinition();
        Dispatcher.UIThread.RunJobs();
        Assert.EndsWith("Print.asm", window.ActiveDocument!.Path, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(1, window.ActiveEditor!.TextArea.Caret.Line);
        Assert.Contains("[IdeHello.asm]", window.Title);

        // Ctrl+Backspace comes back to the uses line; Ctrl+Tab goes to Print.asm and back again
        window.GoBack();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(hello, window.ActiveDocument!.Path);
        Assert.Equal(usesLine, window.ActiveEditor!.TextArea.Caret.Line);
        Assert.DoesNotContain("[", window.Title);
        window.SwapPlace();
        Dispatcher.UIThread.RunJobs();
        Assert.EndsWith("Print.asm", window.ActiveDocument!.Path, StringComparison.OrdinalIgnoreCase);
        window.SwapPlace();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal(hello, window.ActiveDocument!.Path);

        // a name goes to its definition; a reserved word declares nothing
        int call = Array.FindIndex(lines, l => l.Contains("Print.String")) + 1;
        Caret(window, call, lines[call - 1].IndexOf("String", StringComparison.Ordinal) + 2);
        window.GoToDefinition();
        Dispatcher.UIThread.RunJobs();
        Assert.EndsWith("Print.asm", window.ActiveDocument!.Path, StringComparison.OrdinalIgnoreCase);
        Assert.Matches(@"^\s*String\s*\(", window.ActiveEditor!.Document.GetText(window.ActiveEditor.Document.GetLineByNumber(window.ActiveEditor.TextArea.Caret.Line)));
        window.GoBack();
        Dispatcher.UIThread.RunJobs();
        int ldx = Array.FindIndex(lines, l => l.Contains("LDX #3")) + 1;
        Caret(window, ldx, lines[ldx - 1].IndexOf("LDX", StringComparison.Ordinal) + 2);
        window.GoToDefinition();
        Assert.Equal("No definition of LDX found.", window.Status);
        Assert.Equal("LDX", window.ActiveDocument!.WordMarks.Word);
        window.Close();
    }

    [AvaloniaFact]
    public void TabsHaveACloseCross()
    {
        string hello = HelloOnDisk();
        var window = Open(hello);
        var header = Assert.IsType<StackPanel>(window.ActiveDocument!.Tab.Header);
        var cross = Assert.IsType<Button>(header.Children[1]);
        Assert.Equal("IdeHello.asm", window.ActiveDocument.HeaderText.Text);
        cross.RaiseEvent(new Avalonia.Interactivity.RoutedEventArgs(Button.ClickEvent));
        Dispatcher.UIThread.RunJobs();
        Assert.DoesNotContain(hello, window.OpenPaths);
        window.Close();
    }
}
