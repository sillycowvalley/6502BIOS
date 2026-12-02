namespace Hopper6502.IdeTests;

public class AppletUploaderTests
{
    [Fact]
    public void FileNamesTheBiosAccepts()
    {
        Assert.Equal("EDIT", AppletUploader.FileNameFor("edit"));
        Assert.Equal("IDEHELLO", AppletUploader.FileNameFor("IdeHello"));
        Assert.Equal("VERYLONGP", AppletUploader.FileNameFor("VeryLongProgramName"));   // NAME.COM fits 13
        Assert.Equal("NRLBENCH", AppletUploader.FileNameFor("NRLBench"));
        Assert.Equal("A2048", AppletUploader.FileNameFor("2048"));
        Assert.Equal("MYPROG", AppletUploader.FileNameFor("my_prog"));
        Assert.True(AppletUploader.IsShortened("VeryLongProgramName"));
        Assert.False(AppletUploader.IsShortened("IdeHello"));
        Assert.False(AppletUploader.IsShortened("my_prog"));
    }

    [Fact]
    public void TypesTheUploadLikeAPerson()
    {
        var u = new AppletUploader("HELLO", ":00000001FF\r\n");
        Assert.Null(u.OnOutput("HOPPER BIOS\nMEMORY: 1 BYTES\n"));
        Assert.Equal("DEL HELLO.COM\r", u.OnOutput("> "));
        Assert.Equal("HEX HELLO\r", u.OnOutput("DEL HELLO.COM\n> "));
        Assert.Equal("Y", u.OnOutput("HEX HELLO\nOVERWRITE (Y/N)? "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("Y\nREADY FOR HEX:\n"));
        Assert.Equal(UploadStage.SendingHex, u.Stage);
        Assert.Null(u.OnOutput("....\nHEX: 45 BYTES\n"));
        Assert.Equal("HELLO\r", u.OnOutput("> "));
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.Null(u.OnOutput("> "));
    }

    [Fact]
    public void FormatsABlankEepromFirst()
    {
        var u = new AppletUploader("HELLO", "hex", formatFirst: true);
        Assert.Equal("FORMAT\r", u.OnOutput("EEPROM: 64K, 0 BYTES AVAILABLE\n> "));
        Assert.Equal("Y", u.OnOutput("FORMAT\nFORMAT WILL ERASE ALL FILES (Y/N)? "));
        Assert.Equal("DEL HELLO.COM\r", u.OnOutput("Y\n> "));
        Assert.Equal("HEX HELLO\r", u.OnOutput("DEL HELLO.COM\nFILE NOT FOUND\n> "));
    }

    [Fact]
    public void TheNewBiosSaysNothingBeforeTheHexOrAfterIt()
    {
        var u = new AppletUploader("HELLO", ":00000001FF\r\n");
        Assert.Equal("DEL HELLO.COM\r", u.OnOutput("SYSTEM READY\n> "));
        Assert.Equal("HEX HELLO\r", u.OnOutput("DEL HELLO.COM\nERROR FILE NOT FOUND\n> "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("HEX HELLO\n"));
        Assert.Equal("HELLO\r", u.OnOutput(".\n> "));
        Assert.Equal(UploadStage.Running, u.Stage);
    }

    [Fact]
    public void InstallsWithoutRunning()
    {
        var u = new AppletUploader("CC", ":00000001FF\r\n", run: false);
        Assert.Equal("DEL CC.COM\r", u.OnOutput("SYSTEM READY\n> "));
        Assert.Equal("HEX CC\r", u.OnOutput("DEL CC.COM\nFILE NOT FOUND\n> "));
        Assert.Equal(":00000001FF\r\n", u.OnOutput("HEX CC\nSEND HEX:\n"));
        Assert.Null(u.OnOutput(".\n> "));                       // nothing typed: CC is not run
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
        var cc = Hopper6502.Asm.Assembler.Assemble(Path.Combine(TestPaths.Root, "Applets", "C", "CC.asm"));
        string hex = cc.ToIntelHex();
        Assert.True(hex.Length > 0x7FFF);                            // the text is over 32K ...
        Assert.Equal(cc.Size, AppletUploader.HexProgramSize(hex));   // ... the program is not
        Assert.Equal(3, AppletUploader.HexProgramSize(":030B0000A900EA5F\r\n:00000001FF\r\n"));
    }

    [Fact]
    public void ReportsAFailure()
    {
        var u = new AppletUploader("HELLO", "hex");
        u.OnOutput("> ");
        u.OnOutput("DEL HELLO.COM\n> ");
        Assert.Null(u.OnOutput("HEX HELLO\nDIRECTORY FULL\n> "));
        Assert.Equal(UploadStage.Failed, u.Stage);
        Assert.Contains("DIRECTORY FULL", u.FailureText);
    }
}

public class CopyToBoardTests
{
    [Fact]
    public void ArgumentsAreTypedAfterTheName()
    {
        var u = new AppletUploader("VM", "hex", arguments: " hello ");
        Assert.Equal("VM HELLO", u.RunCommand);
        u.OnOutput("> ");
        u.OnOutput("DEL X.COM\n> ");
        u.OnOutput("READY FOR HEX:\n");
        Assert.Equal("VM HELLO\r", u.OnOutput("HEX: 3 BYTES\n> "));
        Assert.Equal(UploadStage.Running, u.Stage);
    }

    [Fact]
    public void APayloadIsSentWhenTheAppletIsReady()
    {
        var u = new AppletUploader("RECEIVE", "hex", arguments: "HELLO.C", payload: "4142.");
        u.OnOutput("> ");
        u.OnOutput("DEL X.COM\n> ");
        u.OnOutput("READY FOR HEX:\n");
        Assert.Equal("RECEIVE HELLO.C\r", u.OnOutput("HEX: 3 BYTES\n> "));
        Assert.Equal(UploadStage.WaitingForReady, u.Stage);
        Assert.Equal("4142.", u.OnOutput("RECEIVE HELLO.C\nREADY\n"));
        Assert.False(u.Finished);
        Assert.Null(u.OnOutput("SAVED 0x0002 BYTES\n> "));
        Assert.Equal(UploadStage.Running, u.Stage);
        Assert.Equal("SAVED 0x0002 BYTES", u.ResultText);
    }

    [Fact]
    public void AFailedSaveIsReported()
    {
        var u = new AppletUploader("RECEIVE", "hex", arguments: "X", payload: "00.");
        u.OnOutput("> ");
        u.OnOutput("DEL X.COM\n> ");
        u.OnOutput("READY FOR HEX:\n");
        u.OnOutput("HEX: 3 BYTES\n> ");
        u.OnOutput("READY\n");
        u.OnOutput("SAVE FAILED\n> ");
        Assert.Equal(UploadStage.Failed, u.Stage);
    }

    [Theory]
    [InlineData("hello.c", "HELLO.C")]
    [InlineData(@"C:\src\my_prog-v2.asm", "MYPROGV2.ASM")]
    [InlineData("averyveryverylongname.text", "AVERYVERY.TEX")]
    [InlineData("README", "README")]
    [InlineData("...", "FILE")]
    public void BoardFileNames(string host, string board) => Assert.Equal(board, AppletUploader.BoardFileName(host));

    [Fact]
    public void PayloadIsHexEndingWithADot()
    {
        Assert.Equal("00117F13FF.", AppletUploader.ReceivePayload(new byte[] { 0x00, 0x11, 0x7F, 0x13, 0xFF }));
        string many = AppletUploader.ReceivePayload(new byte[40]);
        Assert.Equal(1, many.Count(c => c == '\r'));
    }

    [Fact]
    public void TheReceiveAppletSavesAFileOnTheEeprom()
    {
        string receive = Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm");
        var tool = BuildService.Build(receive, p => File.Exists(p) ? File.ReadAllText(p) : null);
        Assert.True(tool.Success, string.Join("\n", tool.Messages));

        // every byte value, XON, XOFF and Ctrl+C among them, and more than one 128-byte page
        byte[] content = Enumerable.Range(0, 300).Select(i => (byte)(i * 7)).ToArray();
        using var board = new Board();
        board.Uploader = new AppletUploader("RECEIVE", tool.ToIntelHex(), formatFirst: true,
            arguments: "DATA.BIN", payload: AppletUploader.ReceivePayload(content));
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        Assert.Contains("SAVED 0x012C BYTES", board.Uploader.ResultText);

        board.Session.Send("DIR\r");
        board.RunUntil(() => board.Terminal.ScreenText().Contains("FILES,"));
        Assert.Matches(@"DATA\.BIN\s+300 BYTES", board.Terminal.ScreenText());

        string image = Path.Combine(TestPaths.TempFolder(), "EEPROM.bin");
        board.Session.SaveEeprom(image);
        byte[] eeprom = File.ReadAllBytes(image);
        Assert.True(Contains(eeprom, content[..128]) && Contains(eeprom, content[128..256]) && Contains(eeprom, content[256..]),
            "the file's bytes are on the EEPROM");
    }

    private static bool Contains(byte[] haystack, byte[] needle)
    {
        for (int i = 0; i + needle.Length <= haystack.Length; i++)
            if (haystack.AsSpan(i, needle.Length).SequenceEqual(needle)) return true;
        return false;
    }
}
