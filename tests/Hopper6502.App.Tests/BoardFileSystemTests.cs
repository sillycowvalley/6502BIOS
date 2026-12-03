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

    /// <summary>An image in the new BIOS's layout (Docs/FileSystem.md on bios-clean), built by hand.</summary>
    private static byte[] Hf1Image(params (string Name, byte[] Data, bool Executable)[] files)
    {
        var image = new byte[0x10000];
        image[0] = (byte)'H'; image[1] = (byte)'F'; image[2] = (byte)'1';
        int next = 3, entry = 0;
        foreach (var (name, data, executable) in files)
        {
            int at = 256 + entry++ * 16;
            Encoding.ASCII.GetBytes(name).CopyTo(image, at);
            int first = data.Length == 0 ? 0 : next;
            image[at + 13] = (byte)first;
            int raw = data.Length | (executable ? 0x8000 : 0);
            image[at + 14] = (byte)raw; image[at + 15] = (byte)(raw >> 8);
            for (int offset = 0; offset < data.Length; offset += 256)
            {
                int sector = next++;
                data.AsSpan(offset, Math.Min(256, data.Length - offset)).CopyTo(image.AsSpan(sector * 256));
                image[sector] = (byte)(offset + 256 < data.Length ? next : 1);
            }
        }
        return image;
    }

    [Fact]
    public void ReadsTheNewBiosLayout()
    {
        byte[] big = Enumerable.Range(0, 600).Select(i => (byte)(i * 3)).ToArray();
        var fs = new BoardFileSystem(Hf1Image(("THIRTEENCHARS", big, false), ("EDIT.COM", new byte[] { 1, 2, 3 }, true), ("EMPTY", Array.Empty<byte>(), false)));
        Assert.Equal(FileSystemLayout.HF1, fs.Layout);
        Assert.Equal(new[] { "THIRTEENCHARS", "EDIT.COM", "EMPTY" }, fs.Files.Select(f => f.Name));
        Assert.Equal(big, fs.Read("THIRTEENCHARS"));
        Assert.True(fs.Files[1].IsExecutable);
        Assert.Equal(new byte[] { 1, 2, 3 }, fs.Read("edit.com"));
        Assert.Empty(fs.Read("EMPTY")!);
        Assert.Equal((253 - 4) * 256, fs.FreeBytes);
        Assert.Equal(FileSystemLayout.Hopper, new BoardFileSystem(OldFormatted()).Layout);
    }

    private static byte[] OldFormatted()
    {
        var image = new byte[0x10000];
        image[0] = 1; image[1] = 1;
        return image;
    }

    /// <summary>
    /// The new BIOS (BIOS/BIOS.asm, once it is on this branch) on the emulated board: an applet
    /// uploaded with HEX and a file saved by RECEIVE, read back from its EEPROM. Until the new
    /// BIOS is here this test has nothing to run and passes.
    /// </summary>
    [Fact]
    public void TheNewBiosWritesWhatTheReaderReads()
    {
        string path = Path.Combine(TestPaths.Root, "BIOS", "BIOS.asm");
        if (!File.Exists(path)) return;
        var bios = Hopper6502.Asm.Assembler.Assemble(path);
        Assert.True(bios.Success, string.Join("\n", bios.Messages.Take(10)));
        using var session = new EmulatorSession(BoardConfig.RamFor(bios.Origin));
        session.LoadRom(bios.Image, bios.Origin);
        session.EraseEeprom();
        session.Reset();
        var tool = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"), p => File.Exists(p) ? File.ReadAllText(p) : null);
        byte[] content = Enumerable.Range(0, 600).Select(i => (byte)(i * 7)).ToArray();
        var u = new AppletUploader("RECEIVE", tool.ToIntelHex(), formatFirst: true, arguments: "NOTES.TXT", payload: AppletUploader.ReceivePayload(content));
        for (long ran = 0; ran < 800_000_000 && !u.Finished; ran += 80_000)
        {
            session.RunForCycles(80_000);
            if (u.OnOutput(Encoding.ASCII.GetString(session.TakeOutput().ToArray())) is { } reply) session.Send(reply);
        }
        Assert.True(u.Stage == UploadStage.Running, u.FailureText);
        var fs = new BoardFileSystem(session.EepromSnapshot());
        Assert.Equal(FileSystemLayout.HF1, fs.Layout);
        Assert.Equal(content, fs.Read("NOTES.TXT"));
        Assert.Contains(fs.Files, f => f.Name == "RECEIVE.COM" && f.IsExecutable && f.Length == tool.Size);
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
    [Fact]
    public void ReadsTheV2CardFileSystem()
    {
        // a 400-sector card: header, table (sectors 1-256), directory (257-272), data from 273
        var card = new byte[400 * 512];
        void Word(int at, int value) { card[at] = (byte)value; card[at + 1] = (byte)(value >> 8); }
        Assert.Equal(FileSystemLayout.None, new BoardFileSystem(card).Layout);
        Assert.True(new BoardFileSystem(card).IsCard);
        "HF2"u8.ToArray().CopyTo(card, 0);
        Word(3, 400);
        Word(5, 400 - 273 - 2);
        // NOTES.TXT, 600 bytes in sectors 300 then 280
        int entry = 257 * 512 + 5 * 32;
        "NOTES.TXT"u8.ToArray().CopyTo(card, entry);
        Word(entry + 17, 300);
        card[entry + 19] = 600 & 0xFF;
        card[entry + 20] = 600 >> 8;
        Word(512 + 300 * 2, 280);
        Word(512 + 280 * 2, 0xFFFF);
        for (int i = 0; i < 600; i++) card[(i < 512 ? 300 * 512 + i : 280 * 512 + i - 512)] = (byte)i;
        // RUN.COM, an empty program
        entry = 257 * 512 + 9 * 32;
        "RUN.COM"u8.ToArray().CopyTo(card, entry);
        card[entry + 16] = 0x80;

        var fs = new BoardFileSystem(card);
        Assert.Equal(FileSystemLayout.HF2, fs.Layout);
        Assert.Equal((400 - 275) * 512L, fs.FreeBytes);
        Assert.Equal(new[] { "NOTES.TXT", "RUN.COM" }, fs.Files.Select(f => f.Name));
        Assert.True(fs.Files[1].IsExecutable);
        Assert.Equal(Enumerable.Range(0, 600).Select(i => (byte)i), fs.Read("notes.txt"));
        Assert.Empty(fs.Read("RUN.COM")!);

        // the header, table and directory alone list the files
        var metadata = new BoardFileSystem(card[..(BoardFileSystem.CardMetadataSectors * 512)]);
        Assert.Equal(2, metadata.Files.Count);
        Assert.Throws<ArgumentException>(() => new BoardFileSystem(new byte[1000]));
    }
}
