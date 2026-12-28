namespace Hopper6502;

/// <summary>
/// Tools → Music Folder: a folder of sound files on this PC whose tunes are put on the emulated
/// card, in <see cref="OnBoard"/>, as the board starts, for <c>jukebox</c> and <c>play</c>. The folder and
/// the folders in it are taken (Reggie-16's release card has a folder a kind). The folder is only
/// ever read. Its tunes go nowhere else: not to a real board, and not in the browser. UI-free.
/// </summary>
public static class MusicFolder
{
    /// <summary>Where the tunes go on the board.</summary>
    public const string OnBoard = "/usr/lib/music";

    /// <summary>The largest tune taken, 1 MB: a bigger file is not one.</summary>
    public const long MaxFileSize = 1024 * 1024;

    /// <summary>Reggie-16's sound files as its sources keep them; its card has the name alone.</summary>
    private const string ReggieExtension = ".r16";

    /// <summary>
    /// The sound files in a folder and in its folders, each a path on the board and its bytes. Any other
    /// file is passed over; a sound file whose name the board cannot take, or another has, is in <paramref name="leftOut"/>.
    /// Throws IOException or UnauthorizedAccessException when the folder cannot be read.
    /// </summary>
    public static List<UsrFile> Find(string folder, List<string> leftOut)
    {
        if (!HostFiles.Current.FolderExists(folder)) throw new DirectoryNotFoundException($"{folder} is not there.");
        var tunes = new List<UsrFile>();
        var taken = new HashSet<string>();
        Take(folder, OnBoard);
        foreach (string inside in Sorted(folder).Where(HostFiles.Current.FolderExists))
        {
            string name = UsrFiles.BoardName(Path.GetFileName(inside));
            if (name != "") Take(inside, OnBoard + "/" + name);
        }
        return tunes;

        void Take(string from, string to)
        {
            foreach (string file in Sorted(from).Where(HostFiles.Current.FileExists))
            {
                if (HostFiles.Current.Length(file) > MaxFileSize || !IsTune(HostFiles.Current.ReadBytes(file, 2))) continue;
                string name = Path.GetFileName(file);
                if (name.EndsWith(ReggieExtension, StringComparison.OrdinalIgnoreCase)) name = name[..^ReggieExtension.Length];
                name = UsrFiles.BoardName(name);
                if (name == "" || !taken.Add(to + "/" + name)) leftOut.Add(Path.GetFileName(file));
                else tunes.Add(new UsrFile(to + "/" + name, HostFiles.Current.ReadBytes(file)));
            }
        }
    }

    /// <summary>
    /// Puts the tunes on a card that has a file system, making their folders; one that is there already with
    /// the same bytes is left. Returns how many were written. Throws InvalidOperationException when
    /// the card or its directory is full.
    /// </summary>
    public static int Put(byte[] cardImage, IEnumerable<UsrFile> tunes)
    {
        var card = new CardWriter(cardImage);
        var there = card.Items().Where(i => i.Path.StartsWith(OnBoard + "/", StringComparison.Ordinal)).ToDictionary(i => i.Path);
        int written = 0;
        foreach (var tune in tunes)
        {
            if (there.TryGetValue(tune.Path, out var old) && old.Data != null && old.Data.AsSpan().SequenceEqual(tune.Data)) continue;
            for (int slash = tune.Path.IndexOf('/', 1); slash > 0; slash = tune.Path.IndexOf('/', slash + 1))
                if (!card.Exists(tune.Path[..slash])) card.MakeFolder(tune.Path[..slash]);
            card.Replace(tune.Path, tune.Data, 0);
            written++;
        }
        return written;
    }

    /// <summary>A sound file starts with 0xE001, low byte first.</summary>
    private static bool IsTune(byte[] start) => start.Length == 2 && start[0] == 0x01 && start[1] == 0xE0;

    private static IEnumerable<string> Sorted(string folder) => HostFiles.Current.Entries(folder).OrderBy(p => p, StringComparer.OrdinalIgnoreCase);
}
