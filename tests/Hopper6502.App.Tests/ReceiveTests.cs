using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.IdeTests;

/// <summary>
/// /bin/receive on the emulated v2 board: the packed stream (every byte value, the escapes, empty
/// and the largest files), transfers that are cut off or damaged (nothing of them is saved), and
/// whole installs, every file compared with its source.
/// </summary>
public class ReceiveTests
{
    private readonly ITestOutputHelper output;
    public ReceiveTests(ITestOutputHelper output) => this.output = output;

    private static string? Read(string p) => File.Exists(p) ? File.ReadAllText(p) : null;

    private static readonly Lazy<List<BinProgram>> built = new(() =>
    {
        var (programs, errors) = BinPrograms.Build(Read);
        Assert.Empty(errors);
        return programs;
    });

    private static readonly byte[] OldText = Encoding.ASCII.GetBytes("the old copy\n");

    /// <summary>A board with /bin/receive and /bin/ls on its card, and /usr/include/c/old.c, at the prompt.</summary>
    private static Board BoardWithReceive()
    {
        var board = new Board();
        board.Session.FillCard(built.Value.Where(p => p.Name is "receive" or "ls"), new[] { new UsrFile("/usr/include/c/old.c", OldText) });
        board.BootToPrompt();
        return board;
    }

    /// <summary>Types a command, waits for "ready", sends the bytes and waits for the prompt. Returns what the board printed after ready.</summary>
    private static string Receive(Board board, string command, byte[] bytes)
    {
        board.Output.Clear();
        board.Session.Send(command + "\r");
        board.RunUntil(() => board.Output.ToString().Contains("ready\n"));
        board.Output.Clear();
        board.Session.Send(bytes);
        board.RunUntil(() => board.Terminal.AtPrompt() && board.Output.ToString().Contains('$'));
        return board.Output.ToString().Replace("\r", "");
    }

    private static BoardFileSystem Card(Board board) => new(board.Session.CardSnapshot());

