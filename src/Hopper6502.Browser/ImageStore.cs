using System.Runtime.InteropServices.JavaScript;

namespace Hopper6502;

/// <summary>
/// The browser's IndexedDB, through wwwroot/cardstore.js: the board's card and flash images,
/// kept between visits. An image is kept packed (<see cref="ImagePacking"/>): only its 512-byte blocks
/// that are not blank, so a 32 MB card with a few programs on it takes a few hundred KB.
/// </summary>
public static partial class ImageStore
{
    [JSImport("use", "cardstore")] private static partial void Use(string database);
    [JSImport("names", "cardstore")] private static partial Task<string> Names();
    [JSImport("load", "cardstore")] private static partial Task<int> Load(string name);
    [JSImport("take", "cardstore")] [return: JSMarshalAs<JSType.Array<JSType.Number>>] private static partial byte[] Take();
    [JSImport("save", "cardstore")] private static partial Task Save(string name, [JSMarshalAs<JSType.MemoryView>] ArraySegment<byte> bytes);
    [JSImport("remove", "cardstore")] private static partial Task Remove(string name);

    /// <summary>True once cardstore.js is loaded and IndexedDB answered.</summary>
    public static bool Ready { get; private set; }

    /// <summary>
    /// Loads cardstore.js and reads every image kept in a database (path → bytes): the IDE's
    /// (hopper6502) by default; none if the browser refuses.
    /// </summary>
    public static async Task<Dictionary<string, byte[]>> LoadAllAsync(string database = "hopper6502")
    {
        var images = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
        try
        {
            await JSHost.ImportAsync("cardstore", "../cardstore.js");
            Use(database);
            foreach (string name in (await Names()).Split('\n', StringSplitOptions.RemoveEmptyEntries))
            {
                if (await Load(name) < 0) continue;
                if (ImagePacking.Unpack(Take()) is { } image) images[name] = image;
            }
            Ready = true;
        }
        catch (Exception ex) when (ex is JSException or InvalidOperationException)
        {
            // No IndexedDB (a private window may refuse it): images live for the visit only.
        }
        return images;
    }

    /// <summary>Keeps an image under its path; the reason it could not, or null.</summary>
    public static async Task<string?> SaveAsync(string path, byte[] image)
    {
        if (!Ready) return "this browser keeps no images";
        try
        {
            await Save(path, new ArraySegment<byte>(ImagePacking.Pack(image)));
            return null;
        }
        catch (JSException ex)
        {
            return ex.Message.Split('\n')[0];
        }
    }

    public static async Task RemoveAsync(string path)
    {
        if (!Ready) return;
        try
        {
            await Remove(path);
        }
        catch (JSException)
        {
        }
    }
}
