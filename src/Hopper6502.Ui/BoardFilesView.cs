using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// Tools → Board Files: the files on the emulated CompactFlash card (v2) or flash (v3): the
/// running board's, else the image file's, refreshed each second, with Copy to Board and Save to PC.
/// </summary>
public sealed class BoardFilesView : HostedView
{
    private readonly Func<byte[]?> listing;
    private readonly Func<byte[]?>? wholeDisk;
    private readonly string disk;
    private readonly Func<string, bool> copyToBoard;
    private readonly ListBox list = new() { SelectionMode = SelectionMode.Single };
    private readonly TextBlock summary = new() { Margin = new Thickness(0, 6, 0, 0) };
    private readonly DispatcherTimer timer;
    private BoardFileSystem? fileSystem;
    private string shown = "";

    /// <param name="listing">The disk's bytes now, enough to list the files (null if there is none yet).</param>
    /// <param name="copyToBoard">Copies a PC file to the board (the main window's Copy File to Board).</param>
    /// <param name="wholeDisk">All of the disk's bytes, to save a file (null: <paramref name="listing"/> has them all).</param>
    /// <param name="disk">What the disk is called: "card" or "flash".</param>
    public BoardFilesView(Func<byte[]?> listing, Func<string, bool> copyToBoard, Func<byte[]?>? wholeDisk = null, string disk = "card")
    {
        this.listing = listing;
        this.wholeDisk = wholeDisk;
        this.disk = disk;
        this.copyToBoard = copyToBoard;
        Title = "Board Files";
        OpenSize = new Size(430, 420);
        MinimumSize = new Size(340, 260);
        list.FontFamily = Fonts.Code;
        list.FontSize = 12;

        Button Make(string text, EventHandler<Avalonia.Interactivity.RoutedEventArgs> click)
        {
            var b = new Button { Content = text, MinWidth = 90 };
            b.Click += click;
            return b;
        }
        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 6,
            Margin = new Thickness(0, 8, 0, 0),
            Children =
            {
                Make("Refresh", (_, _) => Refresh(force: true)),
                Make("Copy to Board…", async (_, _) => await CopyToBoard()),
                Make("Save to PC…", async (_, _) => await SaveToPc()),
                Make("Close", (_, _) => Close()),
            },
        };
        var group = new HeaderedContentControl { Header = $"Files on the {disk}", Content = list };
        group.Classes.Add("group");
        var panel = new DockPanel { Margin = new Thickness(10) };
        DockPanel.SetDock(buttons, Dock.Bottom);
        DockPanel.SetDock(summary, Dock.Bottom);
        panel.Children.Add(buttons);
        panel.Children.Add(summary);
        panel.Children.Add(group);
        Content = panel;

        timer = new DispatcherTimer(TimeSpan.FromSeconds(1), DispatcherPriority.Background, (_, _) => Refresh(force: false));
    }

    protected override void Opened()
    {
        Refresh(force: true);
        timer.Start();
    }

    protected override void Closing() => timer.Stop();

    /// <summary>The lines in the list, for tests.</summary>
    internal IReadOnlyList<string> Lines => list.ItemsSource as IReadOnlyList<string> ?? Array.Empty<string>();

    /// <summary>The line under the list, for tests.</summary>
    internal string Summary => summary.Text ?? "";

    /// <summary>Reads the disk again; the list changes only if the files did.</summary>
    internal void Refresh(bool force)
    {
        var bytes = listing();
        fileSystem = bytes != null ? new BoardFileSystem(bytes) : null;
        var lines = fileSystem?.Files
            .Select(f => $"{f.Name,-20}  {f.Length,6} bytes{(f.IsExecutable ? "  program" : "")}").ToList() ?? new List<string>();
        string text = fileSystem == null ? $"There is no {disk} image yet: start the board."
            : !fileSystem.IsFormatted ? $"The {disk} is not formatted: type FORMAT at the BIOS prompt (or run an applet; the IDE formats it first)."
            : $"{fileSystem.Files.Count} file(s), {fileSystem.FreeBytes} bytes free.";
        string key = string.Join("\n", lines) + text;
        if (!force && key == shown) return;
        shown = key;
        object? selected = list.SelectedItem;
        list.ItemsSource = lines;
        if (selected is string s && lines.Contains(s)) list.SelectedItem = s;
        summary.Text = text;
    }

    private async Task CopyToBoard()
    {
        var top = TopLevel.GetTopLevel(this);
        if (top == null) return;
        var files = await Host.Platform.PickToOpenAsync(top, new FilePick($"Copy a file to the emulated board's {disk}"));
        string? chosen = files.Count > 0 ? files[0] : null;
        if (chosen != null) copyToBoard(chosen);
    }

    /// <summary>A file's bytes from the whole disk (for tests too), or null.</summary>
    internal byte[]? ReadFile(string name)
    {
        if (wholeDisk == null) return fileSystem?.Read(name);
        byte[]? all = wholeDisk();
        return all == null ? null : new BoardFileSystem(all).Read(name);
    }

    private async Task SaveToPc()
    {
        if (list.SelectedItem is not string line || fileSystem == null) return;
        string name = line.Split(' ', StringSplitOptions.RemoveEmptyEntries)[0];
        byte[]? bytes = ReadFile(name);
        if (bytes == null) return;
        var top = TopLevel.GetTopLevel(this);
        if (top == null) return;
        if (await Host.Platform.SaveToComputerAsync(top, $"Save {name} on this computer", name, bytes) is { } said) summary.Text = said;
    }
}
