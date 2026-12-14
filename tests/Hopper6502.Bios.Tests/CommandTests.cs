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
        Assert.Equal("bin/\nnotes.txt\ndocs/\nprog\nvmprog\n", Run(m, "ls"));
        Assert.Equal("a\n", Run(m, "ls docs"));
        Assert.Equal("a\n", Run(m, "ls /docs/"));
        Assert.Equal(
            "bin/             0\n" +
            "notes.txt        123\n" +
            "docs/            0\n" +
            "prog             1 x\n" +
            "vmprog           3 v\n", Run(m, "ls -l"));
        Assert.Equal("", Run(m, "cd docs"));
        Assert.Equal("a\n", Run(m, "ls"));
        Assert.Equal("file not found\n", Run(m, "ls nowhere"));
    }

    [Fact]
    public void PwdPrintsTheCurrentFolder()
    {
        var m = Machine(d => { d.MakeFolder("a"); d.MakeFolder("a/b"); });
        Assert.Equal("/\n", Run(m, "pwd"));
        Run(m, "cd a/b");
        Assert.Equal("/a/b\n", Run(m, "pwd"));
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
        Assert.Equal("bin/\nf\nx/\n", Run(m, "ls"));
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
