using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>
/// Folders on the v2 board (Docs/FileSystem.md): paths in every file call, the current folder
/// (CD, DirChange, DirName), FileEntry, FileRename, deleting folders, and programs found in /BIN.
/// SYSTEST's D commands call the folder system calls.
/// </summary>
public class FolderTestsV2
{
    private readonly ITestOutputHelper log;

    public FolderTestsV2(ITestOutputHelper log) { this.log = log; }

    private static BiosMachineV2 WithSysTest(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("BIN/SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line, long maxCycles = 2_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    [Fact]
    public void FormatMakesTheBinFolder()
    {
        var m = new BiosMachineV2();
        Assert.Equal(new[] { "/BIN" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Empty(m.Disk.AllFiles());
        m.Disk.Check();
    }

    [Fact]
    public void ProgramsInBinRunFromAnyFolder()
    {
        var m = WithSysTest();
        Assert.Equal("01 [SYSTEST]0\n", Run(m, "SYSTEST"));                  // found in /BIN
        Assert.Equal("1\n", Run(m, "SYSTEST DMK WORK"));
        Assert.Equal("", Run(m, "CD WORK"));
        Assert.Equal("/WORK 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("01 [SYSTEST]0\n", Run(m, "SYSTEST"));                  // still found in /BIN
        Assert.Equal("01 [/BIN/SYSTEST]0\n", Run(m, "/BIN/SYSTEST"));        // a path is run as written
        Assert.Equal("FILE NOT FOUND\n", Run(m, "BIN/SYSTEST"));             // not in /WORK/BIN
        Assert.Equal("FILE NOT FOUND\n", Run(m, "NOSUCH"));
    }

    [Fact]
    public void ACommandInTheCurrentFolderComesBeforeBin()
    {
        // /BIN/X.COM is SYSTEST (it prints its arguments); /X.COM is a program that only returns
        var m = WithSysTest(d =>
        {
            d.Write("BIN/X.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
            d.Write("X.COM", new byte[] { 0x60 }, true);
            d.MakeFolder("W");
        });
        Assert.Equal("", Run(m, "X"));                                        // the root's
        Assert.Equal("", Run(m, "CD W"));
        Assert.Equal("01 [X]0\n", Run(m, "X"));                              // /BIN's
        m.Disk.Check();
    }

    [Fact]
    public void FilesInFoldersAreSavedLoadedAndListed()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "SYSTEST DMK DOCS"));
        Assert.Equal("1\n", Run(m, "SYSTEST DMK DOCS/OLD"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL DOCS/OLD/A.TXT 3"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL /DOCS/B.TXT 1"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL A.TXT 2"));                // the same name in the root
        var files = m.Disk.AllFiles().Select(f => (f.Path, f.Length)).ToList();
        Assert.Contains(("/DOCS/OLD/A.TXT", 768), files);
        Assert.Contains(("/DOCS/B.TXT", 256), files);
        Assert.Contains(("/A.TXT", 512), files);
        Assert.Equal(768, m.Disk.Read("DOCS/OLD/A.TXT").Length);
        m.Disk.Check();

        // FileEntry lists one folder: number, name, length, flags
        string list = Run(m, "SYSTEST DLS /DOCS");
        Assert.Matches(@"^[0-9A-F]{4} OLD 0 40\n[0-9A-F]{4} B.TXT 256 00\n1\n$", list);
        Assert.Equal("0\nFILE NOT FOUND\n", Run(m, "SYSTEST DLS /DOCS/OLD/A.TXT/X"));   // a file on the way
        // the loads go through paths too: FileSize and FileLoad of /DOCS/OLD/A.TXT
        Assert.StartsWith("00000300 0300", Run(m, "SYSTEST LOAD /DOCS/OLD/A.TXT"));
        Assert.Equal("", Run(m, "CD DOCS/OLD"));
        Assert.StartsWith("00000300 0300", Run(m, "SYSTEST LOAD A.TXT"));
        Assert.StartsWith("00000100 0100", Run(m, "SYSTEST LOAD ../B.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "SYSTEST LOAD /A.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "SYSTEST LOAD ../../A.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "SYSTEST LOAD ./.././../A.TXT"));
    }

    [Fact]
    public void CdAndDirName()
    {
        var m = WithSysTest();
        Assert.Equal("/ 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("1\n", Run(m, "SYSTEST DMK A"));
        Assert.Equal("1\n", Run(m, "SYSTEST DMK A/BCDEFGHIJKLMNO"));
        Assert.Equal("", Run(m, "CD A/BCDEFGHIJKLMNO"));
        Assert.Equal("/A/BCDEFGHIJKLMNO 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("/A/BCDEFGHIJKLMNO 1\n", Run(m, "SYSTEST DPW 18"));      // 17 characters: just fits, with its terminator
        Assert.Equal("? 0\nFILENAME TOO LONG\n", Run(m, "SYSTEST DPW 17"));
        Assert.Equal("", Run(m, "CD .."));
        Assert.Equal("/A 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("", Run(m, "CD"));                                       // alone: the root
        Assert.Equal("/ 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("? 0\nFILENAME TOO LONG\n", Run(m, "SYSTEST DPW 1"));
        Assert.Equal("", Run(m, "CD /A/BCDEFGHIJKLMNO/../.."));
        Assert.Equal("/ 1\n", Run(m, "SYSTEST DPW"));
        Assert.Equal("FILE NOT FOUND\n", Run(m, "CD NOWHERE"));
        Assert.Equal("FILE NOT FOUND\n", Run(m, "CD BIN/SYSTEST.COM"));      // a file, not a folder
        Assert.Equal("/ 1\n", Run(m, "SYSTEST DPW"));                         // unchanged
        Assert.Equal("FILENAME TOO LONG\n", Run(m, "CD ABCDEFGHIJKLMNOP"));
        Assert.Equal("", Run(m, "CD /BIN"));
        Assert.Equal("/BIN 1\n", Run(m, "SYSTEST DPW"));
    }

    [Fact]
    public void DeletingFolders()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "SYSTEST DMK D"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL D/F.TXT 1"));
        Assert.Equal("DIRECTORY NOT EMPTY\n", Run(m, "DEL D"));
        Assert.Equal("", Run(m, "CD D"));
        Assert.Equal("", Run(m, "DEL F.TXT"));
        Assert.Equal("DIRECTORY NOT EMPTY\n", Run(m, "DEL /D"));              // the current folder
        Assert.Equal("", Run(m, "CD /"));
        Assert.Equal("", Run(m, "DEL D"));
        Assert.DoesNotContain(m.Disk.Folders(), f => f.Name == "D");
        Assert.Equal("DIRECTORY NOT EMPTY\n", Run(m, "DEL BIN"));
        m.Disk.Check();
    }

    [Fact]
    public void AFolderIsNotOverwrittenOrMadeTwice()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "SYSTEST DMK D"));
        Assert.Equal(" BAD 5F\nIS A DIRECTORY\n", Run(m, "SYSTEST FILL D 1"));
        Assert.Equal("0\nIS A DIRECTORY\n", Run(m, "SYSTEST DMK D"));
        Assert.Equal("0\nFILE NOT FOUND\n", Run(m, "SYSTEST DMK NOWHERE/D"));
        Assert.Single(m.Disk.Folders(), f => f.Name == "D");
        m.Disk.Check();
    }

    [Fact]
    public void RenameAndMoveFiles()
    {
        var m = WithSysTest();
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL A.TXT 1"));
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL B.TXT 2"));
        Assert.Equal("1\n", Run(m, "SYSTEST DMK D"));
        Assert.Equal("1\n", Run(m, "SYSTEST DRN A.TXT C.TXT"));
        Assert.Equal("1\n", Run(m, "SYSTEST DRN C.TXT D/E.TXT"));
        Assert.Equal("0\nFILE EXISTS\n", Run(m, "SYSTEST DRN B.TXT D/E.TXT"));
        Assert.Equal("0\nFILE NOT FOUND\n", Run(m, "SYSTEST DRN A.TXT X.TXT"));
        Assert.Equal("0\nIS A DIRECTORY\n", Run(m, "SYSTEST DRN D E"));          // folders stay where they are, as in Ken's mv
        Assert.Equal("0\nFILE NOT FOUND\n", Run(m, "SYSTEST DRN B.TXT NOWHERE/B.TXT"));
        var files = m.Disk.AllFiles().Select(f => (f.Path, f.Length)).ToList();
        Assert.Contains(("/D/E.TXT", 256), files);
        Assert.Contains(("/B.TXT", 512), files);
        Assert.DoesNotContain(files, f => f.Path == "/A.TXT" || f.Path == "/C.TXT");
        m.Disk.Check();
    }

    [Fact]
    public void HexSavesIntoAFolder()
    {
        var m = WithSysTest();
        string hex = Builds.Applet("SysCallTest/SysTest.asm").ToIntelHex();
        string text = m.UploadHex("/BIN/COPY", hex);
        Assert.DoesNotContain("BAD", text);
        Assert.True(m.Disk.AllFiles().Single(f => f.Path == "/BIN/COPY.COM").Executable);
        Assert.Equal("01 [COPY]0\n", Run(m, "COPY"));
        m.Disk.Check();
    }

    [Fact]
    public void DirListsTheCurrentFolder()
    {
        var m = WithSysTest();
        Assert.Equal("", Run(m, "CD BIN"));
        string dir = Run(m, "DIR");
        Assert.StartsWith("SYSTEST.COM", dir);
        Assert.DoesNotContain("BIN/", dir);
    }

    [Fact]
    public void TheDirectoryEndKeepsScansShort()
    {
        var m = WithSysTest();
        Assert.Equal(2, m.Disk.DirEnd);                                       // /BIN and SYSTEST.COM
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL A.TXT 1"));
        Assert.Equal("1\n", Run(m, "SYSTEST DMK D"));
        Assert.Equal(4, m.Disk.DirEnd);
        Assert.Equal("", Run(m, "DEL A.TXT"));
        Assert.Equal(4, m.Disk.DirEnd);                                       // the end never moves back
        Assert.Equal("W1\n", Run(m, "SYSTEST FILL G.TXT 1"));
        Assert.Equal(2, m.Disk.AllFiles().Single(f => f.Name == "G.TXT").Entry);   // the freed entry first
        m.Disk.Check();
    }
}
