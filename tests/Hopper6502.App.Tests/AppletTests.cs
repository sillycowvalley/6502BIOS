namespace Hopper6502.IdeTests;

/// <summary>Every applet in Applets/ builds and runs on the emulated BIOS the way the IDE runs it.</summary>
public class AppletTests
{
    public static IEnumerable<object[]> Cases() =>
        from applet in new[] { ("Editor/edit.asm", "edit"), ("C/CC.asm", "cc"), ("C/CC2.asm", "cc2"), ("VM/VM.asm", "vm"), ("VM/vasm.asm", "vasm"), ("dot.asm", "dot"), ("../Benchmarks/NRL.asm", "nrlbenchmark") }
        select new object[] { applet.Item1, applet.Item2 };

    [Theory]
    [MemberData(nameof(Cases))]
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
        board.RunUntil(() => board.Output.ToString().Contains($"$ {name}"));
        // what follows the run command
        string afterRun = board.Output.ToString()[board.Output.ToString().LastIndexOf($"$ {name}", StringComparison.Ordinal)..];
        Assert.DoesNotContain("not found", afterRun);
    }
}
