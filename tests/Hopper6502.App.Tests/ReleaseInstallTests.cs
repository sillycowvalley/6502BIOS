namespace Hopper6502.IdeTests;

/// <summary>
/// The board page's Install /bin and Install /usr to a real board (ReleaseInstall), run here
/// against the emulated board over its serial line, as the page runs them over Web Serial.
/// </summary>
public class ReleaseInstallTests
{
    private static byte[] ReleaseCard => BoardReleaseTests.release.Value.Card;

    [Fact]
    public void ReceiveGoesAsTheAssemblerWouldWriteIt()
    {
        string? Read(string p) => File.Exists(p) ? File.ReadAllText(p) : null;
        string source = RomImage.FindApplet(Path.Combine("Tools", "receive.asm"), TestPaths.Root)!;
        var built = BuildService.Build(source, Read);
        Assert.True(built.Success);
        Assert.Equal(ReleaseInstall.AppletOrigin, built.Origin);
        byte[] onCard = new BoardFileSystem(ReleaseCard).Read("bin/receive")!;
        Assert.Equal(built.ToIntelHex(), ReleaseInstall.IntelHex(onCard, ReleaseInstall.AppletOrigin));
    }

    [Fact]
    public void InstallBinThenUsrFillsAFormattedCardAsTheReleaseHasIt()
    {
        using var board = new Board(ownThread: false, clockHz: BoardRelease.ClockHz);
        var (rom, origin) = BoardRelease.ReadRomFile(BoardRelease.RomFile(BoardReleaseTests.release.Value.Bios));
        board.Session.LoadRom(rom, origin);
        var formatted = new byte[BoardRelease.CardSectors * CardWriter.SectorSize];
        new CardWriter(formatted).Format();                               // as stage 8's format leaves it
        board.Session.LoadCardImage(formatted);
        board.Session.Reset();
        board.BootToPrompt();

        var bin = ReleaseInstall.Bin(ReleaseCard)!;
        Drive(board, bin);
        Assert.True(bin.Done, bin.Error + "\n" + board.Terminal.ScreenText());
        var usr = ReleaseInstall.Usr(ReleaseCard);
        Drive(board, usr);
        Assert.True(usr.Done, usr.Error + "\n" + board.Terminal.ScreenText());

        var release = new BoardFileSystem(ReleaseCard);
        var installed = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.Equal(release.Files.Select(f => f.Name).Order(StringComparer.Ordinal), installed.Files.Select(f => f.Name).Order(StringComparer.Ordinal));
        Assert.All(release.Files, f =>
        {
            Assert.Equal(release.Read(f.Name), installed.Read(f.Name));
            Assert.Equal(f.IsExecutable, installed.Files.Single(g => g.Name == f.Name).IsExecutable);
        });
    }

    /// <summary>Runs an install to its end, answering the board as the page does.</summary>
    private static void Drive(Board board, ReceiveInstall install)
    {
        long cycles = 0;
        board.Session.Send(install.Start());
        while (install.Running)
        {
            board.Session.RunForCycles(20_000);
            cycles += 20_000;
            Assert.True(cycles < 40_000_000_000, "The install did not finish.");
            var bytes = board.Session.TakeOutput();
            board.Terminal.Feed(bytes);
            foreach (byte b in bytes)
            {
                byte[] reply = install.OnReceived(b);
                if (reply.Length > 0) board.Session.Send(reply);
            }
        }
    }
}
