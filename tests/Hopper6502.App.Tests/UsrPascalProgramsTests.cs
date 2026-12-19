using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The Pascal programs Install /usr puts on the card (UsrFiles, the board page's release card):
/// GIBL in Pascal in /usr/src/gibl and Pascal-P4 in /usr/src/p4, with pcom's code file in the
/// pieces join takes. From that card alone, the board builds giblp and runs it, and builds prun,
/// joins pcom's pieces and compiles hello.pas to the P-code pcom gives on a PC: the commands
/// GIBL.md and P4.md give.
/// </summary>
public class UsrPascalProgramsTests
{
    private readonly ITestOutputHelper output;

    public UsrPascalProgramsTests(ITestOutputHelper output) { this.output = output; }

    private static readonly string[] P4Sources =
    {
        "pasm.pas", "pasm1.inc", "pasm2.inc", "pexec1.inc", "pexec2.inc", "pexec3.inc", "pexec4.inc", "pint.pas",
        "pload1.inc", "pload2.inc", "pload3.inc", "prun.pas", "pstore.inc",
        "hello.pas", "qsort.pas", "roman.pas", "hello.p4", "qsort.p4", "roman.p4",
    };

    [Fact]
    public void UsrHasGiblInPascalAndPascalP4()
    {
        var files = UsrFiles.Find();
        var gibl = files.Where(f => f.Path.StartsWith("/usr/src/gibl/giblp", StringComparison.Ordinal)).Select(f => f.Path).ToList();
        Assert.Equal(new[] { "/usr/src/gibl/giblp.pas" }.Concat(Enumerable.Range(1, 8).Select(i => $"/usr/src/gibl/giblp{i}.inc")), gibl);

        var p4 = files.Where(f => f.Path.StartsWith(UsrFiles.P4Folder + "/", StringComparison.Ordinal)).ToList();
        var pieces = P4Code.Assemble("pcom", File.ReadAllText(Path.Combine(TestPaths.Root, "Applets", "Pascal", "P4", "pcom.p4")), P4Code.PrunStore);
        Assert.Equal(17, pieces.Count);                                          // pcom.j-, pcom.j0 ... pcom.jF
        Assert.Equal(P4Sources.Concat(pieces.Keys.Order(StringComparer.Ordinal)).Order(StringComparer.Ordinal),
                     p4.Select(f => f.Path[(UsrFiles.P4Folder.Length + 1)..]).Order(StringComparer.Ordinal));
        foreach (var (name, data) in pieces) Assert.Equal(data, p4.Single(f => f.Path == UsrFiles.P4Folder + "/" + name).Data);
        Assert.DoesNotContain(files, f => f.Path.EndsWith("/pcom.pas", StringComparison.Ordinal) || f.Path.EndsWith("/pcom.p4", StringComparison.Ordinal));
        Assert.All(p4, f => Assert.True(f.Data.Length <= UsrFiles.MaxFileSize, f.Path));
        Assert.Contains(UsrFiles.P4Folder, UsrFiles.Folders);
    }

    [Fact]
    public void TheBoardBuildsGiblpAndRunsPcomFromTheInstalledFiles()
    {
        using var board = BoardReleaseTests.Boot(BoardReleaseTests.release.Value.Card);
        double Seconds(long cycles) => cycles / (double)Hopper6502.Emu.HopperSbcV2.FastClockHz;

        // GIBL in Pascal: cd /usr/src/gibl, pas giblp (asm chained), then giblp
        Run(board, "cd /usr/src/gibl");
        long start = board.Session.Snapshot().Cycles;
        string built = Build(board, "pas giblp", "giblp");
        output.WriteLine($"pas giblp: {Seconds(board.Session.Snapshot().Cycles - start):F1} s\n{built}");
        string session = Run(board, "giblp\rPRINT 6*7\r\x04", 400_000_000);
        Assert.Contains("42", session);

        // Pascal-P4: cd /usr/src/p4, pas prun, join pcom's pieces, prun pcom on hello.pas
        Run(board, "cd /usr/src/p4");
        start = board.Session.Snapshot().Cycles;
        built = Build(board, "pas prun", "prun");
        output.WriteLine($"pas prun: {Seconds(board.Session.Snapshot().Cycles - start):F1} s\n{built}");
        start = board.Session.Snapshot().Cycles;
        Assert.Equal("", Said(Run(board, "join pcom.bin -p pcom.j")));
        output.WriteLine($"join: {Seconds(board.Session.Snapshot().Cycles - start):F1} s");
        start = board.Session.Snapshot().Cycles;
        output.WriteLine(Run(board, "prun pcom hello.pas hello.pc", 2_000_000_000));   // its listing
        output.WriteLine($"prun pcom hello.pas hello.pc: {Seconds(board.Session.Snapshot().Cycles - start):F1} s");
        Assert.Equal("", Said(Run(board, "cmp hello.pc hello.p4")));
        var card = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.Equal(card.Read("usr/src/p4/hello.p4"), card.Read("usr/src/p4/hello.pc"));
        Assert.Equal(File.ReadAllText(Path.Combine(TestPaths.Root, "Applets", "Pascal", "P4", "Samples", "hello.p4")).Replace("\r", ""),
                     System.Text.Encoding.ASCII.GetString(card.Read("usr/src/p4/hello.pc")!));
    }

    /// <summary>pas, then the asm it chains: until asm has said what it wrote and the prompt is back.</summary>
    private static string Build(Board board, string line, string program)
    {
        string said = Run(board, line, 40_000_000_000, text => text.Contains("\n" + program + ": ", StringComparison.Ordinal)
            || text.Contains("rror", StringComparison.Ordinal) || text.Contains("out of memory", StringComparison.Ordinal));
        Assert.True(said.Contains("\n" + program + ": ", StringComparison.Ordinal), said);
        return said;
    }

    /// <summary>What a command printed: its output less the echoed line and the prompt after it.</summary>
    private static string Said(string text)
    {
        var lines = text.Split('\n').ToList();
        lines.RemoveAt(0);                                                     // the echo
        lines.RemoveAt(lines.Count - 1);                                       // the prompt
        return string.Join("\n", lines).Trim();
    }

    /// <summary>Types a line and runs until the prompt is back (and, if given, the text so far holds).</summary>
    private static string Run(Board board, string line, long maxCycles = 400_000_000, Func<string, bool>? done = null)
    {
        int start = board.Output.Length;
        board.Session.Send(line + "\r");
        board.RunUntil(() => board.Output.Length > start + line.Length + 2 && board.Terminal.AtPrompt()
            && (done == null || done(board.Output.ToString()[start..].Replace("\r", ""))), maxCycles);
        return board.Output.ToString()[start..].Replace("\r", "");
    }
}
