using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>File system limits and failures, through SYSTEST FILL (AppendStream) and the shell.</summary>
public class FileSystemTests
{
    private readonly ITestOutputHelper log;

    public FileSystemTests(ITestOutputHelper log) { this.log = log; }

    private static int SysTestSectors => (Builds.Applet("SysCallTest/SysTest.asm").Size + 255) / 256;

    private static BiosMachine WithSysTest(Action<BiosDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BiosMachine m, string line)
    {
        string text = m.Command(line, 4_000_000_000);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    [Fact]
    public void DiskFullLeavesTheEepromAsItWas()
    {
        // leave 10 free sectors, then try to save 12
        var m = WithSysTest(d =>
        {
            int used = SysTestSectors;
            d.Write("BIG1.DAT", new byte[120 * 256], false);
            d.Write("BIG2.DAT", new byte[(253 - used - 120 - 10) * 256], false);
        });
        byte[] before = (byte[])m.Sbc.Eeprom.Data.Clone();
        string text = Run(m, "SYSTEST FILL NEW.DAT 12");
        Assert.Equal(" BAD 60\nW0\nEEPROM FULL\n", text);       // SYSTEST reports the failed AppendStream
        // only data sectors that were free may have been written: FAT, directory and files unchanged
        Assert.Equal(before.AsSpan(0, 768).ToArray(), m.Sbc.Eeprom.Data.AsSpan(0, 768).ToArray());
        Assert.Equal(10 * 256, m.Disk.FreeBytes);
        m.Disk.Check();
        // exactly the free space fits
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL NEW.DAT 10"));
        Assert.Equal(0, m.Disk.FreeBytes);
        m.Disk.Check();
        Assert.Equal("0 BYTES FREE\n", Run(m, "DIR").Split('\n')[^2] + "\n");
    }

    [Fact]
    public void ReplacingAFileNeedsRoomForBothCopies()
    {
        var m = WithSysTest(d =>
        {
            d.Write("OLD.DAT", Encoding.ASCII.GetBytes(new string('x', 40 * 256)), false);
            int pad = 253 - SysTestSectors - 40 - 30;
            d.Write("PAD1.DAT", new byte[100 * 256], false);
            d.Write("PAD2.DAT", new byte[(pad - 100) * 256], false);
        });
        // 30 sectors free: replacing OLD.DAT (40) with 35 sectors fails and keeps the old file
        Assert.Equal(" BAD 60\nW0\nEEPROM FULL\n", Run(m, "SYSTEST FILL OLD.DAT 35"));
        Assert.Equal(40 * 256, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((byte)'x', m.Disk.Read("OLD.DAT")[0]);
        m.Disk.Check();
        // 25 sectors fit; afterwards the old 40 are free again
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL OLD.DAT 25"));
        Assert.Equal(25 * 256, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((30 + 40 - 25) * 256, m.Disk.FreeBytes);
        m.Disk.Check();
    }

    [Fact]
    public void DirectoryHolds32Files()
    {
        var m = WithSysTest(d =>
        {
            for (int i = 1; i < 32; i++) d.Write($"F{i}.TXT", new byte[] { (byte)i }, false);
        });
        Assert.Equal(" BAD 5F\nDIRECTORY FULL\n", Run(m, "SYSTEST FILL F99.TXT 1"));   // StartSave fails
        Assert.Equal(32, m.Disk.Files().Count);
        // replacing an existing file still works when the directory is full
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL F7.TXT 2"));
        Assert.Equal(512, m.Disk.Read("F7.TXT").Length);
        // after a delete there is room again
        Assert.Equal("", Run(m, "DEL F3.TXT"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL F99.TXT 1"));
        Assert.Equal(32, m.Disk.Files().Count);
        m.Disk.Check();
    }

    [Fact]
    public void OtherFileCallsDuringASaveDoNotDisturbIt()
    {
        var m = WithSysTest(d =>
        {
            d.Write("A.TXT", new byte[300], false);
            for (int i = 0; i < 29; i++) d.Write($"P{i}.TXT", new byte[1], false);    // 31 files: MIX.DAT is the last entry
        });
        string text = Run(m, "SYSTEST XSAVE");
        Assert.EndsWith("X1\n", text);
        Assert.Equal(1200, m.Disk.Read("MIX.DAT").Length);
        Assert.Equal(300, m.Disk.Read("A.TXT").Length);
        Assert.Equal(32, m.Disk.Files().Count);
        m.Disk.Check();
    }

    [Fact]
    public void FileCallsWorkAfterDrivingPortBPins()
    {
        var m = WithSysTest(d => d.Write("A.TXT", new byte[300], false));
        Assert.Equal("G OK\n", Run(m, "SYSTEST GPIO"));
        Assert.Equal(0x04, m.Sbc.Via.B.Output & 0x07);                // pin 10 high, SCL/SDA output bits 0
        Assert.Contains("A.TXT", Run(m, "DIR"));
    }

    [Fact]
    public void NamesAreCaseInsensitive()
    {
        var m = WithSysTest(d => d.Write("NOTE.TXT", new byte[3], false));
        Assert.Equal("", Run(m, "del note.txt"));                  // the shell upper-cases anyway
        Assert.Empty(m.Disk.Files().Where(f => f.Name == "NOTE.TXT"));
    }

    [Fact]
    public void ManySavesAndDeletesKeepTheDiskConsistent()
    {
        var m = WithSysTest();
        var random = new Random(1);
        var present = new HashSet<string>();
        for (int i = 0; i < 40; i++)
        {
            string name = $"R{random.Next(8)}.DAT";
            if (present.Contains(name) && random.Next(3) == 0)
            {
                Assert.Equal("", Run(m, "DEL " + name));
                present.Remove(name);
            }
            else
            {
                int sectors = random.Next(0, 20);              // 8 files and a replacement always fit
                Assert.Equal("W1\n", Run(m, $"SYSTEST FILL {name} {sectors}"));
                present.Add(name);
                Assert.Equal(sectors * 256, m.Disk.Read(name).Length);
            }
            m.Disk.Check();
        }
        Assert.Equal(present.OrderBy(n => n), m.Disk.Files().Where(f => f.Name.StartsWith("R")).Select(f => f.Name).OrderBy(n => n));
    }

    [Fact]
    public void AnEepromThatStopsAnsweringIsAnErrorNotAHang()
    {
        var m = WithSysTest();
        m.Sbc.Eeprom.WriteCycleCycles = long.MaxValue / 4;           // the first write never finishes
        string text = Run(m, "SYSTEST FILL X.DAT 2");
        Assert.Equal(" BAD 60\nW0\nEEPROM ERROR\n", text);
        Assert.Equal("EEPROM ERROR\n", Run(m, "DIR"));
    }

    [Theory]
    [InlineData(32, "MEMORY 29950 BYTES FREE")]
    [InlineData(48, "MEMORY 46334 BYTES FREE")]
    [InlineData(56, "MEMORY 54526 BYTES FREE")]
    public void RamSizeIsProbed(int kilobytes, string expected)
    {
        var m = new BiosMachine(ramKilobytes: kilobytes);
        Assert.Contains(expected, m.Output);
    }

    [Fact]
    public void AProgramTooBigForRamIsRefused()
    {
        var m = new BiosMachine(ramKilobytes: 32, boot: false);
        m.Disk.Write("HUGE.COM", new byte[0x7600], true);              // 0x0B00 + 0x7600 > 0x8000
        m.Boot();
        Assert.Equal("OUT OF MEMORY\n", Run(m, "HUGE"));
        Assert.Contains("MEMORY 29950 BYTES FREE", Run(m, "MEM"));
    }
}
