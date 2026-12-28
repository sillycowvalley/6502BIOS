namespace Hopper6502.IdeTests;

/// <summary>Tools → Music Folder: a folder's tunes on the emulated card. The tunes are made here.</summary>
public class MusicFolderTests
{
    private static byte[] Tune(string title, int notes = 1) =>
        new[] { 0xE001 }.Concat(title.Select(c => (int)c)).Append(0).Concat(Enumerable.Range(0, notes).SelectMany(i => new[] { i % 256, 0xF001 }))
            .SelectMany(w => new[] { (byte)w, (byte)(w >> 8) }).ToArray();

    /// <summary>A folder like Reggie-16's: tunes in folders by kind, one on its own, and what is no tune.</summary>
    internal static string Folder()
    {
        string folder = TestPaths.TempFolder();
        void Write(string path, byte[] bytes)
        {
            string full = Path.Combine(folder, path);
            Directory.CreateDirectory(Path.GetDirectoryName(full)!);
            File.WriteAllBytes(full, bytes);
        }
        Write("Pop/First.r16", Tune("The First", 100));
        Write("Pop/second.snd", Tune("The Second"));
        Write("Pop/first.txt", "a note"u8.ToArray());
        Write("Pop/much-too-long-a-name.r16", Tune("Long"));
        Write("Games/big.r16", Tune("The Big One", 40_000));       // 160,000 bytes: more than receive takes
        Write("Games/deeper/no.r16", Tune("Too deep"));
        Write("alone.r16", Tune("Alone"));
        Write("CREDITS", "who wrote them"u8.ToArray());
        Write("empty", Array.Empty<byte>());
        return folder;
    }

    [Fact]
    public void TakesTheTunesInTheFolderAndItsFolders()
    {
        var leftOut = new List<string>();
        var tunes = MusicFolder.Find(Folder(), leftOut);
        Assert.Equal(new[] { "/usr/lib/music/alone", "/usr/lib/music/games/big", "/usr/lib/music/pop/first", "/usr/lib/music/pop/second.snd" }, tunes.Select(t => t.Path));
        Assert.Equal(Tune("The First", 100), tunes[2].Data);
        Assert.Equal(new[] { "much-too-long-a-name.r16" }, leftOut);
        Assert.Throws<DirectoryNotFoundException>(() => MusicFolder.Find(Path.Combine(TestPaths.TempFolder(), "gone"), leftOut));
    }

    [Fact]
    public void PutsOnTheCardOnlyWhatIsNewOrChanged()
    {
        var card = new byte[4096 * CardWriter.SectorSize];
        new CardWriter(card).Format();
        var tunes = MusicFolder.Find(Folder(), new());
        Assert.Equal(4, MusicFolder.Put(card, tunes));
        var fs = new BoardFileSystem(card);
        Assert.All(tunes, t => Assert.Equal(t.Data, fs.Read(t.Path[1..])));
        long free = fs.FreeBytes;
        byte[] before = card.ToArray();
        Assert.Equal(0, MusicFolder.Put(card, tunes));
        Assert.Equal(before, card);
        tunes[2] = tunes[2] with { Data = Tune("The First", 90) };
        Assert.Equal(1, MusicFolder.Put(card, tunes));
        fs = new BoardFileSystem(card);
        Assert.Equal(tunes[2].Data, fs.Read("usr/lib/music/pop/first"));
        Assert.InRange(fs.FreeBytes, free, free + 512);
    }

    [Fact]
    public void ACardThatIsFullSaysSo()
    {
        var card = new byte[500 * CardWriter.SectorSize];
        new CardWriter(card).Format();
        Assert.Throws<InvalidOperationException>(() => MusicFolder.Put(card, MusicFolder.Find(Folder(), new())));
    }
}
