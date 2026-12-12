using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>HEX uploads on the v2 board (115200 baud, RTS/CTS) and the receive flow control.</summary>
public class HexTestsV2
{
    private readonly ITestOutputHelper log;

    public HexTestsV2(ITestOutputHelper log) { this.log = log; }

    private static string Record(int address, int type, params byte[] data)
    {
        var sb = new StringBuilder();
        int sum = data.Length + (address >> 8) + (address & 0xFF) + type;
        sb.Append(':').Append(data.Length.ToString("X2")).Append(address.ToString("X4")).Append(type.ToString("X2"));
        foreach (byte b in data) { sb.Append(b.ToString("X2")); sum += b; }
        sb.Append(((-sum) & 0xFF).ToString("X2")).Append("\r\n");
        return sb.ToString();
    }

    [Fact]
    public void UploadSavesTheImageAndItRuns()
    {
        var m = new BiosMachineV2();
        var applet = Builds.Applet("SysCallTest/SysTest.asm");
        string text = m.UploadHex("SYSTEST", applet.ToIntelHex());
        Assert.Equal(new string('.', (applet.Size + 15) / 16) + "\n", text);
        var file = m.Disk.Files().Single();
        Assert.Equal("SYSTEST.COM", file.Name);
        Assert.True(file.Executable);
        Assert.Equal(applet.Image, m.Disk.Read("SYSTEST.COM"));
        m.Disk.Check();
        Assert.Equal("01 [SYSTEST]0\n", m.Command("SYSTEST"));
    }

    [Fact]
    public void UploadOfCcLargerThan32K()
    {
        var m = new BiosMachineV2();
        var cc = Builds.Applet("C/CC.asm");
        Assert.DoesNotContain("BAD", m.UploadHex("CC", cc.ToIntelHex()));
        Assert.Equal(cc.Image, m.Disk.Read("CC.COM"));
        m.Disk.Check();
    }

    [Fact]
    public void BadRecordsAbandonTheUpload()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("KEEP.TXT", new byte[700], false);
        m.Boot();
        long free = m.Disk.FreeBytes;
        string text = m.UploadHex("T", Record(0x0B00, 0, new byte[16]) + Record(0x0B20, 0, new byte[16]) + Record(0, 1));
        Assert.EndsWith("BAD HEX\n", text);
        Assert.Contains($"{free} BYTES FREE", m.Command("DIR"));
        Assert.Equal(new[] { "KEEP.TXT" }, m.Disk.Files().Select(f => f.Name));
        m.Disk.Check();
    }

    [Fact]
    public void UploadThatFillsTheDiskIsDiscarded()
    {
        var m = new BiosMachineV2(boot: false, cardSectors: 400);
        m.Disk.Write("PAD.DAT", new byte[(400 - CfDisk.FirstData - 2) * 512], false);   // 2 sectors free
        m.Boot();
        string text = m.UploadHex("SYSTEST", Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex());
        Assert.EndsWith("\nDISK FULL\n", text);
        Assert.Equal("MEMORY 54526 BYTES FREE\nDISK 1024 BYTES FREE\n", m.Command("MEM"));
        m.Disk.Check();
    }

    [Fact]
    public void ReceiveFlowControlPausesTheSenderAndLosesNothing()
    {
        // SYSTEST TIME ignores the console for a second while 300 more bytes arrive: the ring
        // buffer fills to its high-water mark, the BIOS stops emptying the UART's FIFO and the
        // UART drops RTS; the host waits, and every byte reaches SYSTEST KEYS afterwards
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Boot();
        bool paused = false;
        m.Mark();
        m.Type("SYSTEST TIME\r" + "SYSTEST KEYS\r" + new string('a', 300) + "Q");
        long end = m.Cycles + 2_000_000_000;
        while (!m.Output.Contains("51 \n> ") && m.Cycles < end)
        {
            m.Run(10_000);
            paused |= !m.Sbc.Uart.Rts;
        }
        string text = m.WaitFor("51 \n> ");
        Assert.True(paused);
        Assert.Contains(string.Concat(Enumerable.Repeat("61 ", 300)) + "51 \n", text);
        Assert.True(m.Sbc.Uart.Rts);
    }

    [Fact]
    public void HexNeedsAName()
    {
        var m = new BiosMachineV2();
        Assert.Equal("FILENAME EXPECTED\n", m.Command("HEX"));
        Assert.Equal("FILENAME TOO LONG\n", m.Command("HEX ABCDEFGHIJKLM"));   // ABCDEFGHIJKLM.COM: 17 characters
    }
}
