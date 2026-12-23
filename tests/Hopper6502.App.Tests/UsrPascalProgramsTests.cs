using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The Pascal programs Install /usr puts on the card (UsrFiles, the board page's release card):
/// GIBL in Pascal in /usr/src/gibl and Pascal-P4 in /usr/src/p4, with pcom's code file in the
/// pieces join takes. From that card alone, the board builds giblp and runs it, and builds prun,
/// joins pcom's pieces and compiles hello.pas to the P-code pcom gives on a PC, and builds pint and
/// pasm and runs hello with each (pasm joins hello's code file itself): the commands GIBL.md and
/// P4.md give. A build leaves no .asm. ls and ls -l run first.
/// </summary>
public class UsrPascalProgramsTests
{
    private readonly ITestOutputHelper output;

    public UsrPascalProgramsTests(ITestOutputHelper output) { this.output = output; }

    private static readonly string[] P4Sources =
    {
        "pasm.pas", "pasm1.inc", "pasm2.inc", "pexec1.inc", "pexec2.inc", "pexec3.inc", "pexec4.inc", "pint.pas",
        "pload1.inc", "pload2.inc", "pload3.inc", "prun.pas", "pstore.inc",
        "hello.pas", "qsort.pas", "roman.pas", "hello.p4", "qsort.p4", "roman.p4", "license",
    };

    [Fact]
    public void UsrHasGiblInPascalAndPascalP4()
    {
        var files = UsrFiles.Find();
        var gibl = files.Where(f => f.Path.StartsWith("/usr/src/gibl/giblp", StringComparison.Ordinal)).Select(f => f.Path).ToList();
        Assert.Equal(new[] { "/usr/src/gibl/giblp.pas" }.Concat(Enumerable.Range(1, 8).Select(i => $"/usr/src/gibl/giblp{i}.inc")), gibl);
        // each licence beside the files it covers (and GIBL's manual)
        string Text(string path) => File.ReadAllText(Path.Combine(TestPaths.Root, path)).Replace("\r", "");
        Assert.Equal(Text("Applets/GIBL/LICENSE"), System.Text.Encoding.ASCII.GetString(files.Single(f => f.Path == "/usr/src/gibl/license").Data));
        Assert.Equal(Text("Applets/GIBL/MANUAL.TXT"), System.Text.Encoding.ASCII.GetString(files.Single(f => f.Path == "/usr/src/gibl/manual.txt").Data));
        Assert.Equal(Text("Applets/Pascal/P4/LICENSE"), System.Text.Encoding.ASCII.GetString(files.Single(f => f.Path == "/usr/src/p4/license").Data));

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
        long Cycles() => board.Session.Snapshot().Cycles;

        // GIBL in Pascal: cd /usr/src/gibl, pas giblp (asm chained), then giblp; ls and ls -l
        // first, which leave their bytes in the applets' zero page
        Run(board, "cd /usr/src/gibl");
        Assert.Contains("giblp8.inc", Run(board, "ls"));
        Assert.Contains("license", Run(board, "ls -l"));
        Build(board, "pas giblp", "giblp", Seconds, Cycles);
        Assert.Contains("42", Run(board, "giblp\rPRINT 6*7\r\x04", 400_000_000));

        // Pascal-P4: cd /usr/src/p4, pas pint, pas prun, pas pasm; join pcom's pieces, prun pcom
        // on hello.pas; pint on hello's P-code; pasm (which chains join -d) and prun on hello
        Run(board, "cd /usr/src/p4");
        Run(board, "ls -l");
        foreach (string program in new[] { "pint", "prun", "pasm" }) Build(board, "pas " + program, program, Seconds, Cycles);
        var built = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.NotNull(built.Read("usr/src/p4/pasm"));
        Assert.Null(built.Read("usr/src/p4/pasm.asm"));
        Assert.Null(built.Read("usr/src/gibl/giblp.asm"));
        long start = Cycles();
        Assert.Equal("", Said(Run(board, "join pcom.bin -p pcom.j")));
        output.WriteLine($"join pcom.bin -p pcom.j: {Seconds(Cycles() - start):F1} s");
        start = Cycles();
        output.WriteLine(Run(board, "prun pcom hello.pas hello.pc", 2_000_000_000));   // its listing
        output.WriteLine($"prun pcom hello.pas hello.pc: {Seconds(Cycles() - start):F1} s");
        Assert.Equal("", Said(Run(board, "cmp hello.pc hello.p4")));
        var card = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.Equal(File.ReadAllText(Path.Combine(TestPaths.Root, "Applets", "Pascal", "P4", "Samples", "hello.p4")).Replace("\r", ""),
                     System.Text.Encoding.ASCII.GetString(card.Read("usr/src/p4/hello.pc")!));
        Run(board, "cp hello.p4 prd");
        Assert.Equal("Hello, world", Said(Run(board, "pint", 400_000_000)));
        // (the prompt shows before the join it chains, too)
        output.WriteLine(Run(board, "pasm hello", 400_000_000, text => text.Contains("join -d", StringComparison.Ordinal)));
        card = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.NotNull(card.Read("usr/src/p4/hello.bin"));
        Assert.Null(card.Read("usr/src/p4/hello.j-"));
        Assert.Null(card.Read("usr/src/p4/hello.j0"));
        Assert.Equal("Hello, world", Said(Run(board, "prun hello", 400_000_000)));
    }

    /// <summary>pas, then the asm it chains: until asm has said what it wrote and the prompt is back.</summary>
    private void Build(Board board, string line, string program, Func<long, double> seconds, Func<long> cycles)
    {
        long start = cycles();
        string said = Run(board, line, 40_000_000_000, text => text.Contains("\n" + program + ": ", StringComparison.Ordinal)
            || text.Contains("rror", StringComparison.Ordinal) || text.Contains("out of memory", StringComparison.Ordinal));
        output.WriteLine($"{line}: {cycles() - start:N0} cycles, {seconds(cycles() - start):F1} s\n{said}");
        Assert.True(said.Contains("\n" + program + ": ", StringComparison.Ordinal), said);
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
