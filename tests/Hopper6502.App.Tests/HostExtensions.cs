using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media.Imaging;

namespace Hopper6502.IdeTests;

/// <summary>The tests' way to the window a view is shown in (MainWindow, or a HostWindow on Windows).</summary>
internal static class HostExtensions
{
    /// <summary>The window holding a view.</summary>
    public static Window HostWindow(this Control view) => (Window)TopLevel.GetTopLevel(view)!;

    /// <summary>Closes the main view's window.</summary>
    public static void Close(this MainView view) => view.HostWindow().Close();

    /// <summary>Shows one of the other screens in its own window, as the IDE does on Windows.</summary>
    public static void Show(this HostedView view) => new HostWindow(view).Show();

    /// <summary>The last frame drawn of the view's window.</summary>
    public static WriteableBitmap? CaptureRenderedFrame(this Control view) => TopLevel.GetTopLevel(view) is { } top ? HeadlessWindowExtensions.CaptureRenderedFrame(top) : null;
}
