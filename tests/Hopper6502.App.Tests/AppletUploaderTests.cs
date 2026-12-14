namespace Hopper6502.IdeTests;

public class AppletUploaderTests
{
    [Fact]
    public void FileNamesTheBiosAccepts()
    {
        Assert.Equal("edit", AppletUploader.FileNameFor("edit"));
        Assert.Equal("idehello", AppletUploader.FileNameFor("IdeHello"));
        Assert.Equal("verylongprogram", AppletUploader.FileNameFor("VeryLongProgramName"));   // 15 characters
        Assert.Equal("nrlbench", AppletUploader.FileNameFor("NRLBench"));
        Assert.Equal("a2048", AppletUploader.FileNameFor("2048"));
        Assert.Equal("myprog", AppletUploader.FileNameFor("my_prog"));
        Assert.True(AppletUploader.IsShortened("VeryLongProgramName"));
        Assert.False(AppletUploader.IsShortened("IdeHello"));
        Assert.False(AppletUploader.IsShortened("my_prog"));
        Assert.Equal("VERYLONGP", AppletUploader.FileNameFor("VeryLongProgramName", BiosShell.Classic)); // NAME.COM fits 13 on v3
    }

    [Fact]
    public void TypesTheUploadLikeAPerson()
    {
        var u = new AppletUploader("hello", ":00000001FF\r\n");
        Assert.Null(u.OnOutput("system ready 1.3\nmemory 54526 bytes free\n"));
        Assert.Equal("hex hello\r", u.OnOutput("/ $ "));
        Assert.Equal("y", u.OnOutput("hex hello\noverwrite (y/n)? "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("y\nsend hex:\n"));
        Assert.Equal(UploadStage.SendingHex, u.Stage);
        Assert.Null(u.OnOutput("....\n"));
        Assert.Equal("hello\r", u.OnOutput("/ $ "));
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.Null(u.OnOutput("/ $ "));
    }

    [Fact]
    public void FormatsABlankDiskFirst()
    {
        var u = new AppletUploader("hello", "hex", formatFirst: true);
        Assert.Equal("format\r", u.OnOutput("disk not formatted\n $ "));
        Assert.Equal("y", u.OnOutput("format\nformat disk (y/n)? "));
        Assert.Equal("hex hello\r", u.OnOutput("y\n/ $ "));
    }

    [Fact]
    public void TheBiosSaysNothingBeforeTheHexOrAfterIt()
    {
        var u = new AppletUploader("hello", ":00000001FF\r\n");
        Assert.Equal("hex hello\r", u.OnOutput("system ready 1.3\n/ $ "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("hex hello\n"));
        Assert.Equal("hello\r", u.OnOutput(".\n/ $ "));
        Assert.Equal(UploadStage.Running, u.Stage);
    }

    [Fact]
    public void TheV3ShellDeletesTheOldCopyFirst()
    {
        var u = new AppletUploader("HELLO", ":00000001FF\r\n", shell: BiosShell.Classic);
        Assert.Equal("DEL HELLO.COM\r", u.OnOutput("SYSTEM READY\n> "));
        Assert.Equal("HEX HELLO\r", u.OnOutput("DEL HELLO.COM\nERROR FILE NOT FOUND\n> "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("HEX HELLO\n"));
        Assert.Equal("HELLO\r", u.OnOutput(".\n> "));
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.Equal("HELLO.COM", u.FileName);
    }

    [Fact]
    public void WorksInAnyFolder()
    {
        var u = new AppletUploader("hello", ":00000001FF\r\n");
        Assert.Equal("hex hello\r", u.OnOutput("/home/notes $ "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("hex hello\n"));
        Assert.Null(u.OnOutput("....\n/home $ x"));                       // not at a prompt yet
        Assert.Equal("hello\r", u.OnOutput("\n/home/notes $ "));
    }

    [Fact]
    public void InstallsWithoutRunning()
    {
        var u = new AppletUploader("cc", ":00000001FF\r\n", run: false);
        Assert.Equal("hex cc\r", u.OnOutput("system ready 1.3\n/ $ "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("hex cc\nsend hex:\n"));
        Assert.Null(u.OnOutput(".\n/ $ "));                       // nothing typed: cc is not run
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.True(u.Finished);
    }

    [Fact]
    public void RecognisesIntelHexFiles()
    {
        Assert.True(AppletUploader.IsIntelHex("CC.hex", System.Text.Encoding.ASCII.GetBytes(":100B0000\r\n")));
        Assert.True(AppletUploader.IsIntelHex(@"C:\x\CC.HEX", System.Text.Encoding.ASCII.GetBytes("\r\n :00000001FF")));
        Assert.False(AppletUploader.IsIntelHex("notes.txt", System.Text.Encoding.ASCII.GetBytes(":100B0000")));
        Assert.False(AppletUploader.IsIntelHex("dump.hex", System.Text.Encoding.ASCII.GetBytes("0B00: A9 00")));
    }

    [Fact]
    public void MeasuresTheProgramNotTheHexText()
    {
        var cc = Hopper6502.Asm.Assembler.Assemble(Path.Combine(TestPaths.Root, "Applets", "C", "CC2.asm"));
        string hex = cc.ToIntelHex();
        Assert.True(hex.Length > 0x7FFF);                            // the text is over 32K ...
        Assert.Equal(cc.Size, AppletUploader.HexProgramSize(hex));   // ... the program is not
        Assert.Equal(3, AppletUploader.HexProgramSize(":030B0000A900EA5F\r\n:00000001FF\r\n"));
    }

    [Fact]
    public void ReportsAFailure()
    {
        var u = new AppletUploader("hello", "hex");
        u.OnOutput("/ $ ");
        Assert.Null(u.OnOutput("hex hello\nerror directory full\n/ $ "));
        Assert.Equal(UploadStage.Failed, u.Stage);
        Assert.Equal("hex hello\nerror directory full", u.FailureText);
    }
}

public class CopyToBoardTests
{
    [Fact]
    public void ArgumentsAreTypedAfterTheName()
    {
        var u = new AppletUploader("vm", "hex", arguments: " Hello ");
        Assert.Equal("vm Hello", u.RunCommand);
        u.OnOutput("/ $ ");
        u.OnOutput("hex vm\n");
        Assert.Equal("vm Hello\r", u.OnOutput(".\n/ $ "));
        Assert.Equal(UploadStage.Running, u.Stage);
    }

    [Fact]
    public void APayloadIsSentWhenTheAppletIsReady()
    {
        var u = new AppletUploader("receive", "hex", arguments: "hello.c", payload: "4142.");
        u.OnOutput("/ $ ");
        u.OnOutput("hex receive\n");
        Assert.Equal("receive hello.c\r", u.OnOutput(".\n/ $ "));
        Assert.Equal(UploadStage.WaitingForReady, u.Stage);
        Assert.Equal("4142.", u.OnOutput("receive hello.c\nready\n"));
        Assert.False(u.Finished);
        Assert.Null(u.OnOutput("saved 0x0002 bytes\n/ $ "));
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.Equal("saved 0x0002 bytes", u.ResultText);
    }

    [Fact]
    public void AFailedSaveIsReported()
    {
        var u = new AppletUploader("receive", "hex", arguments: "x", payload: "00.");
        u.OnOutput("/ $ ");
        u.OnOutput("hex receive\n");
        u.OnOutput(".\n/ $ ");
        u.OnOutput("ready\n");
        u.OnOutput("save failed\n/ $ ");
        Assert.Equal(UploadStage.Failed, u.Stage);
    }

    [Theory]
    [InlineData("hello.c", "hello.c")]
    [InlineData(@"C:\src\my_prog-v2.asm", "myprog-v2.asm")]
    [InlineData("averyveryverylongname.text", "averyveryv.text")]
    [InlineData("README", "README")]
    [InlineData("...", "file")]
    public void BoardFileNames(string host, string board) => Assert.Equal(board, AppletUploader.BoardFileName(host));

    [Fact]
    public void PayloadIsHexEndingWithADot()
    {
        Assert.Equal("00117F13FF.", AppletUploader.ReceivePayload(new byte[] { 0x00, 0x11, 0x7F, 0x13, 0xFF }));
        string many = AppletUploader.ReceivePayload(new byte[40]);
        Assert.Equal(1, many.Count(c => c == '\r'));
    }

    [Fact]
    public void TheReceiveAppletSavesAFileOnTheCard()
    {
        string receive = Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm");
        var tool = BuildService.Build(receive, p => File.Exists(p) ? File.ReadAllText(p) : null);
        Assert.True(tool.Success, string.Join("\n", tool.Messages));

        // every byte value, XON, XOFF and Ctrl+C among them, and more than one 128-byte page
        byte[] content = Enumerable.Range(0, 300).Select(i => (byte)(i * 7)).ToArray();
        using var board = new Board();
        board.Uploader = new AppletUploader("receive", tool.ToIntelHex(), formatFirst: true,
            arguments: "data.bin", payload: AppletUploader.ReceivePayload(content));
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        Assert.Contains("saved 0x012C bytes", board.Uploader.ResultText);

        byte[] card = board.Session.CardSnapshot(400);
        var fs = new BoardFileSystem(card);
        Assert.Equal(300, Assert.Single(fs.Files, f => f.Name == "data.bin").Length);
        Assert.True(Contains(card, content), "the file's bytes are on the card");
    }

    private static bool Contains(byte[] haystack, byte[] needle)
    {
        for (int i = 0; i + needle.Length <= haystack.Length; i++)
            if (haystack.AsSpan(i, needle.Length).SequenceEqual(needle)) return true;
        return false;
    }
}
