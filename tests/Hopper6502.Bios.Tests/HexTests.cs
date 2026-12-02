using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

public class HexTests
{
    private readonly ITestOutputHelper log;

    public HexTests(ITestOutputHelper log) { this.log = log; }

    private static string SysTestHex => Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();

    [Fact]
    public void UploadSavesTheImageAndItRuns()
    {
        var m = new BiosMachine();
        var applet = Builds.Applet("SysCallTest/SysTest.asm");
        string text = m.UploadHex("SYSTEST", applet.ToIntelHex());
        int records = (applet.Size + 15) / 16;
        Assert.Equal(new string('.', records) + "\n", text);
        var file = m.Disk.Files().Single();
        Assert.Equal("SYSTEST.COM", file.Name);
        Assert.True(file.Executable);
        Assert.Equal(applet.Image, m.Disk.Read("SYSTEST.COM"));
        m.Disk.Check();
        Assert.Equal("01 [SYSTEST]0\n", m.Command("SYSTEST"));
    }

    [Fact]
    public void UploadWithFlowControlAtTenTimesTheLineSpeed()
    {
        // bytes arrive every 139 cycles instead of 1389: the 256-byte buffer would overflow
        // during EEPROM writes without XOFF
        var m = new BiosMachine();
        m.Sbc.Acia.CyclesPerByte = 139;
        var applet = Builds.Applet("SysCallTest/SysTest.asm");
        string text = m.UploadHex("SYSTEST", applet.ToIntelHex());
        int xoff = m.XoffCount, xon = m.XonCount;
        log.WriteLine($"XOFF sent {xoff} times, XON {xon} times");
        Assert.DoesNotContain("BAD", text);
        Assert.Equal(applet.Image, m.Disk.Read("SYSTEST.COM"));
        Assert.True(xoff > 0);
        Assert.Equal(xoff, xon);
        Assert.False(m.Sbc.Acia.StoppedByXoff);
    }

    [Fact]
    public void OverwriteAsksFirst()
    {
        var m = new BiosMachine();
        m.UploadHex("SYSTEST", Record(0x0B00, 0, 1, 2, 3) + Record(0, 1));
        m.Mark();
        m.Type("HEX SYSTEST\r");
        Assert.Contains("OVERWRITE (Y/N)? ", m.WaitFor("? "));
        m.Type("N");
        Assert.Equal("N\n> ", m.WaitFor("> "));
        m.Mark();
        m.Type("HEX SYSTEST.COM\r");
        m.WaitFor("? ");
        m.Type("Y");
        m.WaitFor("SEND HEX:\n");
        m.Type(SysTestHex);
        m.WaitFor("> ", 2_000_000_000);
        Assert.Single(m.Disk.Files());
        Assert.Equal(Builds.Applet("SysCallTest/SysTest.asm").Image, m.Disk.Read("SYSTEST.COM"));
        m.Disk.Check();
    }

    private static string Record(int address, int type, params byte[] data)
    {
        var sb = new StringBuilder();
        int sum = data.Length + (address >> 8) + (address & 0xFF) + type;
        sb.Append(':').Append(data.Length.ToString("X2")).Append(address.ToString("X4")).Append(type.ToString("X2"));
        foreach (byte b in data) { sb.Append(b.ToString("X2")); sum += b; }
        sb.Append(((-sum) & 0xFF).ToString("X2")).Append("\r\n");
        return sb.ToString();
    }

    private string Upload(BiosMachine m, string hex)
    {
        string text = m.UploadHex("T", hex);
        log.WriteLine(text);
        return text;
    }

    [Fact]
    public void RecordsUpTo128BytesAreAccepted()
    {
        var m = new BiosMachine();
        byte[] data = Enumerable.Range(0, 128).Select(i => (byte)i).ToArray();
        Assert.Equal("..\n", Upload(m, Record(0x0B00, 0, data) + Record(0x0B80, 0, data) + Record(0, 1)));
        Assert.Equal(data.Concat(data).ToArray(), m.Disk.Read("T.COM"));
    }

    [Fact]
    public void LowerCaseHexAndOtherRecordTypesAreFine()
    {
        var m = new BiosMachine();
        string hex = Record(0x0B00, 0, 1, 2, 3).ToLowerInvariant() + Record(0, 3, 0, 0, 0x0B, 0) + Record(0, 1);
        Assert.Equal(".\n", Upload(m, hex));
        Assert.Equal(new byte[] { 1, 2, 3 }, m.Disk.Read("T.COM"));
    }

    [Theory]
    [InlineData("checksum")]
    [InlineData("long record")]
    [InlineData("gap")]
    [InlineData("wrong start")]
    [InlineData("bad digit")]
    public void BadRecordsAbandonTheUpload(string fault)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("KEEP.TXT", new byte[700], false);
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
        Assert.EndsWith("BAD HEX\n", text);
        Assert.Equal(new[] { "KEEP.TXT" }, m.Disk.Files().Select(f => f.Name));
        Assert.Equal(64768 - 3 * 256, m.Disk.FreeBytes);
        m.Disk.Check();
        // the rest of the upload was discarded, the shell still works
        Assert.Equal("MEMORY 54526 BYTES FREE\nEEPROM 63999 BYTES FREE\n".Replace("63999", (64768 - 768).ToString()), m.Command("MEM"));
    }

    [Fact]
    public void CtrlCAbandonsTheUpload()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("HEX T\r");
        m.WaitFor("SEND HEX:\n");
        m.Type(Record(0x0B00, 0, new byte[16]));
        m.WaitFor(".");
        m.Type("\x03");
        Assert.Equal("\n> ", m.WaitFor("> ").Replace("\n\n", "\n"));
        Assert.Empty(m.Disk.Files());
    }

    [Fact]
    public void UploadThatFillsTheEepromIsDiscarded()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("PAD1.DAT", new byte[120 * 256], false);
        m.Disk.Write("PAD2.DAT", new byte[120 * 256], false);
        m.Disk.Write("PAD3.DAT", new byte[(253 - 240 - 2) * 256], false);   // 2 sectors free
        m.Boot();
        var applet = Builds.Applet("SysCallTest/SysTest.asm");    // needs 14 sectors
        string text = m.UploadHex("SYSTEST", applet.ToIntelHex());
        Assert.EndsWith("\nEEPROM FULL\n", text);
        Assert.DoesNotContain("FILE NOT FOUND", text);                    // no record reached the shell
        Assert.Equal(2 * 256, m.Disk.FreeBytes);
        m.Disk.Check();
        Assert.Equal("MEMORY 54526 BYTES FREE\nEEPROM 512 BYTES FREE\n", m.Command("MEM"));
    }

    [Fact]
    public void HexNeedsAName()
    {
        var m = new BiosMachine();
        Assert.Equal("FILENAME EXPECTED\n", m.Command("HEX"));
        Assert.Equal("FILENAME TOO LONG\n", m.Command("HEX ABCDEFGHIJ"));
    }
}
