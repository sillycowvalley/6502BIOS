using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>HEX uploads on the v2 board (115200 baud, RTS/CTS) and the receive flow control.</summary>
public class HexTests
{
    private readonly ITestOutputHelper log;

    public HexTests(ITestOutputHelper log) { this.log = log; }

    private static string SysTestHex => Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();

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
        var m = new BiosMachine();
        var applet = Builds.Applet("SysCallTest/SysTest.asm");
        string text = m.UploadHex("systest", applet.ToIntelHex());
        int records = (applet.Size + Hopper6502.Asm.AssemblyResult.HexRecordSize - 1) / Hopper6502.Asm.AssemblyResult.HexRecordSize;
        Assert.Equal(new string('.', records) + "\n", text);   // a dot per record
        var file = m.Disk.Files().Single();
        Assert.Equal("systest", file.Name);
        Assert.True(file.Executable);
        Assert.Equal(applet.Image, m.Disk.Read("systest"));
        m.Disk.Check();
        Assert.Equal("01 [systest]0\n", m.Command("systest"));
    }

    [Fact]
    public void UploadOfCcLargerThan32K()
    {
        var m = new BiosMachine();
        var cc = Builds.Applet("C/CC.asm");
        Assert.DoesNotContain("BAD", m.UploadHex("cc", cc.ToIntelHex()));
        Assert.Equal(cc.Image, m.Disk.Read("cc"));
        m.Disk.Check();
    }

    [Fact]
    public void BadRecordsAbandonTheUpload()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("keep.txt", new byte[700], false);
        m.Boot();
        long free = m.Disk.FreeBytes;
        string text = m.UploadHex("t", Record(0x0B00, 0, new byte[16]) + Record(0x0B20, 0, new byte[16]) + Record(0, 1));
        Assert.EndsWith("bad hex\n", text);
        Assert.Contains($"disk {free} bytes free", m.Command("mem"));
        Assert.Equal(new[] { "keep.txt" }, m.Disk.Files().Select(f => f.Name));
        m.Disk.Check();
    }

    [Fact]
    public void UploadThatFillsTheDiskIsDiscarded()
    {
        var m = new BiosMachine(boot: false, cardSectors: 400);
        m.Disk.Write("pad.dat", new byte[(400 - CfDisk.FirstData - 2) * 512], false);   // 2 sectors free
        m.Boot();
        string text = m.UploadHex("systest", Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex());
        Assert.EndsWith("\ndisk full\n", text);
        Assert.Equal("memory 54526 bytes free\ndisk 1024 bytes free\n", m.Command("mem"));
        m.Disk.Check();
    }

    [Fact]
    public void ReceiveFlowControlPausesTheSenderAndLosesNothing()
    {
        // SYSTEST TIME ignores the console for a second while 300 more bytes arrive: the ring
        // buffer fills to its high-water mark, the BIOS stops emptying the UART's FIFO and the
        // UART drops RTS; the host waits, and every byte reaches SYSTEST KEYS afterwards
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Boot();
        bool paused = false;
        m.Mark();
        m.Type("systest TIME\r" + "systest KEYS\r" + new string('a', 300) + "Q");
        long end = m.Cycles + 2_000_000_000;
        while (!m.Output.Contains("51 \n/ $ ") && m.Cycles < end)
        {
            m.Run(10_000);
            paused |= !m.Sbc.Uart.Rts;
        }
        string text = m.WaitFor("51 \n/ $ ");
        Assert.True(paused);
        Assert.Contains(string.Concat(Enumerable.Repeat("61 ", 300)) + "51 \n", text);
        Assert.True(m.Sbc.Uart.Rts);
    }

    /// <summary>
    /// receive (Install /usr's way of copying a file) takes the largest file Install /usr sends,
    /// Applets/System/Float.asm (about 60,000 hex characters), with the flow control pausing the
    /// sender while each page is written.
    /// </summary>
    [Fact]
    public void ReceiveTakesTheLargestUsrFile()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/receive", Builds.Applet("Tools/receive.asm").Image, true);
        m.Boot();
        byte[] data = File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", "System", "Float.asm")));
        var hex = new StringBuilder();
        for (int i = 0; i < data.Length; i++)
        {
            hex.Append(data[i].ToString("X2"));
            if (i % 32 == 31) hex.Append('\r');
        }
        hex.Append('.');
        m.Mark();
        m.Type("receive float.asm\r");
        m.WaitFor("ready\n");
        m.Mark();
        m.Type(hex.ToString());
        Assert.Equal($"saved 0x{data.Length:X4} bytes\n/ $ ", m.WaitFor("$ ", 4_000_000_000));
        Assert.Equal(data, m.Disk.Read("float.asm"));
        m.Disk.Check();
    }

    [Fact]
    public void HexNeedsAName()
    {
        var m = new BiosMachine();
        Assert.Equal("filename expected\n", m.Command("hex"));
        Assert.Equal("filename too long\n", m.Command("hex abcdefghijklmnop"));   // 16 characters (15 is the most)
    }

    [Fact]
    public void OverwriteAsksFirst()
    {
        var m = new BiosMachine();
        m.UploadHex("systest", Record(0x0B00, 0, 1, 2, 3) + Record(0, 1));
        m.Mark();
        m.Type("hex systest\r");
        Assert.Contains("overwrite (y/n)? ", m.WaitFor("? "));
        m.Type("N");
        Assert.Equal("N\n/ $ ", m.WaitFor("$ "));
        m.Mark();
        m.Type("hex systest\r");
        m.WaitFor("? ");
        m.Type("Y");
        m.WaitFor("send hex:\n");
        m.Type(SysTestHex);
        m.WaitFor("$ ", 2_000_000_000);
        Assert.Single(m.Disk.Files());
        Assert.Equal(Builds.Applet("SysCallTest/SysTest.asm").Image, m.Disk.Read("systest"));
        m.Disk.Check();
    }

    private string Upload(BiosMachine m, string hex)
    {
        string text = m.UploadHex("t", hex);
        log.WriteLine(text);
        return text;
    }

    [Fact]
    public void RecordsUpTo128BytesAreAccepted()
    {
        var m = new BiosMachine();
        byte[] data = Enumerable.Range(0, 128).Select(i => (byte)i).ToArray();
        Assert.Equal("..\n", Upload(m, Record(0x0B00, 0, data) + Record(0x0B80, 0, data) + Record(0, 1)));
        Assert.Equal(data.Concat(data).ToArray(), m.Disk.Read("t"));
    }

    [Fact]
    public void LowerCaseHexAndOtherRecordTypesAreFine()
    {
        var m = new BiosMachine();
        string hex = Record(0x0B00, 0, 1, 2, 3).ToLowerInvariant() + Record(0, 3, 0, 0, 0x0B, 0) + Record(0, 1);
        Assert.Equal(".\n", Upload(m, hex));
        Assert.Equal(new byte[] { 1, 2, 3 }, m.Disk.Read("t"));
    }

    [Theory]
    [InlineData("checksum")]
    [InlineData("long record")]
    [InlineData("gap")]
    [InlineData("wrong start")]
    [InlineData("bad digit")]
    public void BadRecordsOfEachKindAbandonTheUpload(string fault)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("keep.txt", new byte[700], false);
        long free = m.Disk.FreeBytes;
        m.Boot();
        byte[] data = new byte[16];
        string good = Record(0x0B00, 0, data);
        string bad = fault switch
        {
            "checksum" => Record(0x0B10, 0, data).Replace("\r", "").Insert(43, "0").Remove(44, 1).Replace("\n", "") + "\r\n",
            "long record" => Record(0x0B10, 0, new byte[129]),
            "gap" => Record(0x0B20, 0, data),
            "wrong start" => "",
            "bad digit" => Record(0x0B10, 0, data).Replace(":10", ":1G"),
            _ => throw new ArgumentException(fault),
        };
        if (fault == "checksum")
        {
            // flip one data digit so the checksum no longer matches
            string r = Record(0x0B10, 0, data);
            bad = r.Substring(0, 9) + "1" + r.Substring(10);
        }
        string hex = fault == "wrong start" ? Record(0x0C00, 0, data) + Record(0, 1)
                                            : good + bad + Record(0x0B10, 0, data) + Record(0, 1);
        string text = Upload(m, hex);
        Assert.EndsWith("bad hex\n", text);
        Assert.Equal(new[] { "keep.txt" }, m.Disk.Files().Select(f => f.Name));
        Assert.Equal(free, m.Disk.FreeBytes);
        m.Disk.Check();
        // the rest of the upload was discarded, the shell still works
        Assert.Equal($"memory 54526 bytes free\ndisk {free} bytes free\n", m.Command("mem"));
    }

    [Fact]
    public void CtrlCAbandonsTheUpload()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("hex T\r");
        m.WaitFor("send hex:\n");
        m.Type(Record(0x0B00, 0, new byte[16]));
        m.WaitFor(".");
        m.Type("\x03");
        Assert.Equal("\n/ $ ", m.WaitFor("$ ").Replace("\n\n", "\n"));
        Assert.Empty(m.Disk.Files());
    }
}
