using Xunit.Abstractions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The predictions in Boards/HopperSBCv2/HopperSBCv2_Board_Proof.md: the bench script's lines typed
/// at the emulated v2 board (14.7456 MHz) with the card Install /bin and Install /usr make (the
/// board page's release card, <see cref="BoardRelease"/>), in the script's order. Each line's
/// output, its cycles from the Enter to the next prompt, and what <c>time</c> printed go to the
/// test's output, for the script's table. Opt-in (HOPPER6502_BOARD_PROOF): about ten minutes of
/// emulation, and the benchmarks' own tests already guard their figures.
/// </summary>
public class BoardProofTests
{
    private readonly ITestOutputHelper log;

    public BoardProofTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The script's lines: what is typed (Enter and any typed-ahead input in it) and the prompt it ends at.</summary>
    public static readonly (string Typed, string Until)[] Lines =
    {
        ("ver\r", "$ "),
        ("ls /bin\r", "$ "),
        ("df\r", "$ "),
        ("cd /usr/src/asm\r", "$ "),
        ("time asm sieve.asm sieve\r", "$ "),
        ("time sieve\r", "$ "),
        ("time asm fibo.asm fibo\r", "$ "),
        ("time fibo\r", "$ "),
        ("time asm mandelbrot.asm mandelbrot\r", "$ "),
        ("time mandelbrot\r", "$ "),
        ("time asm nrl.asm nrl\r", "$ "),
        ("time nrl\r", "$ "),
        ("time asm crunch.asm crunch\r", "$ "),
        ("time crunch\r", "$ "),
        ("cd /usr/src/c\r", "$ "),
        ("time cc sieve\r", "$ "),
        ("time sieve\r", "$ "),
        ("time cc fibo\r", "$ "),
        ("time fibo\r", "$ "),
        ("time cc mandel\r", "$ "),
        ("time mandel\r", "$ "),
        ("time cc crunch\r", "$ "),
        ("time crunch\r", "$ "),
        ("cd /usr/src/vasm\r", "$ "),
        ("time vasm sieve\r", "$ "),
        ("time sieve\r", "$ "),
        ("time vasm mandel\r", "$ "),
        ("time mandel\r", "$ "),
        ("cd /usr/src/pas\r", "$ "),
        ("time pas sieve\r", "$ "),
        ("time sieve\r", "$ "),
        ("time pas nrl\r", "$ "),
        ("time nrl\r", "$ "),
        ("cd /usr/src/folio\r", "$ "),
        ("folio sieve\r", "> "),
        ("load sieve.fol\r", "> "),
        ("quit\r", "$ "),
        ("time vm sieve\r", "$ "),
        ("cd /usr/src/int\r", "$ "),
        ("time int fibo.int\r", "$ "),
        ("time int sieve.int\r", "$ "),
        ("cd /usr/src/gibl\r", "$ "),
        ("time gibl nrl.bas\r", "$ "),
        ("time gibl prime.bas\r100\r", "$ "),
        ("cd /\r", "$ "),
        ("cp /usr/src/c/sieve.c /test.c\r", "$ "),
        ("wc /test.c\r", "$ "),
        ("grep flags /test.c\r", "$ "),
        ("head /test.c\r", "$ "),
        ("mv /test.c /proof.c\r", "$ "),
        ("cmp /proof.c /usr/src/c/sieve.c\r", "$ "),
        ("rm /proof.c\r", "$ "),
        ("mkdir /proof\r", "$ "),
        ("rmdir /proof\r", "$ "),
        ("time ls /usr/src/c\r", "$ "),
        ("man echo\r", "$ "),
        ("cd /usr/src/gibl\r", "$ "),
        ("time gibl mandelbrot.bas\r", "$ "),
        ("cd /\r", "$ "),
        ("edit /typed.c\r", ""),
        (File.ReadAllText(Path.Combine(TestPaths.Root, "Applets", "C", "Samples", "hello.c")).Replace("\r", "").Replace("\n", "\r"), ""),
        ("\x0b", ""),
        ("D", "$ "),
        ("cmp /typed.c /usr/src/c/hello.c\r", "$ "),
        ("cat /typed.c\r", "$ "),
        ("rm /typed.c\r", "$ "),
    };

    [Fact]
    public void ThePredictions()
    {
        if (Environment.GetEnvironmentVariable("HOPPER6502_BOARD_PROOF") == null) return;
        var (bios, card, errors) = BoardRelease.Build(TestPaths.Root);
        Assert.Empty(errors);
        using var board = new Board(ownThread: false);
        var (image, origin) = BoardRelease.ReadRomFile(BoardRelease.RomFile(bios!));
        board.Session.LoadRom(image, origin);
        board.Session.LoadCardImage(card!);
        board.Session.Reset();
        board.BootToPrompt();
        log.WriteLine(board.Output.ToString().Replace("\r", ""));
        string? from = Environment.GetEnvironmentVariable("HOPPER6502_BOARD_PROOF_FROM");     // start at this line (the card as the release left it)
        foreach (var (typed, until) in from == null ? Lines : Lines.SkipWhile(l => !l.Typed.StartsWith(from, StringComparison.Ordinal)))
        {
            int start = board.Output.Length;
            long cycles = board.Session.Snapshot().Cycles;
            board.Session.Send(typed);
            if (until.Length == 0)
                try { board.RunUntil(() => false, 60_000_000); } catch (TimeoutException) { }   // a screen program starting
            else
                board.RunUntil(() => board.Output.ToString()[start..].EndsWith(until, StringComparison.Ordinal)
                    && board.Output.ToString()[start..].Length > typed.Length, 20_000_000_000);
            cycles = board.Session.Snapshot().Cycles - cycles;
            string text = board.Output.ToString()[start..].Replace("\r", "");
            log.WriteLine($"### {typed.Replace("\r", " | ")}: {cycles:N0} cycles, {cycles / 14_745_600.0:F2} s");
            log.WriteLine(text.Length > 1500 ? text[..600] + "\n...\n" + text[^600..] : text);
        }
    }
}
