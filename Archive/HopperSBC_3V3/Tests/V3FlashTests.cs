using System.Text;
using Avalonia.Headless.XUnit;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.IdeTests;

/// <summary>The v3 board in the IDE: its flash image, Board Files on HF3, and file transfers over a serial line.</summary>
public class V3FlashTests
{
    private static AssemblyResult BiosV3()
    {
        var bios = Assembler.Assemble(Path.Combine(TestPaths.Root, "BIOS", "V3", "BIOS.asm"), new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcDefinesFor(3)) });
        Assert.True(bios.Success, string.Join("\n", bios.Messages));
        return bios;
    }

    [Fact]
    public void TheFlashImageIsLoadedAndSavedOnlyWhenWritten()
    {
        string path = Path.Combine(TestPaths.TempFolder(), "Flash", "Flash.bin");
        var flash = new byte[Sst39Flash.Size];
        Array.Fill(flash, (byte)0xFF);
        var volume = new Hf3Volume(flash);
        volume.Format();
        volume.Write("KEEP.TXT", Encoding.ASCII.GetBytes("kept"));
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllBytes(path, flash);

        var bios = BiosV3();
        using (var session = new EmulatorSession(BoardModel.V3))
        {
            session.LoadFlash(path);
            session.LoadRom(bios.Image, bios.Origin);
            Assert.False(session.DiskNeedsFormat);
            Assert.False(session.SaveFlash(path));                   // nothing written yet: the file is left alone
            var files = new BoardFileSystem(session.FlashSnapshot());
            Assert.Equal(FileSystemLayout.HF3, files.Layout);
            Assert.Equal("kept", Encoding.ASCII.GetString(files.Read("KEEP.TXT")!));
            Assert.Equal(119 * 4096, files.FreeBytes);
        }
    }

    [Fact]
    public void BoardFilesListsAnErasedFlashAsNotFormatted()
    {
        var flash = new byte[Sst39Flash.Size];
        Array.Fill(flash, (byte)0xFF);
        var files = new BoardFileSystem(flash);
        Assert.False(files.IsFormatted);
        Assert.Empty(files.Files);
        Assert.Equal(0, files.FreeBytes);
    }

    /// <summary>A v3 board at its prompt, with a file system and the given files.</summary>
    private static HopperSbcV3 BootV3(params (string name, byte[] data)[] files)
    {
        var sbc = new HopperSbcV3();
        var bios = BiosV3();
        var volume = new Hf3Volume(sbc.Flash.Data);
        volume.Format();
        foreach (var (name, data) in files) volume.Write(name, data);
        sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        sbc.Reset();
        var text = new StringBuilder();
        sbc.Transmitted += b => text.Append((char)b);
        for (int i = 0; i < 500 && !text.ToString().EndsWith("> ", StringComparison.Ordinal); i++) sbc.RunCycles(100_000);
        Assert.EndsWith("> ", text.ToString());
        return sbc;
    }

    /// <summary>Runs a transfer against the board as the Real Board Console does (bytes both ways, a tick per slice).</summary>
    private static string Run(HopperSbcV3 sbc, SerialTransfer transfer)
    {
        var shown = new StringBuilder();
        transfer.Text += b => shown.Append((char)b);
        var queue = new Queue<byte>();
        sbc.Transmitted += queue.Enqueue;
        sbc.Receive(transfer.Start());
        for (int slice = 0; slice < 200_000 && transfer.Running; slice++)
        {
            sbc.RunCycles(20_000);                                   // 2.5 ms
            while (queue.Count > 0 && transfer.Running) sbc.Receive(transfer.OnReceived(queue.Dequeue()));
            sbc.Receive(transfer.OnTick(TimeSpan.FromMilliseconds(2.5)));
        }
        for (int slice = 0; slice < 2000 && !shown.ToString().EndsWith("> ", StringComparison.Ordinal); slice++)
        {
            sbc.RunCycles(20_000);                                   // the prompt after it (the save commits first)
            while (queue.Count > 0) sbc.Receive(transfer.OnReceived(queue.Dequeue()));
        }
        sbc.Transmitted -= queue.Enqueue;
        return shown.ToString();
    }

    [Fact]
    public void SendFileSavesItOnTheBoard()
    {
        var sbc = BootV3();
        byte[] data = Enumerable.Range(0, 5000).Select(i => (byte)(i * 13)).ToArray();
        var t = SerialTransfer.Send("data.bin", data);
        Assert.Equal("RX DATA.BIN\r", t.Command);
        string shown = Run(sbc, t);
        Assert.True(t.Done, t.Error + "\n" + shown.Replace("\r", "\\r").Replace("\n", "\\n"));
        Assert.Contains("RECEIVING", shown);
        Assert.Equal(data, new Hf3Volume(sbc.Flash.Data).Read("DATA.BIN"));
    }

    [Fact]
    public void ReceiveFileFetchesItFromTheBoard()
    {
        byte[] data = Enumerable.Range(0, 3000).Select(i => (byte)(i * 5 + 1)).ToArray();
        var sbc = BootV3(("NOTES.TXT", data));
        var t = SerialTransfer.Receive("notes.txt");
        Run(sbc, t);
        Assert.True(t.Done, t.Error);
        Assert.Equal(data, t.Data);
    }

    [Fact]
    public void AMissingFileStopsTheTransferWithTheBoardsMessage()
    {
        var sbc = BootV3();
        var t = SerialTransfer.Receive("NOPE.TXT");
        string shown = Run(sbc, t);
        Assert.False(t.Running);
        Assert.False(t.Done);
        Assert.Contains("FILE NOT FOUND", shown);
        Assert.Contains("did not start", t.Error);
    }

    [Fact]
    public void HexSendWaitsForTheBoardToAsk()
    {
        var h = new HexSend("HEX HELLO\r", ":00000001FF\r\n");
        foreach (char c in "HEX HELLO\n") Assert.Empty(h.OnReceived((byte)c));
        byte[] sent = Array.Empty<byte>();
        foreach (char c in "SEND HEX:\n") sent = h.OnReceived((byte)c);
        Assert.Equal(":00000001FF\r\n", Encoding.ASCII.GetString(sent));
        Assert.True(h.Sent);
    }

    [AvaloniaFact]
    public void TheRealBoardConsoleOpens()
    {
        var panel = new RealBoardPanel();
        var window = new Avalonia.Controls.Window { Content = panel };
        window.Show();
        panel.Open();
        Assert.False(panel.Connected);
        panel.Shut();
        window.Close();
    }
}
