using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media;
using AvaloniaEdit;
using AvaloniaEdit.Document;
using AvaloniaEdit.Search;

namespace Hopper6502;

/// <summary>The files: tabs, editors, opening and saving, reloading what another editor saved, and the Edit menu.</summary>
public partial class MainView
{
    private readonly List<SourceDocument> documents = new();
    private int untitledCount;


    /// <summary>The document in the selected tab.</summary>
    internal SourceDocument? ActiveDocument => documents.FirstOrDefault(d => ReferenceEquals(d.Tab, Tabs.SelectedItem));

    /// <summary>The active editor, if any (the listing's, read only, when its tab is selected).</summary>
    internal TextEditor? ActiveEditor => ActiveDocument?.Editor
        ?? (listingTab != null && ReferenceEquals(Tabs.SelectedItem, listingTab) ? listingEditor : null);

    private static bool SamePath(string? a, string? b) =>
        a != null && b != null && string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase);

    private SourceDocument? FindDocument(string? path) => documents.FirstOrDefault(d => SamePath(d.Path, path));

    /// <summary>A file's text for the assembler and Go To Definition: the editor's if it is open, else the disk's.</summary>
    internal string? TextOf(string path)
    {
        var doc = FindDocument(path);
        if (doc != null) return doc.Text;
        return HostFiles.TryReadText(path);
    }

    // ---- Tabs and editors ----

    /// <summary>Ctrl+wheel over an editor: a point larger or smaller, in every editor.</summary>
    private void OnEditorWheel(object? sender, PointerWheelEventArgs e)
    {
        if ((e.KeyModifiers & KeyModifiers.Control) == 0 || e.Delta.Y == 0) return;
        SetEditorFontSize(Settings.EditorFontSize + (e.Delta.Y > 0 ? 1 : -1));
        e.Handled = true;
    }

    /// <summary>Sets every editor's font size (kept in the settings), within the limits.</summary>
    internal void SetEditorFontSize(double size)
    {
        Settings.EditorFontSize = Math.Clamp(Math.Round(size), AppSettings.MinEditorFontSize, AppSettings.MaxEditorFontSize);
        foreach (var doc in documents) doc.Editor.FontSize = Settings.EditorFontSize;
    }

    private SourceDocument CreateDocument()
    {
        var editor = new TextEditor
        {
            ShowLineNumbers = true,
            FontFamily = Fonts.Code,
            FontSize = Settings.EditorFontSize,
            HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto,
            VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto,
            LineNumbersForeground = new SolidColorBrush(Color.Parse("#2B91AF")),
        };
        editor.Bind(TextEditor.BackgroundProperty, editor.GetResourceObservable("Win7ViewBack"));
        editor.Bind(TextEditor.ForegroundProperty, editor.GetResourceObservable("Win7Text"));
        editor.AddHandler(PointerWheelChangedEvent, OnEditorWheel, RoutingStrategies.Tunnel);   // before the editor scrolls
        KeepSelectionWhileHidden(editor);
        editor.Options.ConvertTabsToSpaces = true;
        editor.Options.IndentationSize = 4;
        editor.Options.EnableHyperlinks = false;
        editor.Options.HighlightCurrentLine = true;

        var margin = new BreakpointMargin();
        var highlighter = new LineHighlighter();
        editor.TextArea.LeftMargins.Insert(0, margin);
        editor.TextArea.LeftMargins.Add(new Border { Width = 6 });
        editor.TextArea.TextView.BackgroundRenderers.Add(highlighter);

        var name = new TextBlock { VerticalAlignment = Avalonia.Layout.VerticalAlignment.Center };
        SourceDocument? made = null;
        var tab = new TabItem { Header = TabHeader(name, () => _ = CloseDocument(made!)), Content = new Border { Classes = { "view" }, Child = editor } };
        var doc = new SourceDocument(editor, tab, margin, highlighter) { HeaderText = name };
        made = doc;
        margin.HasBreakpoint = line => HasBreakpoint(doc, line);
        highlighter.HasBreakpoint = margin.HasBreakpoint;
        margin.LineClicked += line => ToggleBreakpoint(doc, line);
        tab.PointerPressed += (_, e) =>
        {
            if (e.GetCurrentPoint(tab).Properties.IsMiddleButtonPressed) _ = CloseDocument(doc);
        };
        editor.TextChanged += (_, _) => UpdateView();
        editor.TextArea.Caret.PositionChanged += (_, _) => UpdateCaret();
        editor.Document.Changed += (_, e) => ShiftBreakpoints(doc, e);
        editor.TextArea.TextView.PointerPressed += (_, e) =>
        {
            // Ctrl+click goes to the definition, as in Visual Studio
            if (e.KeyModifiers == KeyModifiers.Control && e.GetCurrentPoint(editor).Properties.IsLeftButtonPressed)
                Dispatcher(() => OnGoToDefinition(this, new RoutedEventArgs()));
        };
        ApplyColours(doc);
        WireNavigation(doc);
        documents.Add(doc);
        Tabs.Items.Add(tab);
        return doc;
    }

    /// <summary>
    /// An editor in a tab that is not shown loses its laid-out lines. When its tab comes back, a
    /// render can come before the layout (closing a tooltip renders at once), and AvaloniaEdit's
    /// selection layer then throws VisualLinesInvalidException. So a hidden editor holds no
    /// selection: it is put away when the editor leaves the window and put back once the editor
    /// is laid out again.
    /// </summary>
    internal static void KeepSelectionWhileHidden(TextEditor editor)
    {
        var area = editor.TextArea;
        AvaloniaEdit.Editing.Selection? saved = null;
        area.DetachedFromVisualTree += (_, _) =>
        {
            if (area.Selection.IsEmpty) return;
            saved = area.Selection;
            area.ClearSelection();
        };
        area.AttachedToVisualTree += (_, _) =>
        {
            if (saved == null) return;
            var selection = saved;
            saved = null;
            Avalonia.Threading.Dispatcher.UIThread.Post(() =>
            {
                if (area.Selection.IsEmpty && area.Document != null &&
                    selection.SurroundingSegment.EndOffset <= area.Document.TextLength)
                    area.Selection = selection;
            }, Avalonia.Threading.DispatcherPriority.Loaded);
        };
    }

    /// <summary>A tab's header: its name and a little close cross, as Visual Studio's tabs have.</summary>
    private static StackPanel TabHeader(TextBlock name, Action close)
    {
        var cross = new Button
        {
            Classes = { "tabclose" },
            Content = "\u2715",
            Focusable = false,
            VerticalAlignment = Avalonia.Layout.VerticalAlignment.Center,
        };
        ToolTip.SetTip(cross, "Close (Ctrl+F4)");
        cross.Click += (_, e) => { e.Handled = true; close(); };
        return new StackPanel
        {
            Orientation = Avalonia.Layout.Orientation.Horizontal,
            Spacing = 4,
            Children = { name, cross },
        };
    }

    private static void Dispatcher(Action action) => Avalonia.Threading.Dispatcher.UIThread.Post(action);

    /// <summary>The colouring for the current theme.</summary>
    private void ApplyColours(SourceDocument doc)
    {
        var transformers = doc.Editor.TextArea.TextView.LineTransformers;
        if (doc.Colorizer != null) transformers.Remove(doc.Colorizer);
        doc.Colorizer = new AsmColorizer(Dark || Settings.DarkMode);
        transformers.Add(doc.Colorizer);
        doc.WordMarks.Dark = Dark || Settings.DarkMode;
        doc.Editor.LineNumbersForeground = new SolidColorBrush(Color.Parse(Dark || Settings.DarkMode ? "#5A9BB5" : "#2B91AF"));
        doc.Editor.TextArea.TextView.Redraw();
    }

    private void NewDocument()
    {
        var doc = CreateDocument();
        doc.UntitledNumber = ++untitledCount;
        Tabs.SelectedItem = doc.Tab;
        UpdateView();
    }

    /// <summary>Opens a file in a tab (or selects its tab if it is open already).</summary>
    internal SourceDocument? OpenFile(string path, bool activate = true, string? ownerProgram = null)
    {
        string full = Path.GetFullPath(path);
        var doc = FindDocument(full);
        if (doc == null)
        {
            string text;
            try
            {
                text = HostFiles.Current.ReadText(full);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                Report($"Could not open {full}: {ex.Message}", MessageLevel.Error);
                return null;
            }
            // an empty untitled tab is replaced by the first file opened
            var blank = documents.Count == 1 && documents[0].Path == null && !documents[0].Changed && documents[0].Text.Length == 0
                ? documents[0] : null;
            doc = CreateDocument();
            doc.Path = full;
            doc.SavedText = text;
            doc.Editor.Text = text;
            doc.Editor.Document.UndoStack.ClearAll();
            doc.OwnerProgram = ownerProgram;
            Watch(doc);
            Settings.AddRecent(full);
            RebuildRecentMenu();
            if (blank != null) RemoveDocument(blank);
        }
        if (activate) Tabs.SelectedItem = doc.Tab;
        UpdateView();
        return doc;
    }

    private void RemoveDocument(SourceDocument doc)
    {
        doc.Watcher?.Dispose();
        documents.Remove(doc);
        if (doc.Path == null) places.Forget(doc.PlaceKey);   // an untitled tab cannot be reopened
        Tabs.Items.Remove(doc.Tab);
    }

    private async Task CloseDocument(SourceDocument doc)
    {
        if (!await MayDiscard(doc)) return;
        RemoveDocument(doc);
        if (documents.Count == 0) NewDocument();
        UpdateView();
    }

    private void OnActiveDocumentChanged()
    {
        UpdateView();
        ShowCurrentLine();
    }

    // ---- The File menu ----

    private void OnNew(object? sender, RoutedEventArgs e)
    {
        LeavingPlace();
        NewDocument();
    }

    private async void OnNewApplet(object? sender, RoutedEventArgs e) => await NewProgram(applet: true);

    /// <summary>File → New Hopper Program (Hopper mode): asks for a folder and a name, writes the program, opens it.</summary>
    private async void OnNewHopperProgram(object? sender, RoutedEventArgs e)
    {
        string? folder = await Platform.PickFolderAsync(Top, "The folder for the new Hopper program", SourceFolder());
        if (folder == null) return;
        string? name = await InputDialog.Ask("New Hopper Program", "Its name (a letter, then letters and digits):", "Hello");
        if (name == null) return;
        try
        {
            string path = Templates.CreateHopperProgram(folder, name.Trim());
            OpenFile(path);
            Report($"Created {path}. F5 builds and debugs it, Ctrl+F5 runs it.");
        }
        catch (Exception ex) when (ex is IOException or ArgumentException or UnauthorizedAccessException)
        {
            Report(ex.Message, MessageLevel.Error);
        }
    }

    private async void OnNewRomProgram(object? sender, RoutedEventArgs e) => await NewProgram(applet: false);

    /// <summary>File → New Applet / New ROM Program: asks for a folder and a name, writes the program, opens it.</summary>
    private async Task NewProgram(bool applet)
    {
        string? folder = await Platform.PickFolderAsync(Top,
            applet ? "The folder for the new applet" : "The folder for the new ROM program", SourceFolder());
        if (folder == null) return;
        string? name = await InputDialog.Ask(applet ? "New Applet" : "New ROM Program",
            "Its name (a letter, then letters and digits):", applet ? "Hello" : "HelloRom");
        if (name == null) return;
        CreateProgram(folder, name.Trim(), applet);
    }

    /// <summary>Writes a new program from its template, opens it and sets Run Mode to match. Returns its path, or null.</summary>
    internal string? CreateProgram(string folder, string name, bool applet)
    {
        try
        {
            string path;
            if (applet)
            {
                string? applets = RomImage.FindApplet(Path.Combine("System", "Definitions.asm")) is { } definitions
                    ? Path.GetDirectoryName(Path.GetDirectoryName(definitions)) : null;
                var (program, copied) = Templates.CreateApplet(folder, name, applets ?? Path.Combine(HostFiles.Current.AppFolder, "Applets"));
                path = program;
                foreach (string c in copied) Report($"Copied {c} (the System units and the BIOS interface the applet uses).");
            }
            else
            {
                path = Templates.CreateRomProgram(folder, name);
            }
            Settings.RunMode = applet ? RunMode.BiosApplet : RunMode.RomProgram;
            RomModeMenu.IsChecked = !applet;
            AppletModeMenu.IsChecked = applet;
            OpenFile(path);
            Report($"Created {path}. F5 builds and runs it ({(applet ? "Run Mode: BIOS applet" : "Run Mode: ROM program")}).");
            return path;
        }
        catch (Exception ex) when (ex is IOException or ArgumentException or UnauthorizedAccessException)
        {
            Report(ex.Message, MessageLevel.Error);
            return null;
        }
    }

    private async void OnOpen(object? sender, RoutedEventArgs e)
    {
        var files = await Platform.PickToOpenAsync(Top, new FilePick(hopperMode ? "Open Hopper" : "Open Hopper Assembly")
        {
            StartFolder = SourceFolder(),
            AllowMultiple = true,
            Kinds = hopperMode ? new[] { FilePick.HopperFiles, FilePick.AllFiles } : new[] { FilePick.AsmFiles, FilePick.AllFiles },
        });
        if (files.Count > 0) LeavingPlace();
        foreach (string chosen in files) OpenFile(chosen);
    }

    /// <summary>Asks for one file to open (starting in the active file's folder); its path, or null.</summary>
    private async Task<string?> PickOne(FilePick pick)
    {
        var files = await Platform.PickToOpenAsync(Top, pick with { StartFolder = pick.StartFolder ?? SourceFolder() });
        return files.Count > 0 ? files[0] : null;
    }

    /// <summary>Where Open and Save As start: the active file's folder, else the last file's.</summary>
    private string? SourceFolder()
    {
        string? file = ActiveDocument?.Path ?? Settings.RecentFiles.FirstOrDefault();
        string? folder = file != null ? Path.GetDirectoryName(Path.GetFullPath(file)) : null;
        return folder != null && HostFiles.Current.FolderExists(folder) ? folder : null;
    }

    private async void OnSave(object? sender, RoutedEventArgs e)
    {
        if (ActiveDocument is { } doc) await Save(doc);
    }

    private async void OnSaveAs(object? sender, RoutedEventArgs e)
    {
        if (ActiveDocument is { } doc) await SaveAs(doc);
    }

    private async void OnSaveAll(object? sender, RoutedEventArgs e)
    {
        foreach (var doc in documents.Where(d => d.Changed).ToList())
            if (!await Save(doc)) return;
    }

    /// <summary>Saves a document to its file (asking for one if it has none).</summary>
    private async Task<bool> Save(SourceDocument doc)
    {
        if (doc.Path == null) return await SaveAs(doc);
        if (HostFiles.Current.IsReadOnly(doc.Path))
        {
            Report($"{doc.FileName} is one of the built-in files, which stay as they are: save your version under another name.", MessageLevel.Warning);
            return await SaveAs(doc);
        }
        string text = doc.Text;
        string before = doc.SavedText;
        try
        {
            doc.SavedText = text;           // before the write, so the watcher's notice of it is not taken for another program's
            HostFiles.Current.WriteText(doc.Path, text);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            doc.SavedText = before;         // not saved
            Report($"Could not save {doc.FileName}: {ex.Message}", MessageLevel.Error);
            UpdateView();
            return false;
        }
        doc.SavedText = text;
        UpdateView();
        return true;
    }

    private async Task<bool> SaveAs(SourceDocument doc)
    {
        string? chosen = await Platform.PickToSaveAsync(Top, new FilePick("Save Hopper Assembly")
        {
            StartFolder = SourceFolder(),
            SuggestedName = doc.FileName,
            DefaultExtension = "asm",
            Kinds = new[] { FilePick.AsmFiles },
        });
        if (chosen == null) return false;
        doc.Path = Path.GetFullPath(chosen);
        Settings.AddRecent(doc.Path);
        RebuildRecentMenu();
        bool saved = await Save(doc);
        Watch(doc);
        return saved;
    }

    private async void OnReload(object? sender, RoutedEventArgs e)
    {
        if (ActiveDocument is not { Path: not null } doc) return;
        if (doc.Changed && await SaveChangesDialog.Ask(doc.FileName, discardOnly: true) != SaveChangesAnswer.DontSave) return;
        LoadFromDisk(doc);
    }

    private async void OnCloseTab(object? sender, RoutedEventArgs e)
    {
        if (ActiveDocument is { } doc) await CloseDocument(doc);
        else if (listingTab != null && ReferenceEquals(Tabs.SelectedItem, listingTab)) CloseListing();
    }

    /// <summary>True when a document has no unsaved edits, or they were saved or may be thrown away.</summary>
    private async Task<bool> MayDiscard(SourceDocument doc)
    {
        if (!doc.Changed) return true;
        return await SaveChangesDialog.Ask(doc.FileName) switch
        {
            SaveChangesAnswer.Save => await Save(doc),
            SaveChangesAnswer.DontSave => true,
            _ => false,
        };
    }

    private void RebuildRecentMenu()
    {
        var items = new List<MenuItem>();
        int n = 1;
        foreach (string path in Settings.RecentFiles)
        {
            var item = new MenuItem { Header = $"_{n % 10} {Path.GetFileName(path)}" };
            ToolTip.SetTip(item, path);
            string target = path;
            item.Click += (_, _) =>
            {
                if (HostFiles.Current.FileExists(target)) { LeavingPlace(); OpenFile(target); }
                else Report($"{target} is no longer there.", MessageLevel.Warning);
            };
            items.Add(item);
            n++;
        }
        if (items.Count == 0) items.Add(new MenuItem { Header = "(none)", IsEnabled = false });
        RecentMenu.ItemsSource = items;
    }

    // ---- Changes made by another editor ----

    /// <summary>Reloads a document when its file is saved by another program.</summary>
    private void Watch(SourceDocument doc)
    {
        doc.Watcher?.Dispose();
        doc.Watcher = doc.Path == null ? null : HostFiles.Current.Watch(doc.Path, () => doc.ReloadPending = true);
    }

    /// <summary>The file changed on disk: our own save is ignored; anything else replaces the text unless it has unsaved edits.</summary>
    private void ReloadFromDisk(SourceDocument doc)
    {
        if (doc.Path == null || !HostFiles.Current.FileExists(doc.Path)) return;
        string disk;
        try
        {
            disk = HostFiles.Current.ReadText(doc.Path);
        }
        catch (IOException)
        {
            doc.ReloadPending = true; // still being written: try again on the next tick
            return;
        }
        if (disk == doc.SavedText) return;
        if (doc.Changed)
        {
            Report($"{doc.FileName} changed on disk; your unsaved edits here are kept. Reload (Ctrl+R) to take the file's version.", MessageLevel.Warning);
            return;
        }
        LoadFromDisk(doc, disk);
        Report($"{doc.FileName} was changed by another program and has been reloaded.");
    }

    private void LoadFromDisk(SourceDocument doc, string? text = null)
    {
        if (doc.Path == null) return;
        try
        {
            text ??= HostFiles.Current.ReadText(doc.Path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Report($"Could not read {doc.FileName}: {ex.Message}", MessageLevel.Error);
            return;
        }
        var caret = doc.Editor.TextArea.Caret.Offset;
        double scroll = doc.Editor.TextArea.TextView.VerticalOffset;
        doc.SavedText = text;
        doc.Loading = true;
        try
        {
            doc.Editor.Document.Text = text;
        }
        finally
        {
            doc.Loading = false;
        }
        doc.Editor.Document.UndoStack.ClearAll();
        doc.Editor.TextArea.Caret.Offset = Math.Min(caret, text.Length);
        doc.Editor.ScrollToVerticalOffset(scroll);
        UpdateView();
    }

    // ---- The Edit menu ----

    private void OnUndo(object? sender, RoutedEventArgs e) => ActiveEditor?.Undo();
    private void OnRedo(object? sender, RoutedEventArgs e) => ActiveEditor?.Redo();
    private void OnCut(object? sender, RoutedEventArgs e) => ActiveEditor?.Cut();
    private void OnDelete(object? sender, RoutedEventArgs e) => ActiveEditor?.Delete();
    private void OnSelectAll(object? sender, RoutedEventArgs e) => ActiveEditor?.SelectAll();

    private void OnCopy(object? sender, RoutedEventArgs e)
    {
        if (Terminal.IsFocused) OnConsoleCopy(sender, e);
        else ActiveEditor?.Copy();
    }

    private void OnPaste(object? sender, RoutedEventArgs e)
    {
        if (Terminal.IsFocused) OnConsolePaste(sender, e);
        else ActiveEditor?.Paste();
    }

    private void OnFind(object? sender, RoutedEventArgs e) => OpenSearch(replace: false);
    private void OnReplace(object? sender, RoutedEventArgs e) => OpenSearch(replace: true);

    private void OpenSearch(bool replace)
    {
        var editor = ActiveEditor;
        if (editor == null) return;
        var panel = editor.SearchPanel;
        if (panel == null) return;
        panel.IsReplaceMode = replace;
        string selected = editor.SelectedText;
        if (!string.IsNullOrEmpty(selected) && !selected.Contains('\n')) panel.SearchPattern = selected;
        panel.Open();
        Dispatcher(() => panel.Reactivate());
    }

    private async void OnGoToLine(object? sender, RoutedEventArgs e)
    {
        var editor = ActiveEditor;
        if (editor == null) return;
        string? answer = await InputDialog.Ask("Go To Line",
            $"Line number (1 - {editor.Document.LineCount}):", editor.TextArea.Caret.Line.ToString());
        if (int.TryParse(answer, out int line)) GoToLine(editor, line, 1);
    }

    private static void GoToLine(TextEditor editor, int line, int column)
    {
        line = Math.Clamp(line, 1, editor.Document.LineCount);
        var docLine = editor.Document.GetLineByNumber(line);
        editor.TextArea.Caret.Offset = docLine.Offset + Math.Clamp(column - 1, 0, docLine.Length);
        editor.TextArea.Caret.BringCaretToView();
        editor.ScrollToLine(line);
        editor.TextArea.Focus();
    }

    /// <summary>Opens a file (if need be) and puts the caret at a line and column.</summary>
    internal void GoTo(string path, int line, int column, bool markError = false)
    {
        var doc = OpenFile(path);
        if (doc == null) return;
        foreach (var d in documents) d.Highlighter.ErrorLine = 0;
        if (markError) doc.Highlighter.ErrorLine = line;
        doc.Editor.TextArea.TextView.InvalidateLayer(AvaloniaEdit.Rendering.KnownLayer.Background);
        Dispatcher(() => GoToLine(doc.Editor, line, column));
    }

    /// <summary>F12: the declaration of the name under the caret, or the file of a uses line.</summary>
    private void OnGoToDefinition(object? sender, RoutedEventArgs e)
    {
        var doc = ActiveDocument;
        if (doc == null) return;
        var caret = doc.Editor.TextArea.Caret;
        var line = doc.Editor.Document.GetLineByNumber(caret.Line);
        string text = doc.Editor.Document.GetText(line);
        string from = doc.Path ?? Path.Combine(Environment.CurrentDirectory, doc.FileName);

        if (DefinitionFinder.UsesPathOn(text) is { } uses)
        {
            string? target = BuildService.ResolveUses(from, uses);
            if (target != null)
            {
                LeavingPlace();
                if (OpenFile(target, ownerProgram: ProgramFor(doc)) is { } unit)
                    Dispatcher(() => GoToLine(unit.Editor, 1, 1));        // at its top
            }
            else Report($"uses \"{uses}\": the file was not found.", MessageLevel.Warning);
            return;
        }
        string word = DefinitionFinder.WordAt(text, caret.Column - 1);
        if (word.Length == 0) return;
        if (IsReservedWord(word))
        {
            SetStatus($"No definition of {word} found.");
            return;
        }
        string? program = ProgramFor(doc);
        var files = new List<string>();
        if (program != null) files.AddRange(DefinitionFinder.Closure(program, TextOf));
        if (lastBuild != null) files.AddRange(lastBuild.Files);
        files.AddRange(documents.Where(d => d.Path != null).Select(d => d.Path!));
        files = files.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        var found = DefinitionFinder.Find(word, from, files, TextOf);
        if (found == null)
        {
            SetStatus($"No definition of {word} found.");
            return;
        }
        LeavingPlace();
        var opened = FindDocument(found.Path) == null;
        GoTo(found.Path, found.Line, found.Column);
        if (opened && FindDocument(found.Path) is { } newDoc) newDoc.OwnerProgram = program;
        SetStatus($"{word}: {Path.GetFileName(found.Path)}, line {found.Line}");
    }

    /// <summary>The program a document belongs to: itself if it is one, else the program it was opened from, else the last built.</summary>
    private string? ProgramFor(SourceDocument doc) =>
        BuildService.ChooseProgram(doc.Path, TextOf, doc.OwnerProgram, lastProgram,
            documents.Where(d => d.Path != null).Select(d => d.Path!));
}
