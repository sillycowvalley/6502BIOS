using System.Runtime.InteropServices.JavaScript;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Threading;

namespace Hopper6502;

/// <summary>
/// Keeps an element with the id <see cref="TerminalView.RecorderConsoleId"/> over the page's
/// console (wwwroot/page.js), as the Windows app's console carries that UI Automation id: TTLSim's
/// video Recorder finds it in the browser's window and zooms to it. Looked at four times a
/// second; the element moves when the console does and hides while it is not showing. Shared by
/// the IDE in the browser and the board page.
/// </summary>
public static partial class ConsoleMarker
{
    [JSImport("mark", "page")] private static partial void Mark(string id, double x, double y, double width, double height);

    /// <summary>Follows a console; nothing if page.js does not load.</summary>
    public static async Task FollowAsync(Control console)
    {
        try
        {
            await JSHost.ImportAsync("page", "../page.js");
        }
        catch (JSException)
        {
            return;
        }
        Rect shown = default;
        var timer = new DispatcherTimer(TimeSpan.FromMilliseconds(250), DispatcherPriority.Background, (_, _) =>
        {
            var rect = Where(console);
            if (rect == shown) return;
            shown = rect;
            try
            {
                Mark(TerminalView.RecorderConsoleId, rect.X, rect.Y, rect.Width, rect.Height);
            }
            catch (JSException)
            {
            }
        });
        timer.Start();
    }

    /// <summary>The console's rectangle on the page (CSS pixels, Avalonia's units in the browser), or empty while it is not showing.</summary>
    private static Rect Where(Control console)
    {
        if (!console.IsEffectivelyVisible || TopLevel.GetTopLevel(console) is not { } top) return default;
        var corner = console.TranslatePoint(new Point(0, 0), top);
        return corner is { } at && console.Bounds.Width > 0 ? new Rect(at, console.Bounds.Size) : default;
    }
}
