using Avalonia.Controls;

namespace Hopper6502;

/// <summary>
/// The IDE's window on Windows: it holds the main view (src/Hopper6502.Ui), puts itself back
/// where it was, takes the view's title, and asks about unsaved edits before it closes.
/// </summary>
public sealed class MainWindow : Window
{
    private readonly WindowLayout layout;
    private bool closeConfirmed;

    public MainWindow() : this(Array.Empty<string>()) { }

    /// <summary>Opens the files given (or those open last time).</summary>
    public MainWindow(IReadOnlyList<string> startFiles)
    {
        Width = 1440;
        Height = 900;
        MinWidth = 1150;
        MinHeight = 680;
        layout = new WindowLayout(this, SavedSettings.Current.MainWindow);
        View = new MainView(startFiles);
        Content = View;
        DesktopWindows.MainView = View;
        Title = View.Title;
        View.TitleChanged += title => Title = title;
        View.ExitRequested += Close;
        Closing += async (_, e) =>
        {
            if (!closeConfirmed && View.HasChanges)
            {
                e.Cancel = true;
                if (!await View.MayCloseAsync()) return;
                closeConfirmed = true;
                Close();
                return;
            }
            SavedSettings.Current.MainWindow = layout.Placement;
            View.Shutdown();
        };
    }

    /// <summary>The IDE's screen in the window.</summary>
    public MainView View { get; }
}
