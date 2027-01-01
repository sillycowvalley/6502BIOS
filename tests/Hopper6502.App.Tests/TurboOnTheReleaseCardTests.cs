namespace Hopper6502.IdeTests;

/// <summary>
/// turbo on the card Install /bin and Install /usr make (the board page's release card,
/// BoardRelease, built from the same BinPrograms and UsrFiles): C builds a C and a Pascal sample
/// from /usr/src and reports it, as it does at the console.
/// </summary>
public class TurboOnTheReleaseCardTests
{
    private static readonly Lazy<(Asm.AssemblyResult Bios, byte[] Card)> release = new(() =>
    {
        var (bios, card, errors) = BoardRelease.Build(TestPaths.Root);
        Assert.Empty(errors);
        return (bios!, card!);
    });

    private static Board Boot()
    {
        var board = new Board(ownThread: false, clockHz: BoardRelease.ClockHz);
        var (image, origin) = BoardRelease.ReadRomFile(BoardRelease.RomFile(release.Value.Bios));
        board.Session.LoadRom(image, origin);
        board.Session.LoadCardImage((byte[])release.Value.Card.Clone());
        board.Session.Reset();
        board.BootToPrompt();
        return board;
    }

    private static void Type(Board board, string keys, string until, long maxCycles = 4_000_000_000)
    {
        int start = board.Output.Length;
        board.Session.Send(keys);
        board.RunUntil(() => board.Output.ToString()[start..].Contains(until, StringComparison.Ordinal)
            || board.Output.ToString()[start..].Contains("Compilation failed.", StringComparison.Ordinal), maxCycles);
        try { board.RunUntil(() => false, 30_000_000); } catch (TimeoutException) { }  // the rest of the screen
    }

    [Theory]
    [InlineData("/usr/src/c", "noel.c", "noel")]
    [InlineData("/usr/src/pas", "nrl.pas", "nrl")]
    public void CompileBuildsASample(string folder, string source, string program)
    {
        using var board = Boot();
        Type(board, $"cd {folder}\r", "$ ");
        Type(board, $"turbo {source}\r", "Console 80x30");
        Type(board, " ", "Free: ");
        Type(board, "C", "Code:  ");
        string screen = board.Terminal.ScreenText();
        Assert.DoesNotContain("Compilation failed.", screen);
        Assert.Contains($"Compiling --> {program}", screen);
        Assert.Contains("Code:  ", screen);
    }
}
