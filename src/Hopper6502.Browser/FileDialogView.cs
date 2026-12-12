using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;

namespace Hopper6502;

/// <summary>
/// File → Open, Save As and the other file dialogs in the browser: the IDE's files (the built-in
/// BIOS, Interface, Applets, Benchmarks and Docs, and the user's own) in a list, a folder at a
/// time, as the Windows dialogs show the disk.
/// </summary>
public sealed class FileDialogView : HostedView
{
    private enum Mode { Open, Save, Folder }

    private readonly IFileStore store;
    private readonly FilePick pick;
    private readonly Mode mode;
    private readonly TextBlock where = new() { VerticalAlignment = VerticalAlignment.Center, TextTrimming = Avalonia.Media.TextTrimming.CharacterEllipsis };
    private readonly ListBox list = new();
    private readonly ComboBox kinds = new() { MinWidth = 180 };
    private readonly TextBox name = new();
    private readonly TextBlock problem = new() { Foreground = Avalonia.Media.Brushes.Firebrick, TextWrapping = Avalonia.Media.TextWrapping.Wrap };
    private string folder;
    private List<string> chosen = new();

    private FileDialogView(IFileStore store, FilePick pick, Mode mode)
    {
        this.store = store;
        this.pick = pick;
        this.mode = mode;
        Title = pick.Title;
        OpenSize = new Size(520, 460);
        MinimumSize = new Size(400, 340);
        list.SelectionMode = mode == Mode.Open && pick.AllowMultiple ? SelectionMode.Multiple : SelectionMode.Single;
        folder = pick.StartFolder is { } start && store.FolderExists(start) ? BrowserFileStore.Normal(start) : BrowserFileStore.ProjectsFolder;
        name.Text = pick.SuggestedName ?? "";

        kinds.ItemsSource = pick.Kinds.Select(k => $"{k.Name} ({string.Join(", ", k.Patterns)})").ToList();
        kinds.SelectedIndex = 0;
        kinds.SelectionChanged += (_, _) => Fill();

        var up = new Button { Content = "Up", MinWidth = 60 };
        up.Click += (_, _) =>
        {
            if (Path.GetDirectoryName(folder) is { } parent) Go(parent);
        };
        var newFolder = new Button { Content = "New Folder…" };
        newFolder.Click += async (_, _) => await NewFolder();
        var top = new DockPanel { Margin = new Thickness(0, 0, 0, 6) };
        var topButtons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        topButtons.Children.Add(up);
        if (mode != Mode.Open) topButtons.Children.Add(newFolder);
        DockPanel.SetDock(topButtons, Dock.Right);
        top.Children.Add(topButtons);
        top.Children.Add(where);

        list.DoubleTapped += (_, _) => Enter();
        list.SelectionChanged += (_, _) =>
        {
            if (mode == Mode.Save && list.SelectedItem is Entry { IsFolder: false } entry) name.Text = entry.Name;
        };

        var main = new Button { Content = mode switch { Mode.Save => "Save", Mode.Folder => "Choose This Folder", _ => "Open" }, MinWidth = 80, IsDefault = true };
        main.Click += (_, _) => Finish();
        var cancel = new Button { Content = "Cancel", MinWidth = 80, IsCancel = true };
        cancel.Click += (_, _) => RequestClose();
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, HorizontalAlignment = HorizontalAlignment.Right };
        buttons.Children.Add(main);
        buttons.Children.Add(cancel);

        var bottom = new StackPanel { Spacing = 6, Margin = new Thickness(0, 8, 0, 8) };
        if (mode == Mode.Save)
        {
            bottom.Children.Add(new TextBlock { Text = "File name:" });
            bottom.Children.Add(name);
        }
        if (mode != Mode.Folder) bottom.Children.Add(kinds);
        bottom.Children.Add(problem);

