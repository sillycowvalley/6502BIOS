using System.Runtime.InteropServices.JavaScript;

namespace Hopper6502;

/// <summary>
/// Saves a file the site serves to the visitor's computer (wwwroot/download.js: a link with the
/// download attribute, clicked), for the board page's downloads.
/// </summary>
public static partial class PageDownload
{
    [JSImport("save", "download")] private static partial void SaveJs(string url, string name);

    private static bool ready;

    /// <summary>Loads download.js; the downloads fall back to opening the file if it does not load.</summary>
    public static async Task LoadAsync()
    {
        try
        {
            await JSHost.ImportAsync("download", "../download.js");
            ready = true;
        }
        catch (JSException)
        {
        }
    }

    /// <summary>Starts the download of a file under a name; false if it could not.</summary>
    public static bool Save(string url, string name)
    {
        if (!ready) return false;
        try
        {
            SaveJs(url, name);
            return true;
        }
        catch (JSException)
        {
            return false;
        }
    }
}
