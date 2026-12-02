namespace Hopper6502.IdeTests;

public class AppletUploaderTests
{
    [Fact]
    public void FileNamesTheBiosAccepts()
    {
        Assert.Equal("EDIT", AppletUploader.FileNameFor("edit"));
        Assert.Equal("IDEHELLO", AppletUploader.FileNameFor("IdeHello"));
        Assert.Equal("VERYLONG", AppletUploader.FileNameFor("VeryLongProgramName"));
        Assert.Equal("A2048", AppletUploader.FileNameFor("2048"));
        Assert.Equal("MYPROG", AppletUploader.FileNameFor("my_prog"));
    }

    [Fact]
    public void TypesTheUploadLikeAPerson()
    {
        var u = new AppletUploader("HELLO", ":00000001FF\r\n");
        Assert.Null(u.OnOutput("HOPPER BIOS\nMEMORY: 1 BYTES\n"));
        Assert.Equal("HEX HELLO\r", u.OnOutput("> "));
        Assert.Null(u.OnOutput("HEX HELLO\n"));
        Assert.Equal("Y", u.OnOutput("OVERWRITE (Y/N)? "));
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
        Assert.Equal("HEX HELLO\r", u.OnOutput("Y\n> "));
    }

    [Fact]
    public void ReportsAFailure()
    {
        var u = new AppletUploader("HELLO", "hex");
        u.OnOutput("> ");
        Assert.Null(u.OnOutput("HEX HELLO\nDIRECTORY FULL\n> "));
        Assert.Equal(UploadStage.Failed, u.Stage);
        Assert.Contains("DIRECTORY FULL", u.FailureText);
    }
}
