namespace Hopper6502.IdeTests;

/// <summary>
/// The board page's release (BoardRelease): the card with /bin and /usr boots to the prompt with
/// both in place; Refresh keeps the visitor's own files and puts the release's back; Pave over
/// (the release card) has none of the visitor's files.
/// </summary>
public class BoardReleaseTests
{
    private static readonly Lazy<(Asm.AssemblyResult Bios, byte[] Card)> release = new(() =>
    {
        var (bios, card, errors) = BoardRelease.Build(TestPaths.Root);
        Assert.Empty(errors);
        return (bios!, card!);
    });

    /// <summary>A board running the release's BIOS on a card, at the prompt.</summary>
    private static Board Boot(byte[] card)
    {
        var board = new Board(ownThread: false);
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
}
