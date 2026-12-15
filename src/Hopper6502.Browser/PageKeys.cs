using System.Runtime.InteropServices.JavaScript;

namespace Hopper6502;

/// <summary>
/// Leaves the browser's own keys to the browser (wwwroot/pagekeys.js, deciding with
/// <see cref="BrowserKeys"/>): F5 reloads, F11 goes full screen, and so on. Shared by the IDE in
/// the browser and the board page.
/// </summary>
public static partial class PageKeys
{
    [JSImport("watch", "pagekeys")]
    private static partial void Watch([JSMarshalAs<JSType.Function<JSType.String, JSType.Number, JSType.Boolean>>] Func<string, int, bool> passes);

    /// <summary>Starts watching the keys: a key for which <paramref name="passes"/> says true goes to the browser, not to the page.</summary>
    public static async Task WatchAsync(Func<string, int, bool> passes)
    {
        try
        {
            await JSHost.ImportAsync("pagekeys", "../pagekeys.js");
            Watch(passes);
        }
        catch (JSException)
        {
            // without it every key stays with the page, as before
        }
    }
}
