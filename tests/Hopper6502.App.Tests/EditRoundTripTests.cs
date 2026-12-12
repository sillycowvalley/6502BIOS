namespace Hopper6502.IdeTests;

/// <summary>The EDIT applet with a file copied to the board, as a person would use them through the IDE.</summary>
public class EditRoundTripTests
{
    [Fact]
    public void EditOpensAFileCopiedToTheBoard()
    {
        string receive = Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm");
        string edit = Path.Combine(TestPaths.Root, "Applets", "Editor", "edit.asm");
        string? Read(string p) => File.Exists(p) ? File.ReadAllText(p) : null;
        var tool = BuildService.Build(receive, Read);
        var editor = BuildService.Build(edit, Read);
        Assert.True(tool.Success && editor.Success);

        using var board = new Board();
        byte[] text = "FIRST LINE OF THE FILE\nSECOND LINE\n"u8.ToArray();
        board.Uploader = new AppletUploader("RECEIVE", tool.ToIntelHex(), formatFirst: true,
            arguments: "NOTES.TXT", payload: AppletUploader.ReceivePayload(text));
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);

        board.Uploader = new AppletUploader("EDIT", editor.ToIntelHex(), arguments: "NOTES.TXT");
        board.Session.Send("\r");
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        board.RunUntil(() => board.Terminal.ScreenText().Contains("SECOND LINE"));
        Assert.Contains("FIRST LINE OF THE FILE", board.Terminal.ScreenText());

        // type at the start of the file, then Ctrl+K D (save and exit): back at the prompt, the file has grown
        board.Session.Send("NEW ");
        board.RunUntil(() => board.Terminal.ScreenText().Contains("NEW FIRST LINE"));
        board.Session.Send("\x0B" + "D");
        board.RunUntil(() => board.Terminal.ScreenText().TrimEnd().EndsWith(">", StringComparison.Ordinal));
        board.Session.Send("DIR\r");
        board.RunUntil(() => System.Text.RegularExpressions.Regex.IsMatch(board.Terminal.ScreenText(), @"NOTES\.TXT[\s\S]*BYTES FREE"));
        Assert.Matches($@"NOTES\.TXT\s+{text.Length + 4}\b", board.Terminal.ScreenText());
    }
}
