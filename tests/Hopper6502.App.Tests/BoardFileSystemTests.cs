using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

public class BoardFileSystemTests
{
    private static byte[] Receive(Board board, string name, byte[] content, bool format)
    {
        var tool = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"), p => File.Exists(p) ? File.ReadAllText(p) : null);
        board.Uploader = new AppletUploader("RECEIVE", tool.ToIntelHex(), formatFirst: format, arguments: name,
            payload: AppletUploader.ReceivePayload(content));
        board.Session.Send("\r");
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        return content;
    }

    [Fact]
    public void ABlankEepromIsNotFormatted()
    {
        var fs = new BoardFileSystem(Enumerable.Repeat((byte)0xFF, 0x10000).ToArray());
        Assert.False(fs.IsFormatted);
        Assert.Empty(fs.Files);
        Assert.Throws<ArgumentException>(() => new BoardFileSystem(new byte[10]));
    }

    [Fact]
    public void ReadsTheFilesTheBiosWrote()
    {
        using var board = new Board();
        byte[] small = "HELLO\n"u8.ToArray();
        byte[] large = Enumerable.Range(0, 700).Select(i => (byte)(i * 13)).ToArray();   // three sectors
        Receive(board, "SMALL.TXT", small, format: true);
        Receive(board, "LARGE.BIN", large, format: false);

        var fs = new BoardFileSystem(board.Session.EepromSnapshot());
        Assert.True(fs.IsFormatted);
        Assert.Contains(fs.Files, f => f.Name == "RECEIVE.COM" && f.IsExecutable);
        var file = Assert.Single(fs.Files, f => f.Name == "LARGE.BIN");
        Assert.Equal(700, file.Length);
        Assert.False(file.IsExecutable);
        Assert.Equal(small, fs.Read("small.txt"));
        Assert.Equal(large, fs.Read("LARGE.BIN"));
        Assert.Null(fs.Read("NOPE.TXT"));
        int used = fs.Files.Sum(f => (f.Length + 255) / 256);
        Assert.Equal((254 - used) * 256, fs.FreeBytes);
    }

    [AvaloniaFact]
    public void TheBoardFilesWindowListsThem()
    {
        using var board = new Board();
        Receive(board, "NOTES.TXT", "SOME NOTES\n"u8.ToArray(), format: true);
        byte[] eeprom = board.Session.EepromSnapshot();
        var window = new BoardFilesWindow(() => eeprom, _ => true);
        window.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains(window.Lines, l => l.StartsWith("NOTES.TXT", StringComparison.Ordinal) && l.Contains("11 bytes"));
        Assert.Contains(window.Lines, l => l.StartsWith("RECEIVE.COM", StringComparison.Ordinal) && l.EndsWith("program", StringComparison.Ordinal));
        Assert.StartsWith("2 file(s)", window.Summary);
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        string folder = Environment.GetEnvironmentVariable("HOPPER6502_SCREENSHOTS") ?? Path.Combine(AppContext.BaseDirectory, "screenshots");
        Directory.CreateDirectory(folder);
        window.CaptureRenderedFrame()?.Save(Path.Combine(folder, "board-files.png"));
        window.Close();

        var blank = new BoardFilesWindow(() => Enumerable.Repeat((byte)0xFF, 0x10000).ToArray(), _ => true);
        blank.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains("not formatted", blank.Summary);
        blank.Close();
    }
}
