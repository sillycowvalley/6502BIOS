using System.ComponentModel;
using System.Runtime.CompilerServices;
using Avalonia;
using Avalonia.Collections;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Layout;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>A row of the profile table, updated in place so the table keeps its sort and selection.</summary>
public sealed class ProfileItem : INotifyPropertyChanged
{
    private long calls, cycles;
    private double percent;

    public ProfileItem(string method) => Method = method;

    public string Method { get; }
    public long Calls { get => calls; set => Set(ref calls, value); }
    public long Cycles { get => cycles; set => Set(ref cycles, value); }
    public double Percent { get => percent; set => Set(ref percent, value); }

    public event PropertyChangedEventHandler? PropertyChanged;

    private void Set<T>(ref T field, T value, [CallerMemberName] string? name = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return;
        field = value;
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
    }
}

/// <summary>Debug → Profile: cycles per method while the board runs, in a table sorted by a click on a heading.</summary>
public sealed class ProfileWindow : Window
{
    private readonly Func<List<ProfileRow>> rows;
    private readonly Action reset;
    private readonly AvaloniaList<ProfileItem> items = new();
    private readonly Dictionary<string, ProfileItem> byMethod = new();
    private readonly DataGridCollectionView view;
    private readonly TextBlock summary = new() { Margin = new Thickness(0, 6, 0, 0) };
    private readonly DispatcherTimer timer;
    private List<ProfileRow> last = new();

    /// <param name="rows">The profile now.</param>
    /// <param name="reset">Starts the profile again from zero.</param>
    public ProfileWindow(Func<List<ProfileRow>> rows, Action reset)
    {
        this.rows = rows;
        this.reset = reset;
        Title = "Profile";
        Width = 720;
        Height = 520;
        MinWidth = 420;
        MinHeight = 300;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ShowInTaskbar = false;

        view = new DataGridCollectionView(items);
        view.SortDescriptions.Add(DataGridSortDescription.FromPath(nameof(ProfileItem.Cycles), ListSortDirection.Descending));
        var grid = new DataGrid
        {
            ItemsSource = view,
            IsReadOnly = true,
            CanUserSortColumns = true,
            CanUserResizeColumns = true,
            GridLinesVisibility = DataGridGridLinesVisibility.Horizontal,
            HeadersVisibility = DataGridHeadersVisibility.Column,
            FontFamily = new Avalonia.Media.FontFamily("Cascadia Mono, Consolas, DejaVu Sans Mono, Menlo, monospace"),
            FontSize = 12,
        };
        grid.Bind(DataGrid.RowBackgroundProperty, grid.GetResourceObservable("Win7ViewBack"));
        grid.Bind(DataGrid.BackgroundProperty, grid.GetResourceObservable("Win7ViewBack"));
        grid.Columns.Add(new DataGridTextColumn { Header = "Method", Binding = new Avalonia.Data.Binding(nameof(ProfileItem.Method)), Width = new DataGridLength(1, DataGridLengthUnitType.Star) });
        grid.Columns.Add(new DataGridTextColumn { Header = "Calls", Binding = new Avalonia.Data.Binding(nameof(ProfileItem.Calls)) { StringFormat = "{0:N0}" }, Width = new DataGridLength(90) });
        grid.Columns.Add(new DataGridTextColumn { Header = "Cycles", Binding = new Avalonia.Data.Binding(nameof(ProfileItem.Cycles)) { StringFormat = "{0:N0}" }, Width = new DataGridLength(110) });
        grid.Columns.Add(new DataGridTextColumn { Header = "%", Binding = new Avalonia.Data.Binding(nameof(ProfileItem.Percent)) { StringFormat = "{0:0.00}" }, Width = new DataGridLength(70) });
        Grid = grid;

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
                Make("Reset", (_, _) => { reset(); byMethod.Clear(); items.Clear(); Refresh(); }),
                Make("Copy", async (_, _) => { if (Clipboard != null) await Clipboard.SetTextAsync(Profiler.ToText(last)); }),
                Make("Close", (_, _) => Close()),
            },
        };
        var group = new HeaderedContentControl { Header = "Cycles per method (click a heading to sort)", Content = new Border { Classes = { "view" }, Child = grid } };
        group.Classes.Add("group");
        var panel = new DockPanel { Margin = new Thickness(10) };
        DockPanel.SetDock(buttons, Dock.Bottom);
        DockPanel.SetDock(summary, Dock.Bottom);
        panel.Children.Add(buttons);
        panel.Children.Add(summary);
        panel.Children.Add(group);
        Content = panel;

        timer = new DispatcherTimer(TimeSpan.FromMilliseconds(500), DispatcherPriority.Background, (_, _) => Refresh());
        Opened += (_, _) => { Refresh(); timer.Start(); };
        Closed += (_, _) => timer.Stop();
    }

    internal DataGrid Grid { get; }

    /// <summary>The rows shown, in the table's order, for tests.</summary>
    internal IReadOnlyList<ProfileItem> Shown => view.Cast<ProfileItem>().ToList();

    internal string Summary => summary.Text ?? "";

    /// <summary>Takes the profile again and updates the table in place.</summary>
    internal void Refresh()
    {
        last = rows();
        foreach (var row in last)
        {
            if (!byMethod.TryGetValue(row.Method, out var item))
            {
                item = new ProfileItem(row.Method);
                byMethod[row.Method] = item;
                items.Add(item);
            }
            item.Calls = row.Calls;
            item.Cycles = row.Cycles;
            item.Percent = row.Percent;
        }
        view.Refresh();
        long total = last.Sum(r => r.Cycles);
        summary.Text = total == 0
            ? "Nothing counted yet: tick Debug → Profile and run the program."
            : $"{total:N0} cycles ({total / 8_000_000.0:0.000} s at 8 MHz) in {last.Count} methods.";
    }
}