    [Fact]
    public void EveryByteValueTheEscapesAndEmptyAndLargestFilesArrive()
    {
        using var board = BoardWithReceive();
        var random = new byte[UsrFiles.MaxFileSize];
        new Random(7).NextBytes(random);
        var files = new[]
        {
            new PackedFile("all", 0, Enumerable.Range(0, 256).Select(i => (byte)i).ToArray()),
            new PackedFile("escapes", 0, Enumerable.Repeat(new byte[] { 0x03, 0x04, 0x10, 0x11, 0x13, 0x2E }, 300).SelectMany(b => b).ToArray()),
            new PackedFile("empty", 0, Array.Empty<byte>()),
            new PackedFile("/usr/include/c/old.c", 0, Encoding.ASCII.GetBytes("the new copy, replacing the old\n")),
            new PackedFile("largest", 0, random),
            new PackedFile("prog", CardWriter.Executable, built.Value.First(p => p.Name == "ls").Result.Image),
            new PackedFile("text", 0, File.ReadAllBytes(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"))),
        };
        string said = Receive(board, "receive", PackedTransfer.Stream(files));
        Assert.Equal(files.Select(f => "saved " + f.Path), said.Split('\n').Where(l => l.Length > 0 && !l.EndsWith("$ ", StringComparison.Ordinal)));
        var card = Card(board);
        foreach (var f in files) Assert.Equal(f.Data, card.Read(f.Path.TrimStart('/')));
        Assert.True(card.Files.Single(f => f.Name == "prog").IsExecutable);
        Assert.False(card.Files.Single(f => f.Name == "all").IsExecutable);
        // the program received runs
        board.Output.Clear();
        board.Session.Send("prog\r");
        board.RunUntil(() => board.Output.ToString().Contains("largest") && board.Terminal.AtPrompt());
    }

    [Fact]
    public void CtrlCPartWayKeepsTheOldFileAndSavesNothingNew()
    {
        using var board = BoardWithReceive();
        var first = new PackedFile("first", 0, Encoding.ASCII.GetBytes("a whole file\n"));
        var second = new PackedFile("/usr/include/c/old.c", 0, Enumerable.Range(0, 3000).Select(i => (byte)(i * 7)).ToArray());
        byte[] whole = PackedTransfer.Stream(new[] { first, second });
        byte[] cut = whole[..(whole.Length / 2)].Append((byte)0x03).ToArray();      // the sender stops; Ctrl+C
        string said = Receive(board, "receive", cut);
        Assert.Contains("saved first\n", said);
        Assert.Contains("stopped\n", said);
        Assert.DoesNotContain("saved /usr", said);
        var card = Card(board);
        Assert.Equal(first.Data, card.Read("first"));
        Assert.Equal(OldText, card.Read("usr/include/c/old.c"));                        // untouched
        Assert.Equal(1, card.Files.Count(f => f.Name.EndsWith("old.c", StringComparison.Ordinal)));
    }

    [Fact]
    public void AStreamCutShortSavesNothingOfTheFile()
    {
        using var board = BoardWithReceive();
        byte[] whole = PackedTransfer.Stream(new[] { new PackedFile("partial", 0, new byte[2000]) });
        string said = Receive(board, "receive", whole[..12].Append(PackedTransfer.End).ToArray());
        Assert.Contains("cut short", said);
        Assert.DoesNotContain(Card(board).Files, f => f.Name == "partial");
    }

    [Fact]
    public void DamagedDataIsNotSavedAndTheRestIsReadNotRun()
    {
        using var board = BoardWithReceive();
        byte[] good = PackedTransfer.Record(new PackedFile("good", 0, Encoding.ASCII.GetBytes("fine\n")));
        byte[] damaged = PackedTransfer.Record(new PackedFile("/usr/include/c/old.c", 0, Encoding.ASCII.GetBytes("damaged on the way\n")));
        damaged[^3] ^= 0x40;                                                            // a byte changed on the line
        // after the damaged file: text that would be commands if it reached the shell
        byte[] after = PackedTransfer.Record(new PackedFile("later", 0, Encoding.ASCII.GetBytes("\rls\rls\r")));
        byte[] line = PackedTransfer.Escaped(good).Concat(PackedTransfer.Escaped(damaged)).Concat(PackedTransfer.Escaped(after))
            .Concat(Encoding.ASCII.GetBytes("\rls\r")).Append(PackedTransfer.End).ToArray();
        string said = Receive(board, "receive", line);
        Assert.Contains("saved good\n", said);
        Assert.Contains("bad data /usr/include/c/old.c\n", said);
        Assert.DoesNotContain("later", said);
        Assert.DoesNotContain("bin", said);                                           // ls did not run (it would list bin)
        var card = Card(board);
        Assert.Equal(OldText, card.Read("usr/include/c/old.c"));
        Assert.DoesNotContain(card.Files, f => f.Name == "later");
    }

    [Fact]
    public void HexFormKeepsWorkingAndCtrlCSavesNothing()
    {
        using var board = BoardWithReceive();
        Assert.Contains("saved 0x0003 bytes", Receive(board, "receive abc", Encoding.ASCII.GetBytes("41 42\r43.")));
        Assert.Equal("ABC"u8.ToArray(), Card(board).Read("abc"));
        Assert.Contains("stopped", Receive(board, "receive /usr/include/c/old.c", Encoding.ASCII.GetBytes("4142434445\u0003")));
        Assert.Equal(OldText, Card(board).Read("usr/include/c/old.c"));
    }

    /// <summary>Runs an install to its end, answering the board as the IDE does; <paramref name="send"/> may change what goes to the board.</summary>
    private static (long Cycles, long Sent) Drive(Board board, ReceiveInstall install, Func<byte[], byte[]>? send = null)
    {
        long cycles = 0, sent = 0;
        void Send(byte[] bytes)
        {
            bytes = send?.Invoke(bytes) ?? bytes;
            sent += bytes.Length;
            board.Session.Send(bytes);
        }
        Send(install.Start());
        while (install.Running)
        {
            board.Session.RunForCycles(1000);
            cycles += 1000;
            Assert.True(cycles < 3_000_000_000, "The install did not finish.");
            var bytes = board.Session.TakeOutput();
            board.Terminal.Feed(bytes);
            foreach (byte b in bytes)
            {
                byte[] reply = install.OnReceived(b);
                if (reply.Length > 0) Send(reply);
            }
        }
        return (cycles, sent);
    }

    /// <summary>
    /// A card an older Install /usr filled: its unit images beside their sources in
    /// /usr/include and its list /usr/include/images. Install /usr removes them and nothing else;
    /// on the next, with none there, it types no rm and installs as before.
    /// </summary>
    [Fact]
    public void InstallUsrRemovesTheOldImagesInUsrInclude()
    {
        using var board = new Board();
        byte[] Bytes(string text) => Encoding.ASCII.GetBytes(text);
        var kept = new[]
        {
            new UsrFile("/usr/include/c/coled.asm", Bytes("; the unit\n")),
            new UsrFile("/usr/include/c/notes.txt", Bytes("not an image\n")),
            new UsrFile("/usr/include/c/coled.uu", Bytes("not an image\n")),
            new UsrFile("/usr/include/notes.u", Bytes("not in a folder of /usr/include\n")),
            new UsrFile("/usr/lib/c/coled.u", Bytes("an image where it belongs\n")),
            new UsrFile("/usr/lib/images", Bytes("/usr/include/c/coled.asm\n")),
        };
        var old = new[]
        {
            new UsrFile("/usr/include/images", Bytes("/usr/include/c/coled.asm\n")),
            new UsrFile("/usr/include/c/coled.u", Bytes("an old image\n")),
            new UsrFile("/usr/include/c/cmath.u", Bytes("an old image\n")),
        };
        board.Session.FillCard(built.Value.Where(p => p.Name is "receive" or "ls" or "rm" or "mkdir"), kept.Concat(old));
        board.BootToPrompt();
        var files = new[] { new UsrFile("/usr/src/c/a.c", Bytes("int main() { return 0; }\n")) };

        var install = ReceiveInstall.Usr(files);
        Drive(board, install);
        Assert.True(install.Done, install.Error + "\n" + board.Terminal.ScreenText());
        Assert.Equal(old.Select(f => f.Path).OrderBy(p => p, StringComparer.Ordinal), install.OldImages.OrderBy(p => p, StringComparer.Ordinal));
        var card = Card(board);
        Assert.All(old, f => Assert.Null(card.Read(f.Path.TrimStart('/'))));
        Assert.All(kept.Concat(files), f => Assert.Equal(f.Data, card.Read(f.Path.TrimStart('/'))));

        // none left: the same install, without an rm
        var again = ReceiveInstall.Usr(files);
        var typed = new StringBuilder();
        Drive(board, again, b => { typed.Append(Encoding.Latin1.GetString(b)); return b; });
        Assert.True(again.Done, again.Error + "\n" + board.Terminal.ScreenText());
        Assert.Empty(again.OldImages);
        Assert.DoesNotContain("rm ", typed.ToString());
        Assert.Contains("ls /usr/include/c\r", typed.ToString());
        card = Card(board);
        Assert.All(kept.Concat(files), f => Assert.Equal(f.Data, card.Read(f.Path.TrimStart('/'))));
    }

    [Fact]
    public void ReceiveInstallReportsAnInterruptedTransfer()
    {
        using var board = BoardWithReceive();
        var files = new[] { new PackedFile("one", 0, new byte[100]), new PackedFile("two", 0, Enumerable.Range(0, 5000).Select(i => (byte)(i * 13)).ToArray()) };
        var install = new ReceiveInstall(files);
        // the line fails part way through the stream, and the person presses Ctrl+C
        Drive(board, install, bytes => bytes.Length > 100 ? bytes[..(bytes.Length * 2 / 3)].Append((byte)0x03).ToArray() : bytes);
        Assert.False(install.Done);
        Assert.Contains("after 1 of 2 files: stopped", install.Error);
        var card = Card(board);
        Assert.Equal(new byte[100], card.Read("one"));
        Assert.DoesNotContain(card.Files, f => f.Name == "two");
    }

    /// <summary>
    /// The real board's failure: a USB adapter that ignores CTS keeps sending while the board
    /// writes the card. The IDE sends one file at a time, the next only after "saved", so nothing
    /// arrives during a save and every file still arrives whole.
    /// </summary>
    [Fact]
    public void InstallWorksWhenTheHostIgnoresCts()
    {
        using var board = BoardWithReceive();
        board.Session.HostIgnoresCts = true;
        var files = Enumerable.Range(0, 8).Select(i => new PackedFile($"f{i}", 0, Enumerable.Range(0, 6000 + i * 997).Select(j => (byte)(j * 31 + i)).ToArray())).ToList();
        var install = new ReceiveInstall(files);
        Drive(board, install);
        Assert.True(install.Done, install.Error + "\n" + board.Terminal.ScreenText());
        var card = Card(board);
        Assert.All(files, f => Assert.Equal(f.Data, card.Read(f.Path)));
    }

    /// <summary>
    /// A file damaged on the line: receive says so, reads to the end the IDE then sends, and
    /// nothing reaches the shell; the IDE stops there (later files are not sent).
    /// </summary>
    [Fact]
    public void ADamagedFileEndsTheInstallCleanly()
    {
        using var board = BoardWithReceive();
        var files = new[]
        {
            new PackedFile("one", 0, Encoding.ASCII.GetBytes("fine\n")),
            new PackedFile("two", 0, Encoding.ASCII.GetBytes("ls.ls\r.ls\r damaged on the way\n")),
            new PackedFile("three", 0, Encoding.ASCII.GetBytes("never sent\n")),
        };
        var install = new ReceiveInstall(files);
        int records = 0;
        // the second record has a byte changed on the line
        Drive(board, install, bytes => ++records == 3 ? bytes.Select((b, i) => i == bytes.Length - 3 ? (byte)(b ^ 0x40) : b).ToArray() : bytes);
        Assert.False(install.Done);
        Assert.Contains("after 1 of 3 files: bad data two", install.Error);
        string screen = board.Terminal.ScreenText();
        Assert.DoesNotContain("not found", screen);
        Assert.DoesNotContain("bin", screen.Split("bad data")[1]);                   // ls did not run
        var card = Card(board);
        Assert.Equal(files[0].Data, card.Read("one"));
        Assert.DoesNotContain(card.Files, f => f.Name is "two" or "three");
    }

    /// <summary>
    /// Install /bin on a blank card (formatted first), then Install /usr, as the IDE does them:
    /// every file on the card is its source's bytes. Prints the emulated time each took.
    /// </summary>
    [Fact]
    public void InstallBinAndUsrPutEveryFileOnTheCard()
    {
        using var board = new Board();
        board.BootToPrompt();
        Assert.True(board.Session.DiskNeedsFormat);
        var programs = built.Value;
        var bin = ReceiveInstall.Bin(programs, formatFirst: true)!;
        var (binCycles, binSent) = Drive(board, bin);
        Assert.True(bin.Done, bin.Error + "\n" + board.Terminal.ScreenText());
        Assert.Equal(programs.SelectMany(p => p.Files()).Count() - 1, bin.Installed);   // (pas.001 and pas.002 too)
        var card = Card(board);
        Assert.All(programs.SelectMany(p => p.Files()), f => Assert.Equal(f.Data, card.Read(f.Path[1..])));
        Assert.All(programs, p => Assert.True(card.Files.Single(f => f.Name == "bin/" + p.Name).IsExecutable, p.Name));

        long freeBefore = card.FreeBytes;
        var leftOut = new List<string>();
        var files = UsrFiles.Find(null, leftOut);
        Assert.Empty(leftOut);
        var usr = ReceiveInstall.Usr(files);
        var (usrCycles, usrSent) = Drive(board, usr);
        Assert.True(usr.Done, usr.Error + "\n" + board.Terminal.ScreenText());
        Assert.Equal(files.Count, usr.Installed);
        card = Card(board);
        Assert.All(files, f => Assert.Equal(f.Data, card.Read(f.Path.TrimStart('/'))));
        Assert.All(files, f => Assert.False(card.Files.Single(c => c.Name == f.Path.TrimStart('/')).IsExecutable, f.Path));

        double Seconds(long cycles) => cycles / (double)HopperSbcV2.FastClockHz;
        output.WriteLine($"Install /bin: {programs.Count} programs, {programs.Sum(p => p.Result.Image.Length):N0} bytes, {binSent:N0} bytes sent, {binCycles:N0} cycles ({Seconds(binCycles):F2} s at 14 MHz)");
        output.WriteLine($"Install /usr: {files.Count} files, {files.Sum(f => f.Data.Length):N0} bytes, {usrSent:N0} bytes sent, {usrCycles:N0} cycles ({Seconds(usrCycles):F2} s at 14 MHz), {freeBefore - card.FreeBytes:N0} bytes of the card ({card.FreeBytes:N0} free)");
        // about 17.8 s (39 programs) and 33.7 s (204 files, GIBL in Pascal and Pascal-P4 among them;
        // hex took 13.9 s and 58.8 s, with fewer files)
        Assert.True(Seconds(binCycles) < 22, $"Install /bin took {Seconds(binCycles):F2} s");
        Assert.True(Seconds(usrCycles) < 36, $"Install /usr took {Seconds(usrCycles):F2} s");
    }
}