        var panel = new DockPanel { Margin = new Thickness(12) };
        DockPanel.SetDock(top, Dock.Top);
        DockPanel.SetDock(buttons, Dock.Bottom);
        DockPanel.SetDock(bottom, Dock.Bottom);
        panel.Children.Add(top);
        panel.Children.Add(buttons);
        panel.Children.Add(bottom);
        panel.Children.Add(new Border { Classes = { "view" }, Child = list });
        Content = panel;
        Fill();
    }

    /// <summary>A line of the list: a folder (shown with a / after it) or a file.</summary>
    private sealed record Entry(string Path, string Name, bool IsFolder)
    {
        public override string ToString() => IsFolder ? Name + "/" : Name;
    }

    private void Go(string to)
    {
        folder = BrowserFileStore.Normal(to);
        problem.Text = "";
        Fill();
    }

    private void Fill()
    {
        bool readOnly = store.IsReadOnly(folder + "/x");
        where.Text = folder + (readOnly ? "   (the IDE's own files: read only)" : "");
        var patterns = pick.Kinds.Count > 0 && kinds.SelectedIndex >= 0 ? pick.Kinds[kinds.SelectedIndex].Patterns : new[] { "*" };
        var entries = new List<Entry>();
        foreach (string path in store.Entries(folder))
        {
            string entryName = Path.GetFileName(path);
            if (entryName.StartsWith('.')) continue;                    // the session's own folder
            if (store.FolderExists(path)) entries.Add(new Entry(path, entryName, true));
            else if (mode != Mode.Folder && patterns.Any(p => Matches(entryName, p))) entries.Add(new Entry(path, entryName, false));
        }
        list.ItemsSource = entries.OrderBy(e => !e.IsFolder).ThenBy(e => e.Name, StringComparer.OrdinalIgnoreCase).ToList();
    }

    private static bool Matches(string fileName, string pattern) =>
        pattern == "*" || pattern == "*.*"
        || (pattern.StartsWith("*.", StringComparison.Ordinal) && fileName.EndsWith(pattern[1..], StringComparison.OrdinalIgnoreCase))
        || string.Equals(fileName, pattern, StringComparison.OrdinalIgnoreCase);

    private void Enter()
    {
        if (list.SelectedItem is Entry { IsFolder: true } entry) Go(entry.Path);
        else if (list.SelectedItem is Entry) Finish();
    }

    private async Task NewFolder()
    {
        string? answer = await InputDialog.Ask("New Folder", $"A new folder in {folder}:", "New Folder");
        if (string.IsNullOrWhiteSpace(answer)) return;
        try
        {
            string path = Path.Combine(folder, answer.Trim());
            store.CreateFolder(path);
            Go(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
        {
            problem.Text = ex.Message;
        }
    }

    private void Finish()
    {
        switch (mode)
        {
            case Mode.Folder:
                if (list.SelectedItem is Entry { IsFolder: true } inside) folder = inside.Path;
                if (store.IsReadOnly(folder + "/x"))
                {
                    problem.Text = "The IDE's own folders stay as they are: choose one of yours (in /Projects, say).";
                    return;
                }
                chosen = new List<string> { folder };
                break;
            case Mode.Save:
                string typed = (name.Text ?? "").Trim();
                if (typed.Length == 0 || typed.IndexOfAny(new[] { '/', '\\', ':', '*', '?', '"', '<', '>', '|' }) >= 0)
                {
                    problem.Text = "That name cannot be used.";
                    return;
                }
                if (pick.DefaultExtension is { } extension && !Path.HasExtension(typed)) typed += "." + extension;
                string path = Path.Combine(folder, typed);
                if (store.IsReadOnly(path))
                {
                    problem.Text = "The IDE's own folders stay as they are: save in one of yours (in /Projects, say).";
                    return;
                }
                if (pick.OverwritePrompt && store.FileExists(path) && problem.Text != Replace(typed))
                {
                    problem.Text = Replace(typed);
                    return;
                }
                chosen = new List<string> { path };
                break;
            default:
                var files = list.SelectedItems?.OfType<Entry>().Where(e => !e.IsFolder).Select(e => e.Path).ToList() ?? new List<string>();
                if (files.Count == 0)
                {
                    if (list.SelectedItem is Entry { IsFolder: true } entry) Go(entry.Path);
                    return;
                }
                chosen = files;
                break;
        }
        RequestClose();
    }

    private static string Replace(string fileName) => $"{fileName} is there already. Click Save again to replace it.";

    /// <summary>Files to open; none when cancelled.</summary>
    public static async Task<IReadOnlyList<string>> OpenAsync(IFileStore store, FilePick pick)
    {
        var dialog = new FileDialogView(store, pick, Mode.Open);
        await Host.Platform.Windows.ShowDialogAsync(dialog);
        return dialog.chosen;
    }

    /// <summary>Where to save; null when cancelled.</summary>
    public static async Task<string?> SaveAsync(IFileStore store, FilePick pick)
    {
        var dialog = new FileDialogView(store, pick, Mode.Save);
        await Host.Platform.Windows.ShowDialogAsync(dialog);
        return dialog.chosen.FirstOrDefault();
    }

    /// <summary>A folder; null when cancelled.</summary>
    public static async Task<string?> FolderAsync(IFileStore store, string title, string? start)
    {
        var dialog = new FileDialogView(store, new FilePick(title) { StartFolder = start }, Mode.Folder);
        await Host.Platform.Windows.ShowDialogAsync(dialog);
        return dialog.chosen.FirstOrDefault();
    }
}
