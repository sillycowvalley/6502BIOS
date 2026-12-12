using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using System.Text;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

public class BoardFileSystemTests
{
    private static byte[] Receive(Board board, string name, byte[] content, bool format)
    {
        var tool = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"), p => File.Exists(p) ? File.ReadAllText(p) : null);
        board.Uploader = new AppletUploader("receive", tool.ToIntelHex(), formatFirst: format, arguments: name,
            payload: AppletUploader.ReceivePayload(content));
        board.Session.Send("\r");
        board.RunUntil(() => board.Uploader.Finished);
        Assert.Equal(UploadStage.Running, board.Uploader.Stage);
        return content;
    }

    [Fact]
    public void ReadsTheFilesTheBiosWrote()
    {
        using var board = new Board();
        byte[] small = "HELLO\n"u8.ToArray();
        byte[] large = Enumerable.Range(0, 700).Select(i => (byte)(i * 13)).ToArray();   // three sectors
        Receive(board, "small.txt", small, format: true);
        Receive(board, "large.bin", large, format: false);

        var fs = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.True(fs.IsFormatted);
        Assert.Contains(fs.Files, f => f.Name == "receive" && f.IsExecutable);
        var file = Assert.Single(fs.Files, f => f.Name == "large.bin");
        Assert.Equal(700, file.Length);
        Assert.False(file.IsExecutable);
        Assert.Equal(small, fs.Read("small.txt"));
        Assert.Equal(large, fs.Read("large.bin"));
        Assert.Null(fs.Read("LARGE.BIN"));                                  // names are case-sensitive
        Assert.Null(fs.Read("nope.txt"));
        Assert.True(fs.FreeBytes > 0 && fs.FreeBytes % 512 == 0);
        Assert.Throws<ArgumentException>(() => new BoardFileSystem(new byte[10]));
    }

    [AvaloniaFact]
    public void TheBoardFilesWindowListsThem()
    {
        using var board = new Board();
        Receive(board, "notes.txt", "SOME NOTES\n"u8.ToArray(), format: true);
        byte[] card = board.Session.CardSnapshot(BoardFileSystem.CardMetadataSectors);
        byte[] whole = board.Session.CardSnapshot();
        var window = new BoardFilesWindow(() => card, _ => true, () => whole);
        window.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains(window.Lines, l => l.StartsWith("notes.txt", StringComparison.Ordinal) && l.Contains("11 bytes"));
        Assert.Contains(window.Lines, l => l.StartsWith("receive", StringComparison.Ordinal) && l.EndsWith("program", StringComparison.Ordinal));
        Assert.StartsWith("2 file(s)", window.Summary);
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        string folder = Environment.GetEnvironmentVariable("HOPPER6502_SCREENSHOTS") ?? Path.Combine(AppContext.BaseDirectory, "screenshots");
        Directory.CreateDirectory(folder);
        window.CaptureRenderedFrame()?.Save(Path.Combine(folder, "board-files.png"));
        window.Close();

        var blank = new BoardFilesWindow(() => new byte[BoardFileSystem.CardMetadataSectors * 512], _ => true);
        blank.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.Contains("not formatted", blank.Summary);
        blank.Close();
    }
    [Fact]
    public void ReadsTheV2CardFileSystem()
    {
        // a 500-sector card: header, table (sectors 1-256), directory (257-320), data from 321
        var card = new byte[500 * 512];
        void Word(int at, int value) { card[at] = (byte)value; card[at + 1] = (byte)(value >> 8); }
        Assert.Equal(FileSystemLayout.None, new BoardFileSystem(card).Layout);
        Assert.True(new BoardFileSystem(card).IsCard);
        "HF4"u8.ToArray().CopyTo(card, 0);
        Word(3, 500);
        Word(5, 500 - 321 - 2);
        // the folder bin, entry 0
        int entry = 257 * 512;
        "bin"u8.ToArray().CopyTo(card, entry);
        card[entry + 16] = 0x40;
        // notes.txt, 600 bytes in sectors 400 then 380
        entry = 257 * 512 + 5 * 32;
        "notes.txt"u8.ToArray().CopyTo(card, entry);
        Word(entry + 19, 400);
        card[entry + 21] = 600 & 0xFF;
        card[entry + 22] = 600 >> 8;
        Word(512 + 400 * 2, 380);
        Word(512 + 380 * 2, 0xFFFF);
        for (int i = 0; i < 600; i++) card[(i < 512 ? 400 * 512 + i : 380 * 512 + i - 512)] = (byte)i;
        // run in /bin, an empty program
        entry = 257 * 512 + 9 * 32;
        "run"u8.ToArray().CopyTo(card, entry);
        card[entry + 16] = 0x80;
        Word(entry + 17, 1);                                    // in entry 0, the folder bin

        var fs = new BoardFileSystem(card);
        Assert.Equal(FileSystemLayout.HF4, fs.Layout);
        Assert.Equal((500 - 323) * 512L, fs.FreeBytes);
        Assert.Equal(new[] { "notes.txt", "bin/run" }, fs.Files.Select(f => f.Name));
        Assert.True(fs.Files[1].IsExecutable);
        Assert.Equal(Enumerable.Range(0, 600).Select(i => (byte)i), fs.Read("notes.txt"));
        Assert.Empty(fs.Read("bin/run")!);

        // the header, table and directory alone list the files
        var metadata = new BoardFileSystem(card[..(BoardFileSystem.CardMetadataSectors * 512)]);
        Assert.Equal(2, metadata.Files.Count);
        Assert.Throws<ArgumentException>(() => new BoardFileSystem(new byte[1000]));
    }
}
