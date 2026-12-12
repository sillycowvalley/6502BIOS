using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>The CompactFlash file system: limits, failures and recovery, through SYSTEST and the shell.</summary>
public class FileSystemTests
{
    private readonly ITestOutputHelper log;

    public FileSystemTests(ITestOutputHelper log) { this.log = log; }

    private static int SysTestSectors => (Builds.Applet("SysCallTest/SysTest.asm").Size + 511) / 512;

    private static BiosMachine WithSysTest(Action<CfDisk>? setup = null, int cardSectors = 65536)
    {
        var m = new BiosMachine(boot: false, cardSectors: cardSectors);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line)
    {
        string text = m.Command(line, 4_000_000_000);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    [InlineData(150)]
    public void SavesOfWholeAndHalfSectorsReadBack(int pieces)
    {
        // SYSTEST FILL saves n pieces of 256 bytes: odd counts end in the first half of a sector
        var m = WithSysTest();
        Assert.Equal("W1\n", Run(m, $"SYSTEST FILL F.DAT {pieces}"));
        byte[] data = m.Disk.Read("F.DAT");
        Assert.Equal(pieces * 256, data.Length);
        m.Disk.Check();
        if (pieces > 0)
        {
            int sum = data.Sum(b => b) & 0xFFFF;
            Assert.Equal($"{data.Length:X8} {data.Length:X4} {sum:X4} L OK\n", Run(m, "SYSTEST LOAD F.DAT"));
        }
    }

    [Fact]
    public void DiskFullLeavesTheFilesAsTheyWereAndTheSpaceIsRecovered()
    {
        // a 400-sector card: leave 10 free sectors, then try to save 12 (24 pieces)
        var m = WithSysTest(d =>
        {
            int free = d.Volume - CfDisk.FirstData - SysTestSectors;
            d.Write("BIG1.DAT", new byte[(free - 10) * 512], false);
        }, cardSectors: 400);
        var filesBefore = m.Disk.Files();
        string text = Run(m, "SYSTEST FILL NEW.DAT 24");
        Assert.Equal(" BAD 60\nW0\nDISK FULL\n", text);
        Assert.Equal(filesBefore, m.Disk.Files());
        // the failed save's sectors come back at the next file call
        Assert.Contains($"{10 * 512} BYTES FREE", Run(m, "DIR"));
        Assert.Equal(10 * 512, m.Disk.FreeBytes);
        m.Disk.Check();
        // exactly the free space fits
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL NEW.DAT 20"));
        Assert.Equal(0, m.Disk.FreeBytes);
        m.Disk.Check();
        Assert.EndsWith("\n0 BYTES FREE\n", "\n" + Run(m, "DIR"));
    }

    [Fact]
    public void ReplacingAFileNeedsRoomForBothCopies()
    {
        var m = WithSysTest(d =>
        {
            d.Write("OLD.DAT", Encoding.ASCII.GetBytes(new string('x', 40 * 512)), false);
            int free = d.Volume - CfDisk.FirstData - SysTestSectors - 40;
            d.Write("PAD.DAT", new byte[(free - 30) * 512], false);
        }, cardSectors: 600);
        // 30 sectors free: replacing OLD.DAT (40) with 35 sectors fails and keeps the old file
        Assert.Equal(" BAD 60\nW0\nDISK FULL\n", Run(m, "SYSTEST FILL OLD.DAT 70"));
        Assert.Equal(40 * 512, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((byte)'x', m.Disk.Read("OLD.DAT")[0]);
        Run(m, "DIR");
        m.Disk.Check();
        // 25 sectors fit; afterwards the old 40 are free again
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL OLD.DAT 50"));
        Assert.Equal(25 * 512, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((30 + 40 - 25) * 512, m.Disk.FreeBytes);
        m.Disk.Check();
    }

    [Fact]
    public void DirectoryHolds1024Entries()
    {
        // /BIN, SYSTEST.COM and 1022 more files fill the 1024 entries
        var m = WithSysTest(d =>
        {
            for (int i = 1; i <= 1022; i++) d.Write($"F{i}.TXT", new byte[] { (byte)i }, false);
        });
        Assert.Equal(1024, m.Disk.DirEnd);
        Assert.Equal(" BAD 5F\nDIRECTORY FULL\n", Run(m, "SYSTEST FILL F9999.TXT 1"));
        Assert.Equal(1023, m.Disk.Files().Count);
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL F200.TXT 3"));       // replacing still works
        Assert.Equal(768, m.Disk.Read("F200.TXT").Length);
        Assert.Equal("", Run(m, "DEL F3.TXT"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL F9999.TXT 1"));     // the freed entry
        Assert.Equal(1023, m.Disk.Files().Count);
        Assert.Equal(4, m.Disk.Files().Single(f => f.Name == "F9999.TXT").Entry);   // F3.TXT's entry
        m.Disk.Check();
    }

    [Fact]
    public void OtherFileCallsDuringASaveDoNotDisturbIt()
    {
        var m = WithSysTest(d =>
        {
            d.Write("A.TXT", new byte[300], false);
            for (int i = 0; i < 20; i++) d.Write($"P{i}.TXT", new byte[1], false);
        });
        string text = Run(m, "SYSTEST XSAVE");
        Assert.EndsWith("X1\n", text);
        Assert.Equal(1200, m.Disk.Read("MIX.DAT").Length);
        Assert.Equal(300, m.Disk.Read("A.TXT").Length);
        m.Disk.Check();
    }

    [Fact]
    public void ASaveCutOffByAPowerFailureIsFreedAtTheNextFileCall()
    {
        var m = WithSysTest();
        // a save that wrote three linked sectors and the header record, then lost power
        var d = m.Disk;
        d.SetTable(5000, 5001);
        d.SetTable(5001, 5002);
        d.SetTable(5002, CfDisk.EndOfChain);
        d.Pending = 5000;
        Assert.Equal(3, d.Volume - CfDisk.FirstData - SysTestSectors - d.FreeSectors);
        m.Boot();                                                   // MEM at boot is the first file call
        Assert.Equal(0, m.Disk.Pending);
        m.Disk.Check();
    }

    [Fact]
    public void AnAbandonedUploadLeavesNothingBehind()
    {
        var m = new BiosMachine();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        m.Mark();
        m.Type("HEX SYSTEST\r");
        m.WaitFor("SEND HEX:\n");
        m.Type(hex[..(hex.Length / 2)]);
        m.Run(14_000_000);
        m.Type("\x03");
        m.WaitFor("> ", 400_000_000);
        Run(m, "DIR");
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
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
                int pieces = random.Next(0, 256);
                Assert.Equal("W1\n", Run(m, $"SYSTEST FILL {name} {pieces}"));
                present.Add(name);
                Assert.Equal(pieces * 256, m.Disk.Read(name).Length);
            }
            m.Disk.Check();
        }
        Assert.Equal(present.OrderBy(n => n), m.Disk.Files().Where(f => f.Name.StartsWith("R")).Select(f => f.Name).OrderBy(n => n));
    }

    [Fact]
    public void ACardThatStaysBusyIsAnErrorNotAHang()
    {
        var m = WithSysTest();
        m.Sbc.Card.BusyCyclesPerSector = long.MaxValue / 4;
        string text = Run(m, "SYSTEST FILL X.DAT 4");
        Assert.Contains("DISK ERROR", text);
    }

    [Fact]
    public void NamesAreCaseInsensitive()
    {
        var m = WithSysTest(d => d.Write("NOTE.TXT", new byte[3], false));
        Assert.Equal("", Run(m, "del note.txt"));
        Assert.DoesNotContain(m.Disk.Files(), f => f.Name == "NOTE.TXT");
    }

    [Fact]
    public void FileCallsWorkAfterDrivingPortBPins()
    {
        var m = WithSysTest(d => d.Write("A.TXT", new byte[300], false));
        Assert.Equal("G OK\n", Run(m, "SYSTEST GPIO"));
        Assert.Equal(0x04, m.Sbc.Via.B.Output & 0x07);                // pin 10 high, SCL/SDA output bits 0
        Assert.Contains("A.TXT", Run(m, "DIR"));
    }
}
