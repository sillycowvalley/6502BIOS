namespace Hopper6502.IdeTests;

/// <summary>Every applet in Applets/ builds and runs on the emulated BIOS the way the IDE runs it.</summary>
public class AppletTests
{
    public static IEnumerable<object[]> Cases() =>
        from bios in new[] { "old", "new" }
        from applet in new[] { ("Editor/edit.asm", "EDIT"), ("C/CC.asm", "CC"), ("VM/VM.asm", "VM"), ("VM/vasm.asm", "VASM"), ("dot.asm", "DOT"), ("../Benchmarks/NRL.asm", "NRLBENCHM") }
        select new object[] { applet.Item1, applet.Item2, bios };

    [Theory]
    [MemberData(nameof(Cases))]
    public void BuildsUploadsAndStarts(string relative, string name, string bios)
    {
        string path = Path.Combine(TestPaths.Root, "Applets", relative);
        var result = BuildService.Build(path, p => File.Exists(p) ? File.ReadAllText(p) : null);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.True(result.IsApplet);
        Assert.Equal(name, AppletUploader.FileNameFor(BuildService.DeclaredName(File.ReadAllText(path))!));

        using var board = new Board(bios: bios);
        board.Uploader = new AppletUploader(name, result.ToIntelHex(), formatFirst: true);
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        if (bios == "old") Assert.Contains($"HEX: {result.Size} BYTES", board.Output.ToString());   // the new BIOS prints no summary
        board.RunUntil(() => board.Output.ToString().Contains($"> {name}"));
        // what follows the run command (the DEL before the upload may say FILE NOT FOUND: that is fine)
        string afterRun = board.Output.ToString()[board.Output.ToString().LastIndexOf($"> {name}", StringComparison.Ordinal)..];
        Assert.DoesNotContain("FILE NOT FOUND", afterRun);
    }
}
