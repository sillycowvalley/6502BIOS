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
        m.Disk.Write("systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line)
    {
        string text = m.Command(line, 4_000_000_000);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    [Fact]
    public void LoadWhileSaving()
    {
        // a FileLoad (src, 1300 bytes: three sectors, its chain read through the table) between two
        // pieces of a save (out: 300 bytes, then 700): the save goes on, and both are whole
        var src = Enumerable.Range(0, 1300).Select(i => (byte)(i * 7 + 3)).ToArray();
        var m = new BiosMachine(boot: false);
        m.Disk.Write("saveload", Builds.Plain("tests/TestData/Applets/SaveLoad/saveload.asm").Image, true);
        m.Disk.Write("src", src, false);
        m.Boot();
        Assert.Equal("ok\n", Run(m, "saveload"));
        Assert.Equal(Enumerable.Range(0, 1000).Select(i => (byte)(i % 251)).ToArray(), m.Disk.Read("out"));
        Assert.Equal(src, Enumerable.Range(0, src.Length).Select(i => m.Sbc.PeekRam((ushort)(0x5000 + i))).ToArray());
        m.Disk.Check();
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
        Assert.Equal("W1\n", Run(m, $"systest FILL F.DAT {pieces}"));
        byte[] data = m.Disk.Read("F.DAT");
        Assert.Equal(pieces * 256, data.Length);
        m.Disk.Check();
        if (pieces > 0)
        {
            int sum = data.Sum(b => b) & 0xFFFF;
            Assert.Equal($"{data.Length:X8} {data.Length:X4} {sum:X4} L OK\n", Run(m, "systest LOAD F.DAT"));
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
        string text = Run(m, "systest FILL NEW.DAT 24");
        Assert.Equal(" BAD 60\nW0\ndisk full\n", text);
        Assert.Equal(filesBefore, m.Disk.Files());
        // the failed save's sectors come back at the next file call
        Assert.Contains($"disk {10 * 512} bytes free", Run(m, "mem"));
        Assert.Equal(10 * 512, m.Disk.FreeBytes);
        m.Disk.Check();
        // exactly the free space fits
        Assert.Equal("W1\n", Run(m, "systest FILL NEW.DAT 20"));
        Assert.Equal(0, m.Disk.FreeBytes);
        m.Disk.Check();
        Assert.EndsWith("\ndisk 0 bytes free\n", "\n" + Run(m, "mem"));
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
        Assert.Equal(" BAD 60\nW0\ndisk full\n", Run(m, "systest FILL OLD.DAT 70"));
        Assert.Equal(40 * 512, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((byte)'x', m.Disk.Read("OLD.DAT")[0]);
        Run(m, "mem");                                              // a file call frees the failed save
        m.Disk.Check();
        // 25 sectors fit; afterwards the old 40 are free again
        Assert.Equal("W1\n", Run(m, "systest FILL OLD.DAT 50"));
        Assert.Equal(25 * 512, m.Disk.Read("OLD.DAT").Length);
        Assert.Equal((30 + 40 - 25) * 512, m.Disk.FreeBytes);
        m.Disk.Check();
    }

    [Fact]
    public void DirectoryHolds1024Entries()
    {
        // /bin, systest, /bin/rm and 1021 more files fill the 1024 entries
        var m = WithSysTest(d =>
        {
            d.Write("bin/rm", Builds.Applet("Commands/rm.asm").Image, true);
            for (int i = 1; i <= 1021; i++) d.Write($"F{i}.TXT", new byte[] { (byte)i }, false);
        });
        Assert.Equal(1024, m.Disk.DirEnd);
        Assert.Equal(" BAD 5F\ndirectory full\n", Run(m, "systest FILL F9999.TXT 1"));
        Assert.Equal(1022, m.Disk.Files().Count);
        Assert.Equal("W1\n", Run(m, "systest FILL F200.TXT 3"));       // replacing still works
        Assert.Equal(768, m.Disk.Read("F200.TXT").Length);
        Assert.Equal("", Run(m, "rm F3.TXT"));
        Assert.Equal("W1\n", Run(m, "systest FILL F9999.TXT 1"));     // the freed entry
        Assert.Equal(1022, m.Disk.Files().Count);
        Assert.Equal(5, m.Disk.Files().Single(f => f.Name == "F9999.TXT").Entry);   // F3.TXT's entry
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
        string text = Run(m, "systest XSAVE");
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

    [Theory]
    [InlineData(0, 3)]          // pieces of 256 bytes: the old file (0: none), the new one
    [InlineData(0, 4)]
    [InlineData(5, 3)]
    [InlineData(3, 8)]
    [InlineData(5, 0)]
    public void APowerCutAtAnyWriteOfASaveLeavesTheOldFileOrTheNewOne(int oldPieces, int newPieces)
    {
        byte[] old = Enumerable.Repeat((byte)'x', oldPieces * 256).ToArray();
        var m = WithSysTest(d => { if (oldPieces > 0) d.Write("F.DAT", old, false); }, cardSectors: 1000);

        // the card as it is before the save and after each sector the save writes
        var card = m.Sbc.Card;
        var cuts = new List<byte[]> { (byte[])card.Image.Clone() };
        int written = card.SectorsWritten;
        m.Mark();
        m.Type($"systest FILL F.DAT {newPieces}\r");
        for (int i = 0; i < 20_000 && !m.Output.EndsWith("W1\n/ $ "); i++)
        {
            m.Run(1000);                                            // a sector takes longer than this to write
            if (card.SectorsWritten == written) continue;
            Assert.Equal(++written, card.SectorsWritten);
            cuts.Add((byte[])card.Image.Clone());
        }
        Assert.EndsWith("W1\n/ $ ", m.Output);
        byte[] saved = m.Disk.Read("F.DAT");
        Assert.Equal(newPieces * 256, saved.Length);

        bool isSaved = false;
        for (int i = 0; i < cuts.Count; i++)
        {
            var after = new BiosMachine(boot: false, cardSectors: 1000);
            after.Sbc.Card.Load(cuts[i]);
            after.Boot();                                           // mem at boot is the first file call
            Assert.Equal(0, after.Disk.Pending);
            after.Disk.Check(lostSectors: oldPieces > 0);
            var file = after.Disk.Files().SingleOrDefault(f => f.Name == "F.DAT");
            byte[]? now = file == null ? null : after.Disk.Read("F.DAT");
            bool isNew = now != null && now.SequenceEqual(saved);
            log.WriteLine($"cut after write {i}: {(isNew ? "new" : "old")}, {after.Disk.HeaderFree} free");
            if (!isNew)
            {
                Assert.False(isSaved, $"cut after write {i}: the new file was there, and is gone");
                if (oldPieces == 0) Assert.Null(now); else Assert.Equal(old, now);
            }
            isSaved = isNew;
        }
        Assert.True(isSaved);
    }

    [Fact]
    public void AnAbandonedUploadLeavesNothingBehind()
    {
        var m = new BiosMachine();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        m.Mark();
        m.Type("hex systest\r");
        m.WaitFor("send hex:\n");
        m.Type(hex[..(hex.Length / 2)]);
        m.Run(14_000_000);
        m.Type("\x03");
        m.WaitFor("$ ", 400_000_000);
        Run(m, "mem");                                              // a file call frees what it took
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }

    [Fact]
    public void ManySavesAndDeletesKeepTheDiskConsistent()
    {
        var m = WithSysTest(d => d.Write("bin/rm", Builds.Applet("Commands/rm.asm").Image, true));
        var random = new Random(1);
        var present = new HashSet<string>();
        for (int i = 0; i < 40; i++)
        {
            string name = $"R{random.Next(8)}.DAT";
            if (present.Contains(name) && random.Next(3) == 0)
            {
                Assert.Equal("", Run(m, "rm " + name));
                present.Remove(name);
            }
            else
            {
                int pieces = random.Next(0, 256);
                Assert.Equal("W1\n", Run(m, $"systest FILL {name} {pieces}"));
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
        string text = Run(m, "systest FILL X.DAT 4");
        Assert.Contains("disk error", text);
    }

    [Fact]
    public void NamesAreCaseSensitive()
    {
        var m = WithSysTest(d =>
        {
            d.Write("bin/rm", Builds.Applet("Commands/rm.asm").Image, true);
            d.Write("NOTE.TXT", new byte[3], false);
            d.Write("note.txt", new byte[5], false);
        });
        Assert.Equal("", Run(m, "rm note.txt"));
        Assert.Equal(new[] { "NOTE.TXT" }, m.Disk.Files().Where(f => f.Name.ToLowerInvariant() == "note.txt").Select(f => f.Name));
        Assert.Equal("Note.txt: file not found\n", Run(m, "rm Note.txt"));
    }

    [Fact]
    public void FileCallsWorkAfterDrivingPortBPins()
    {
        var m = WithSysTest(d => d.Write("A.TXT", new byte[300], false));
        Assert.Equal("G OK\n", Run(m, "systest GPIO"));
        Assert.Equal(0x04, m.Sbc.Via.B.Output & 0x07);                // pin 10 high, SCL/SDA output bits 0
        Assert.StartsWith("0000012C 012C", Run(m, "systest LOAD A.TXT"));   // 300 bytes
    }
}
