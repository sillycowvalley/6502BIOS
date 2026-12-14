using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Folders on the v2 board (Docs/FileSystem.md): paths in every file call, the current folder
/// (CD, DirChange, DirName), FileEntry, FileRename, deleting folders, and programs found in /BIN.
/// SYSTEST's D commands call the folder system calls.
/// </summary>
public class FolderTests
{
    private readonly ITestOutputHelper log;

    public FolderTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine WithSysTest(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.WithCommands();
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
        var m = new BiosMachine();
        Assert.Equal(new[] { "/bin" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Empty(m.Disk.AllFiles());
        m.Disk.Check();
    }

    [Fact]
    public void ProgramsInBinRunFromAnyFolder()
    {
        var m = WithSysTest();
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));                  // found in /bin
        Assert.Equal("1\n", Run(m, "systest DMK WORK"));
        Assert.Equal("", Run(m, "cd WORK"));
        Assert.Equal("/WORK 1\n", Run(m, "systest DPW"));
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));                  // still found in /bin
        Assert.Equal("01 [/bin/systest]0\n", Run(m, "/bin/systest"));        // a path is run as written
        Assert.Equal("file not found\n", Run(m, "bin/systest"));             // not in /WORK/bin
        Assert.Equal("file not found\n", Run(m, "NOSUCH"));
    }

    [Fact]
    public void ACommandInTheCurrentFolderComesBeforeBin()
    {
        // /bin/x is SYSTEST (it prints its arguments); /x is a program that only returns
        var m = WithSysTest(d =>
        {
            d.Write("bin/x", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
            d.Write("x", new byte[] { 0x60 }, true);
            d.MakeFolder("W");
        });
        Assert.Equal("", Run(m, "x"));                                        // the root's
        Assert.Equal("", Run(m, "cd W"));
        Assert.Equal("01 [x]0\n", Run(m, "x"));                              // /bin's
        m.Disk.Check();
    }

    [Fact]
    public void FilesInFoldersAreSavedLoadedAndListed()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "systest DMK DOCS"));
        Assert.Equal("1\n", Run(m, "systest DMK DOCS/OLD"));
        Assert.Equal("W1\n", Run(m, "systest FILL DOCS/OLD/A.TXT 3"));
        Assert.Equal("W1\n", Run(m, "systest FILL /DOCS/B.TXT 1"));
        Assert.Equal("W1\n", Run(m, "systest FILL A.TXT 2"));                // the same name in the root
        var files = m.Disk.AllFiles().Select(f => (f.Path, f.Length)).ToList();
        Assert.Contains(("/DOCS/OLD/A.TXT", 768), files);
        Assert.Contains(("/DOCS/B.TXT", 256), files);
        Assert.Contains(("/A.TXT", 512), files);
        Assert.Equal(768, m.Disk.Read("DOCS/OLD/A.TXT").Length);
        m.Disk.Check();

        // FileEntry lists one folder: number, name, length, flags
        string list = Run(m, "systest DLS /DOCS");
        Assert.Matches(@"^[0-9A-F]{4} OLD 0 40\n[0-9A-F]{4} B.TXT 256 00\n1\n$", list);
        Assert.Equal("0\nfile not found\n", Run(m, "systest DLS /DOCS/OLD/A.TXT/X"));   // a file on the way
        // the loads go through paths too: FileSize and FileLoad of /DOCS/OLD/A.TXT
        Assert.StartsWith("00000300 0300", Run(m, "systest LOAD /DOCS/OLD/A.TXT"));
        Assert.Equal("", Run(m, "cd DOCS/OLD"));
        Assert.StartsWith("00000300 0300", Run(m, "systest LOAD A.TXT"));
        Assert.StartsWith("00000100 0100", Run(m, "systest LOAD ../B.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "systest LOAD /A.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "systest LOAD ../../A.TXT"));
        Assert.StartsWith("00000200 0200", Run(m, "systest LOAD ./.././../A.TXT"));
    }

    [Fact]
    public void CdAndDirName()
    {
        var m = WithSysTest();
        Assert.Equal("/ 1\n", Run(m, "systest DPW"));
        Assert.Equal("1\n", Run(m, "systest DMK A"));
        Assert.Equal("1\n", Run(m, "systest DMK A/BCDEFGHIJKLMNO"));
        Assert.Equal("", Run(m, "cd A/BCDEFGHIJKLMNO"));
        Assert.Equal("/A/BCDEFGHIJKLMNO 1\n", Run(m, "systest DPW"));
        Assert.Equal("/A/BCDEFGHIJKLMNO 1\n", Run(m, "systest DPW 18"));      // 17 characters: just fits, with its terminator
        Assert.Equal("? 0\nfilename too long\n", Run(m, "systest DPW 17"));
        Assert.Equal("", Run(m, "cd .."));
        Assert.Equal("/A 1\n", Run(m, "systest DPW"));
        Assert.Equal("", Run(m, "cd"));                                       // alone: the root
        Assert.Equal("/ 1\n", Run(m, "systest DPW"));
        Assert.Equal("? 0\nfilename too long\n", Run(m, "systest DPW 1"));
        Assert.Equal("", Run(m, "cd /A/BCDEFGHIJKLMNO/../.."));
        Assert.Equal("/ 1\n", Run(m, "systest DPW"));
        Assert.Equal("file not found\n", Run(m, "cd NOWHERE"));
        Assert.Equal("file not found\n", Run(m, "cd bin/systest"));      // a file, not a folder
        Assert.Equal("/ 1\n", Run(m, "systest DPW"));                         // unchanged
        Assert.Equal("filename too long\n", Run(m, "cd ABCDEFGHIJKLMNOP"));
        Assert.Equal("", Run(m, "cd /bin"));
        Assert.Equal("/bin 1\n", Run(m, "systest DPW"));
    }

    [Fact]
    public void DeletingFolders()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "systest DMK D"));
        Assert.Equal("W1\n", Run(m, "systest FILL D/F.TXT 1"));
        Assert.Equal("D: directory not empty\n", Run(m, "rm D"));
        Assert.Equal("", Run(m, "cd D"));
        Assert.Equal("", Run(m, "rm F.TXT"));
        Assert.Equal("/D: directory not empty\n", Run(m, "rm /D"));              // the current folder
        Assert.Equal("", Run(m, "cd /"));
        Assert.Equal("", Run(m, "rm D"));
        Assert.DoesNotContain(m.Disk.Folders(), f => f.Name == "D");
        Assert.Equal("bin: directory not empty\n", Run(m, "rm bin"));
        m.Disk.Check();
    }

    [Fact]
    public void AFolderIsNotOverwrittenOrMadeTwice()
    {
        var m = WithSysTest();
        Assert.Equal("1\n", Run(m, "systest DMK D"));
        Assert.Equal(" BAD 5F\nis a directory\n", Run(m, "systest FILL D 1"));
        Assert.Equal("0\nis a directory\n", Run(m, "systest DMK D"));
        Assert.Equal("0\nfile not found\n", Run(m, "systest DMK NOWHERE/D"));
        Assert.Single(m.Disk.Folders(), f => f.Name == "D");
        m.Disk.Check();
    }

    [Fact]
    public void RenameAndMoveFiles()
    {
        var m = WithSysTest();
        Assert.Equal("W1\n", Run(m, "systest FILL A.TXT 1"));
        Assert.Equal("W1\n", Run(m, "systest FILL B.TXT 2"));
        Assert.Equal("1\n", Run(m, "systest DMK D"));
        Assert.Equal("1\n", Run(m, "systest DRN A.TXT C.TXT"));
        Assert.Equal("1\n", Run(m, "systest DRN C.TXT D/E.TXT"));
        Assert.Equal("0\nfile exists\n", Run(m, "systest DRN B.TXT D/E.TXT"));
        Assert.Equal("0\nfile not found\n", Run(m, "systest DRN A.TXT X.TXT"));
        Assert.Equal("0\nis a directory\n", Run(m, "systest DRN D E"));          // folders stay where they are, as in Ken's mv
        Assert.Equal("0\nfile not found\n", Run(m, "systest DRN B.TXT NOWHERE/B.TXT"));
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
        string text = m.UploadHex("/bin/copy", hex);
        Assert.DoesNotContain("BAD", text);
        Assert.True(m.Disk.AllFiles().Single(f => f.Path == "/bin/copy").Executable);
        Assert.Equal("01 [copy]0\n", Run(m, "copy"));
        m.Disk.Check();
    }

    [Fact]
    public void DirListsTheCurrentFolder()
    {
        var m = WithSysTest();
        Assert.Equal("", Run(m, "cd bin"));
        string dir = Run(m, "ls");
        Assert.StartsWith("systest\n", dir);
        Assert.DoesNotContain("bin/", dir);
    }

    [Fact]
    public void TheDirectoryEndKeepsScansShort()
    {
        var m = WithSysTest();
        int end = m.Disk.DirEnd;                                              // /bin, systest and the commands
        Assert.Equal(m.Disk.AllEntries().Count, end);
        Assert.Equal("W1\n", Run(m, "systest FILL A.TXT 1"));
        Assert.Equal("1\n", Run(m, "systest DMK D"));
        Assert.Equal(end + 2, m.Disk.DirEnd);
        Assert.Equal("", Run(m, "rm A.TXT"));
        Assert.Equal(end + 2, m.Disk.DirEnd);                                 // the end never moves back
        Assert.Equal("W1\n", Run(m, "systest FILL G.TXT 1"));
        Assert.Equal(end, m.Disk.AllFiles().Single(f => f.Name == "G.TXT").Entry);   // the freed entry first
        m.Disk.Check();
    }
}
