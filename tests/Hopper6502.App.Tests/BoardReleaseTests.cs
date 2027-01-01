namespace Hopper6502.IdeTests;

/// <summary>
/// The board page's release (BoardRelease): the card with /bin and /usr boots to the prompt with
/// both in place; Refresh keeps the visitor's own files and puts the release's back; Pave over
/// (the release card) has none of the visitor's files.
/// </summary>
public class BoardReleaseTests
{
    internal static readonly Lazy<(Asm.AssemblyResult Bios, byte[] Card)> release = new(() =>
    {
        var (bios, card, errors) = BoardRelease.Build(TestPaths.Root);
        Assert.Empty(errors);
        return (bios!, card!);
    });

    /// <summary>A board running the release's BIOS on a card, at the prompt.</summary>
    internal static Board Boot(byte[] card)
    {
        var board = new Board(ownThread: false, clockHz: BoardRelease.ClockHz);
        var (image, origin) = BoardRelease.ReadRomFile(BoardRelease.RomFile(release.Value.Bios));
        board.Session.LoadRom(image, origin);
        board.Session.LoadCardImage((byte[])card.Clone());
        board.Session.Reset();
        board.BootToPrompt();
        return board;
    }

    private static string Run(Board board, string line)
    {
        int start = board.Output.Length;
        board.Session.Send(line + "\r");
        board.RunUntil(() => board.Output.Length > start + line.Length + 2 && board.Terminal.AtPrompt());
        return board.Output.ToString()[start..].Replace("\r", "");
    }

    /// <summary>The page's board runs at 16 MHz and its ROM is the 16 MHz build: the BIOS's second is a second.</summary>
    [Fact]
    public void TheReleaseRunsAt16MHzWithItsOwnBios()
    {
        Assert.Equal(16_000_000, BoardRelease.ClockHz);
        Assert.Contains("CPU_16MHZ", release.Value.Bios.Defines);
        using var board = Boot(release.Value.Card);
        Assert.Equal(16_000_000, board.Session.ClockHz);
        Assert.Contains("real 0.6", Run(board, "cd /usr/src/asm") + Run(board, "asm sieve") + Run(board, "time sieve"));
    }

    [Fact]
    public void TheReleaseCardBootsWithBinAndUsr()
    {
        var files = new BoardFileSystem(release.Value.Card).Files.Select(f => f.Name).ToList();
        foreach (string name in new[] { "bin/ls", "bin/cc", "bin/edit", "bin/asm", "bin/man", "usr/man/man1/ls.1", "usr/include/system/print.asm" })
            Assert.Contains(name, files);
        Assert.Equal(UsrFiles.Find(TestPaths.Root).Count, files.Count(f => f.StartsWith("usr/", StringComparison.Ordinal)));

        using var board = Boot(release.Value.Card);
        string bin = Run(board, "ls /bin");
        foreach (string name in new[] { "cc", "cc2", "asm", "edit", "int", "vm", "vasm", "man", "receive" }) Assert.Contains(name, bin);
        Assert.Contains("ls.1", Run(board, "ls /usr/man/man1"));
        Assert.Contains("hello.c", Run(board, "ls /usr/src/c"));
    }

    [Fact]
    public void RefreshKeepsTheVisitorsFilesAndPutsTheReleaseBack()
    {
        byte[] visited;
        using (var board = Boot(release.Value.Card))
        {
            Run(board, "mkdir mine");
            Run(board, "cp /usr/man/man1/ls.1 /mine/notes");
            Run(board, "rm /bin/cat");                                   // a release file gone
            visited = board.Session.CardSnapshot();
        }
        var before = new BoardFileSystem(visited);
        Assert.NotNull(before.Read("mine/notes"));
        Assert.Null(before.Read("bin/cat"));

        var (card, leftOut) = BoardRelease.Refresh(visited, release.Value.Card);
        Assert.Empty(leftOut);
        var after = new BoardFileSystem(card);
        Assert.Equal(before.Read("mine/notes"), after.Read("mine/notes"));
        Assert.Equal(new BoardFileSystem(release.Value.Card).Read("bin/cat"), after.Read("bin/cat"));

        using var refreshed = Boot(card);
        Assert.Contains("notes", Run(refreshed, "ls /mine"));
        Assert.Contains("cat", Run(refreshed, "ls /bin"));
    }

    [Fact]
    public void PaveOverIsTheReleaseCardAlone()
    {
        using var board = Boot(release.Value.Card);
        Run(board, "mkdir mine");
        Assert.Contains("mine", Run(board, "ls"));

        // Pave over puts a fresh copy of the release card in: the visitor's folder is gone
        using var paved = Boot(release.Value.Card);
        string root = Run(paved, "ls");
        Assert.DoesNotContain("mine", root);
        Assert.Contains("bin", root);
        Assert.Contains("usr", root);
    }

    // ---- The newer-release notice (ReleaseStamp) ----

    private static string PageStamp => ReleaseStamp.Of(BoardRelease.RomFile(release.Value.Bios), ImagePacking.Pack(release.Value.Card));

    [Fact]
    public void AReleasesStampIsItsRomAndCard()
    {
        Assert.Equal(PageStamp, ReleaseStamp.Of(BoardRelease.RomFile(release.Value.Bios), ImagePacking.Pack(release.Value.Card)));
        Assert.Equal(12, PageStamp.Length);
        var changed = (byte[])release.Value.Card.Clone();
        changed[400 * CardWriter.SectorSize] ^= 1;                       // a byte of a file on the card
        Assert.NotEqual(PageStamp, ReleaseStamp.Of(BoardRelease.RomFile(release.Value.Bios), ImagePacking.Pack(changed)));
    }

    [Fact]
    public void ADriveFromAnOlderReleaseShowsTheNotice()
    {
        Assert.True(new ReleaseStamp(PageStamp, "0123456789ab").NewerRelease);
        Assert.True(new ReleaseStamp(PageStamp, null).NewerRelease);     // kept before stamps
    }

    [Fact]
    public void RefreshClearsTheNotice()
    {
        var stamp = new ReleaseStamp(PageStamp, "0123456789ab");
        stamp.Filled();                                                  // Refresh (or Pave over) filled /bin and /usr
        Assert.False(stamp.NewerRelease);
        Assert.Equal(PageStamp, stamp.Drive);
    }

    [Fact]
    public void AFreshDriveShowsNoNotice()
    {
        var stamp = new ReleaseStamp(PageStamp, null);
        stamp.Filled();                                                  // the first boot fills it from this release
        Assert.False(stamp.NewerRelease);
        Assert.False(new ReleaseStamp(PageStamp, PageStamp).NewerRelease);
    }
}
