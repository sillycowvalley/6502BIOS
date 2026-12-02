namespace Hopper6502.IdeTests;

/// <summary>Every applet in Applets/ builds and runs on the emulated BIOS the way the IDE runs it.</summary>
public class AppletTests
{
    [Theory]
    [InlineData("Editor/edit.asm", "EDIT")]
    [InlineData("C/CC.asm", "CC")]
    [InlineData("VM/VM.asm", "VM")]
    [InlineData("VM/vasm.asm", "VASM")]
    [InlineData("dot.asm", "DOT")]
    [InlineData("NRL.asm", "NRLBENCH")]
    public void BuildsUploadsAndStarts(string relative, string name)
    {
        string path = Path.Combine(TestPaths.Root, "Applets", relative);
        var result = BuildService.Build(path, p => File.Exists(p) ? File.ReadAllText(p) : null);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.True(result.IsApplet);
        Assert.Equal(name, AppletUploader.FileNameFor(BuildService.DeclaredName(File.ReadAllText(path))!));

        using var board = new Board();
        board.Uploader = new AppletUploader(name, result.ToIntelHex(), formatFirst: true);
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        Assert.Contains($"HEX: {result.Size} BYTES", board.Output.ToString());
        board.RunUntil(() => board.Output.ToString().Contains($"> {name}"));
        // what follows the run command (the DEL before the upload may say FILE NOT FOUND: that is fine)
        string afterRun = board.Output.ToString()[board.Output.ToString().LastIndexOf($"> {name}", StringComparison.Ordinal)..];
        Assert.DoesNotContain("FILE NOT FOUND", afterRun);
    }
}
