using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The commands in /bin (Applets/Commands), named and behaving as Ken's: ls, pwd, mkdir, rmdir,
/// rm, mv, cp, cat and df.
/// </summary>
public class CommandTests
{
    private readonly ITestOutputHelper log;

    public CommandTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false).WithCommands();
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line)
    {
        string text = m.Command(line, 400_000_000);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    [Fact]
    public void LsListsAFolder()
    {
        var m = Machine(d =>
        {
            d.Write("notes.txt", new byte[123], false);
            d.MakeFolder("docs");
            d.Write("docs/a", new byte[5], false);
            d.Write("prog", new byte[] { 0x60 }, true);
            d.Write("vmprog", new byte[3], 0x20);
        });
        Assert.Equal("bin/       docs/      notes.txt  prog       vmprog\n", Run(m, "ls"));
        Assert.Equal("a\n", Run(m, "ls docs"));
        Assert.Equal("/\n", Run(m, "pwd"));                         // ls went into docs and back
        Assert.Equal("a\n", Run(m, "ls /docs/"));
        Assert.Equal(
            "bin/             0\n" +
            "docs/            0\n" +
            "notes.txt        123\n" +
            "prog             1 x\n" +
            "vmprog           3 v\n", Run(m, "ls -l"));
        Assert.Equal("", Run(m, "cd docs"));
        Assert.Equal("a\n", Run(m, "ls"));
        Assert.Equal("file not found\n", Run(m, "ls nowhere"));
    }

    /// <summary>What ls prints without -l: sorted byte by byte, down columns that fit 79 characters.</summary>
    internal static string Columns(IEnumerable<(string Name, bool Folder)> entries)
    {
        var names = entries.OrderBy(e => e.Name, StringComparer.Ordinal).Select(e => e.Folder ? e.Name + "/" : e.Name).ToList();
        if (names.Count == 0) return "";
        int width = names.Max(n => n.Length) + 2;
        int columns = Math.Max(1, 79 / width);
        int rows = (names.Count + columns - 1) / columns;
        var text = new StringBuilder();
        for (int r = 0; r < rows; r++)
        {
            for (int i = r; i < names.Count; i += rows)
            {
                text.Append(names[i]);
                if (i + rows < names.Count) text.Append(' ', width - names[i].Length);
            }
            text.Append('\n');
        }
        return text.ToString();
    }

    [Fact]
    public void LsSortsIntoColumns()
    {
        var entries = new List<(string Name, bool Folder)>();
        var m = Machine(d =>
        {
            foreach (int count in new[] { 20, 100 })
            {
                BenchmarkTests.Fill(d, "f" + count, count);
            }
            d.MakeFolder("long");
            d.Write("long/abcdefghijklmno", new byte[1], false);           // 15 characters: one column
            d.MakeFolder("long/ABCDEFGHIJKLMNO");                          // and a folder of 15
            d.Write("long/Zz", new byte[2], false);
            d.Write("long/-x.1", new byte[3], true);
        });
        foreach (string folder in new[] { "f20", "f100", "long" })
        {
            var expected = Columns(m.Disk.AllEntries().Where(e => e.Path.StartsWith("/" + folder + "/", StringComparison.Ordinal))
                .Select(e => (e.Name, e.Folder)));
            Assert.Equal(expected, Run(m, "ls " + folder));
        }
        Assert.Equal($"{"-x.1",-18}{"ABCDEFGHIJKLMNO/",-18}{"Zz",-18}abcdefghijklmno\n", Run(m, "ls long"));
        Assert.Equal(
            "-x.1             3 x\n" +
            "ABCDEFGHIJKLMNO/ 0\n" +
            "Zz               2\n" +
            "abcdefghijklmno  1\n", Run(m, "ls -l long"));
        Assert.Equal("", Run(m, "cd f20"));
        Assert.Equal(Run(m, "ls /f20"), Run(m, "ls"));
        Assert.Equal("/f20\n", Run(m, "pwd"));
    }

    [Fact]
    public void LsAFullFolder()
    {
        var m = Machine(d => BenchmarkTests.Fill(d, "big", 1000));
        var expected = Columns(m.Disk.AllEntries().Where(e => e.Path.StartsWith("/big/", StringComparison.Ordinal)).Select(e => (e.Name, e.Folder)));
        Assert.Equal(expected, m.Command("ls big", 4_000_000_000));
    }

    [Fact]
    public void LsShortOfHeapListsOneALine()
    {
        var m = Machine(d => BenchmarkTests.Fill(d, "f20", 20));
        byte top = m.Sbc.Read(0x2B);                                      // RamTop: the heap ends there
        m.Sbc.Write(0x2B, 0x10);                                          // room for a few entries only
        string unsorted = string.Concat(m.Disk.AllEntries().Where(e => e.Path.StartsWith("/f20/", StringComparison.Ordinal))
            .Select(e => e.Folder ? e.Name + "/\n" : e.Name + "\n"));
        Assert.Equal(unsorted, Run(m, "ls f20"));
        Assert.Equal("/\n", Run(m, "pwd"));
        m.Sbc.Write(0x2B, top);
        Assert.NotEqual(unsorted, Run(m, "ls f20"));
    }

    [Fact]
    public void PwdPrintsTheCurrentFolder()
    {
        var m = Machine(d => { d.MakeFolder("a"); d.MakeFolder("a/b"); });
        Assert.Equal("/\n", Run(m, "pwd"));
        Run(m, "cd a/b");
        Assert.Equal("/a/b\n", Run(m, "pwd"));
    }

    /// <summary>
    /// ver prints the version the BIOS's banner shows (BIOS/Messages.asm); with no banner text in
    /// the BIOS's copy at 0xE000, it says so.
    /// </summary>
    [Fact]
    public void VerPrintsTheBiosVersion()
    {
        string messages = File.ReadAllText(TestPaths.Repo("BIOS/Messages.asm"));
        string version = System.Text.RegularExpressions.Regex.Match(messages, "\"system ready ([0-9.]+)\\\\n\"").Groups[1].Value;
        Assert.NotEqual("", version);
        var m = Machine(d => d.Write("bin/ver", Builds.Applet("Commands/ver.asm").Image, true));
        Assert.Equal($"BIOS {version}\n", Run(m, "ver"));

        byte[] copy = m.Board.PeekMemory(0xE000, 0x2000);
        string bios = Encoding.ASCII.GetString(copy);
        Assert.Contains("system ready ", bios);
        for (int at = bios.IndexOf("system ready ", StringComparison.Ordinal); at >= 0; at = bios.IndexOf("system ready ", at + 1, StringComparison.Ordinal))
            copy[at] = (byte)'S';
        m.Sbc.LoadRam(copy, 0xE000);                                     // the banner text gone from the BIOS's copy in RAM
        Assert.Equal("ver: no BIOS version found\n", Run(m, "ver"));
    }

    [Fact]
    public void MkdirAndRmdir()
    {
        var m = Machine(d => d.Write("f", new byte[1], false));
        Assert.Equal("", Run(m, "mkdir x y"));
        Assert.Equal("", Run(m, "mkdir x/z"));
        Assert.Equal(new[] { "/bin", "/x", "/y", "/x/z" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Equal("x: file exists\n", Run(m, "mkdir x"));
        Assert.Equal("f: file exists\n", Run(m, "mkdir f"));                 // a file of that name
        Assert.Equal("nowhere/q: file not found\n", Run(m, "mkdir nowhere/q"));
        Assert.Equal("filename expected\n", Run(m, "mkdir"));
        Assert.Equal("x: directory not empty\n", Run(m, "rmdir x"));
        Assert.Equal("f: file not found\n", Run(m, "rmdir f"));               // not a folder
        Assert.Equal("", Run(m, "rmdir x/z y"));
        Assert.Equal(new[] { "/bin", "/x" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Equal("bin/  f     x/\n", Run(m, "ls"));
        m.Disk.Check();
    }

    [Fact]
    public void RmRemovesFilesAndEmptyFolders()
    {
        var m = Machine(d =>
        {
            d.Write("a", new byte[600], false);
            d.Write("b", new byte[10], false);
            d.MakeFolder("e");
        });
        long free = m.Disk.FreeBytes;
        Assert.Equal("", Run(m, "rm a b e"));
        Assert.Empty(m.Disk.Files());
        Assert.DoesNotContain(m.Disk.Folders(), f => f.Name == "e");
        Assert.Equal(free + 3 * 512, m.Disk.FreeBytes);
        Assert.Equal("a: file not found\n", Run(m, "rm a"));
        Assert.Equal("filename expected\n", Run(m, "rm"));
        Assert.Equal("bin: directory not empty\n", Run(m, "rm bin"));
        m.Disk.Check();
    }

    [Fact]
    public void MvRenamesAndMovesIntoAFolder()
    {
        var m = Machine(d =>
        {
            d.Write("a.txt", Encoding.ASCII.GetBytes("AAA"), false);
            d.Write("b.txt", Encoding.ASCII.GetBytes("BB"), false);
            d.MakeFolder("d");
        });
        Assert.Equal("", Run(m, "mv a.txt c.txt"));
        Assert.Equal("", Run(m, "mv c.txt d"));                            // into the folder, its own name
        Assert.Equal("AAA", Encoding.ASCII.GetString(m.Disk.Read("d/c.txt")));
        Assert.Equal("", Run(m, "mv b.txt d/e.txt"));
        Assert.Equal("d/e.txt: file exists\n", Run(m, "mv d/e.txt d/c.txt"));
        Assert.Equal("d: is a directory\n", Run(m, "mv d x"));
        Assert.Equal("nothing: file not found\n", Run(m, "mv nothing x"));
        Assert.Equal("filename expected\n", Run(m, "mv a"));
        Assert.Equal(new[] { "/d/c.txt", "/d/e.txt" }, m.Disk.AllFiles().Where(f => !f.Path.StartsWith("/bin")).Select(f => f.Path).OrderBy(p => p));
        m.Disk.Check();
    }

    /// <summary>
    /// join out in ...: the files one after the other as out; "-p prefix" stands for the current
    /// folder's files whose names start with prefix, in name order (16 pieces fit a line); an empty in adds nothing; a missing in, a folder or out among the ins stops join
    /// before out is touched. -d deletes the ins once out is saved.
    /// </summary>
    [Fact]
    public void JoinSavesFilesOneAfterTheOther()
    {
        byte[] Piece(int i, int n) => Enumerable.Range(0, n).Select(k => (byte)(k * 3 + i)).ToArray();
        var m = Machine(d =>
        {
            d.Write("a", Piece(1, 300), false);
            d.Write("b", Piece(2, 5000), false);
            d.Write("empty", Array.Empty<byte>(), false);
            for (int i = 0; i < 16; i++) d.Write("p.j" + "0123456789ABCDEF"[i], Piece(i, 4096), false);
            d.Write("p.j-", Piece(99, 256), false);
            d.MakeFolder("d");
        });
        Assert.Equal("", Run(m, "join ab a b"));
        Assert.Equal(Piece(1, 300).Concat(Piece(2, 5000)), m.Disk.Read("ab"));
        Assert.Equal("", Run(m, "join ae a empty b"));
        Assert.Equal(Piece(1, 300).Concat(Piece(2, 5000)), m.Disk.Read("ae"));
        Assert.Equal("", Run(m, "join p.bin -p p.j"));
        Assert.Equal(Piece(99, 256).Concat(Enumerable.Range(0, 16).SelectMany(i => Piece(i, 4096))), m.Disk.Read("p.bin"));
        Assert.Equal("nothing: file not found\n", Run(m, "join ab a nothing b"));
        Assert.Equal(Piece(1, 300).Concat(Piece(2, 5000)), m.Disk.Read("ab"));      // as it was
        Assert.Equal("q: file not found\n", Run(m, "join x -p q"));
        Assert.Equal("d: is a directory\n", Run(m, "join x a d"));
        Assert.Equal("ab: is the output\n", Run(m, "join ab a ab"));
        Assert.Equal("p.bin: is the output\n", Run(m, "join p.bin -p p."));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path == "/x");
        Assert.Equal("usage: join [-d] out in ...\n", Run(m, "join ab"));
        Assert.Equal("usage: join [-d] out in ...\n", Run(m, "join -d ab"));
        // -d: the ins deleted once out is saved; a failure deletes nothing
        Assert.Equal("nothing: file not found\n", Run(m, "join -d ab a nothing"));
        Assert.Contains(m.Disk.AllFiles(), f => f.Path == "/a");
        Assert.Equal("", Run(m, "join -d all.bin a b -p p.j"));
        Assert.Equal(Piece(1, 300).Concat(Piece(2, 5000)).Concat(Piece(99, 256)).Concat(Enumerable.Range(0, 16).SelectMany(i => Piece(i, 4096))),
                     m.Disk.Read("all.bin"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path == "/a" || f.Path == "/b" || f.Path.StartsWith("/p.j", StringComparison.Ordinal));
        m.Disk.Check();
    }

    [Fact]
    public void CpCopiesAFileAndKeepsItsFlags()
    {
        byte[] data = Enumerable.Range(0, 3000).Select(i => (byte)(i * 7)).ToArray();
        var m = Machine(d =>
        {
            d.Write("data", data, false);
            d.Write("prog", new byte[] { 0x60 }, true);
            d.MakeFolder("d");
        });
        Assert.Equal("", Run(m, "cp data copy"));
        Assert.Equal(data, m.Disk.Read("copy"));
        Assert.Equal("", Run(m, "cp prog d"));
        var copy = m.Disk.AllFiles().Single(f => f.Path == "/d/prog");
        Assert.True(copy.Executable);
        Assert.Equal("", Run(m, "d/prog"));                               // and it runs
        Assert.Equal("", Run(m, "cp prog data"));                         // replaces a file
        Assert.Equal(new byte[] { 0x60 }, m.Disk.Read("data"));
        Assert.Equal("d: is a directory\n", Run(m, "cp d x"));
        Assert.Equal("nothing: file not found\n", Run(m, "cp nothing x"));
        m.Disk.Check();
    }

    [Fact]
    public void MkdirPMakesTheFoldersOnTheWay()
    {
        var m = Machine(d => d.Write("f", new byte[1], false));
        Assert.Equal("", Run(m, "mkdir -p a/b/c"));
        Assert.Equal("", Run(m, "mkdir -p a/b /p//q/"));                // there already: no error
        Assert.Equal(new[] { "/bin", "/a", "/a/b", "/a/b/c", "/p", "/p/q" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Equal("f/g: file exists\n", Run(m, "mkdir -p f/g"));
        Assert.Equal("a: file exists\nf: file exists\n", Run(m, "mkdir a f z"));    // goes on after one fails
        Assert.Contains(m.Disk.Folders(), f => f.Path == "/z");
        m.Disk.Check();
    }

    [Fact]
    public void RmREmptiesAFolderThenRemovesIt()
    {
        var m = Machine(d =>
        {
            d.MakeFolder("t");
            d.Write("t/a", new byte[700], false);
            d.MakeFolder("t/s");
            d.Write("t/s/b", new byte[10], false);
            d.MakeFolder("t/s/u");
            d.Write("t/s/u/c", new byte[3], false);
            d.MakeFolder("t/e");
            d.MakeFolder("k");
            d.MakeFolder("k/j");
            d.Write("file", new byte[5], false);
        });
        long free = m.Disk.FreeBytes;
        Assert.Equal("", Run(m, "rm -r t file"));
        Assert.Equal(new[] { "/bin", "/k", "/k/j" }, m.Disk.Folders().Select(f => f.Path));
        Assert.Empty(m.Disk.AllFiles().Where(f => !f.Path.StartsWith("/bin")));
        Assert.Equal(free + 5 * 512, m.Disk.FreeBytes);
        Assert.Equal("/: cannot remove\n", Run(m, "rm -r /"));
        Run(m, "cd k/j");
        Assert.Equal(".: cannot remove\n..: cannot remove\n/k: cannot remove\n", Run(m, "rm -r . .. /k"));
        Run(m, "cd /");
        Assert.Equal("nothing: file not found\n", Run(m, "rm -r nothing k"));
        Assert.Equal(new[] { "/bin" }, m.Disk.Folders().Select(f => f.Path));
        m.Disk.Check();
    }

    [Fact]
    public void MvAndCpTakeSeveralFilesIntoAFolder()
    {
        var m = Machine(d =>
        {
            d.Write("a", Encoding.ASCII.GetBytes("A"), false);
            d.Write("b", Encoding.ASCII.GetBytes("BB"), false);
            d.Write("c", Encoding.ASCII.GetBytes("CCC"), true);
            d.MakeFolder("d");
            d.MakeFolder("e");
        });
        Assert.Equal("nothing: file not found\n", Run(m, "cp a nothing b c d"));
        Assert.Equal("BB", Encoding.ASCII.GetString(m.Disk.Read("d/b")));
        Assert.True(m.Disk.AllFiles().Single(f => f.Path == "/d/c").Executable);
        Assert.Equal("a: not a directory\n", Run(m, "cp b c a"));
        Assert.Equal("d: is a directory\n", Run(m, "mv a d b e"));
        Assert.Equal(new[] { "/c", "/d/a", "/d/b", "/d/c", "/e/a", "/e/b" }, m.Disk.AllFiles().Where(f => !f.Path.StartsWith("/bin")).Select(f => f.Path).OrderBy(p => p, StringComparer.Ordinal));
        Assert.Equal("nothing: not a directory\n", Run(m, "mv c d nothing"));
        Assert.Equal("filename expected\n", Run(m, "cp a"));
        m.Disk.Check();
    }

    [Fact]
    public void EchoPrintsItsWords()
    {
        var m = Machine();
        Assert.Equal("hello world\n", Run(m, "echo hello   world"));
        Assert.Equal("\n", Run(m, "echo"));
        Assert.Equal("-x a\n", Run(m, "echo -x a"));
        Assert.Equal("-n no.end\n", Run(m, "echo -n no.end"));       // no options, as Ken's
    }

    [Fact]
    public void TouchMakesEmptyFiles()
    {
        var m = Machine(d =>
        {
            d.Write("old", Encoding.ASCII.GetBytes("keep"), false);
            d.MakeFolder("d");
        });
        Assert.Equal("d: is a directory\n", Run(m, "touch new old d d/inner"));   // a folder is refused
        Assert.Empty(m.Disk.Read("new"));
        Assert.Empty(m.Disk.Read("d/inner"));
        Assert.Equal("keep", Encoding.ASCII.GetString(m.Disk.Read("old")));   // there already: left as it is
        Assert.Equal("nowhere/x: file not found\n", Run(m, "touch nowhere/x last"));
        Assert.Empty(m.Disk.Read("last"));
        Assert.Equal("filename expected\n", Run(m, "touch"));
        m.Disk.Check();
    }

    [Fact]
    public void DuAddsUpAFolder()
    {
        var m = Machine(d =>
        {
            d.MakeFolder("d");
            d.Write("d/a", new byte[600], false);          // two sectors
            d.Write("d/b", new byte[10], false);           // one
            d.MakeFolder("d/s");
            d.Write("d/s/c", new byte[512], false);        // one
            d.MakeFolder("d/s/t");
            d.Write("d/e", Array.Empty<byte>(), false);    // none
        });
        Assert.Equal("0\td/s/t\n512\td/s\n2048\td\n", Run(m, "du d"));
        Assert.Equal("2048\td\n512\t/d/s\n", Run(m, "du -s d /d/s"));
        Assert.Equal("1024\td/a\n", Run(m, "du d/a"));
        Assert.Equal("1024\td/a\n512\td/b\n512\td/s/c\n0\td/s/t\n512\td/s\n0\td/e\n2048\td\n", Run(m, "du -a d"));
        Assert.Equal("nothing: file not found\n2048\td\n", Run(m, "du -s nothing d"));
        Run(m, "cd d/s");
        Assert.Equal("0\t./t\n512\t.\n", Run(m, "du"));
        long bin = m.Disk.AllFiles().Where(f => f.Path.StartsWith("/bin/")).Sum(f => (f.Length + 511) / 512 * 512);
        Assert.Equal($"{bin + 2048}\t/\n", Run(m, "du -s /"));
        Assert.Equal($"{bin}\t/bin\n0\t/d/s/t\n512\t/d/s\n2048\t/d\n{bin + 2048}\t/\n", Run(m, "du /"));
    }

    [Fact]
    public void CatPrintsFiles()
    {
        var m = Machine(d =>
        {
            d.Write("one", Encoding.ASCII.GetBytes("first\n"), false);
            d.Write("two", Encoding.ASCII.GetBytes(new string('x', 600) + "\n"), false);
        });
        Assert.Equal("first\n" + new string('x', 600) + "\n", Run(m, "cat one two"));
        Assert.Equal("nothing: file not found\n", Run(m, "cat nothing"));
        Assert.Equal("nothing: file not found\nfirst\n", Run(m, "cat nothing one"));
    }

    [Fact]
    public void DfShowsTheFreeSpace()
    {
        var m = Machine();
        Assert.Equal($"{m.Disk.FreeBytes} bytes free\n", Run(m, "df"));
    }
}
