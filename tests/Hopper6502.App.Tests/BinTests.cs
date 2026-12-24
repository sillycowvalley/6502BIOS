using System.Text;

namespace Hopper6502.IdeTests;

/// <summary>The programs for /bin: built, written straight onto a blank card, and installed with hex.</summary>
public class BinTests
{
    private static string? Read(string p) => File.Exists(p) ? File.ReadAllText(p) : null;

    private static readonly string[] Expected = { "cat", "cmp", "cp", "df", "diskerr", "du", "echo", "grep", "head", "join", "ls", "man", "mkdir", "more", "mv", "pwd", "rm", "rmdir", "tail", "time", "touch", "ver", "wc", "xd", "cc", "cc2", "vasm", "vm", "vmd", "hvm", "hvmf", "edit", "receive", "asm", "mku", "int", "pas", "turbo", "gibl", "folio" };

    private static readonly Lazy<List<BinProgram>> built = new(() =>
    {
        var (programs, errors) = BinPrograms.Build(Read);
        Assert.Empty(errors);
        return programs;
    });

    [Fact]
    public void EveryProgramBuilds()
    {
        Assert.Equal(Expected, built.Value.Select(p => p.Name));
        Assert.All(built.Value, p => Assert.True(p.Result.IsApplet));
    }

    [Fact]
    public void ABlankCardGetsAFileSystemWithBinFilled()
    {
        using var board = new Board();
        Assert.True(board.Session.DiskNeedsFormat);
        var cRuntime = UsrFiles.CRuntime();
        Assert.Contains(cRuntime, f => f.Path == "/usr/include/c/cruntime.asm");
        board.Session.FillCard(built.Value, cRuntime);
        Assert.False(board.Session.DiskNeedsFormat);

        var fs = new BoardFileSystem(board.Session.CardSnapshot());
        var bin = fs.Files.Where(f => f.Name.StartsWith("bin/", StringComparison.Ordinal)).ToList();
        Assert.Equal(built.Value.SelectMany(p => p.Files()).Select(f => f.Path[1..]), bin.Select(f => f.Name));   // each program, then its overlays
        Assert.Contains("bin/pas.001", bin.Select(f => f.Name));
        Assert.All(bin, f => Assert.Equal(!f.Name.Contains('.'), f.IsExecutable));   // an overlay is data
        Assert.Equal(cRuntime.Select(f => f.Path[1..]), fs.Files.Where(f => f.Name.StartsWith("usr/", StringComparison.Ordinal)).Select(f => f.Name));
        var cc = built.Value.Single(p => p.Name == "cc");
        Assert.Equal(cc.Result.Image, fs.Read("bin/cc"));

        // the BIOS boots on it and runs the programs from any folder
        board.BootToPrompt();
        Assert.Equal("/ $", board.Terminal.RowText(3));
        string Run(string line)
        {
            int start = board.Output.Length;
            board.Session.Send(line + "\r");
            board.RunUntil(() => board.Output.Length > start + line.Length + 2 && board.Terminal.AtPrompt());
            return board.Output.ToString()[start..];
        }
        string listing = Run("ls -l /bin");
        foreach (string name in Expected) Assert.Contains(name, listing);
        // xd shows a file byte for byte
        var cat = built.Value.Single(p => p.Name == "cat").Result.Image;
        var dump = new StringBuilder();
        for (int i = 0; i < cat.Length; i++)
        {
            if (i % 16 == 0) dump.Append($"{i:X4}:");
            dump.Append($" {cat[i]:X2}");
            if (i % 16 == 15 || i == cat.Length - 1) dump.Append('\n');
        }
        Assert.Contains(dump.ToString(), Run("xd /bin/cat").Replace("\r", ""));
        Run("mkdir work");
        Run("cd work");
        Assert.Contains("/work", Run("pwd"));
        long free = long.Parse(System.Text.RegularExpressions.Regex.Match(Run("df"), @"\d+").Value);
        Assert.Equal(fs.FreeBytes, free);
    }

    [Fact]
    public void CardWriterKeepsNamesAndFolders()
    {
        var card = new byte[2000 * 512];
        var writer = new CardWriter(card);
        writer.Format();
        writer.MakeFolder("/home");
        writer.Write("/home/Notes.txt", Encoding.ASCII.GetBytes(new string('x', 1100)), 0);
        writer.Write("/home/notes.txt", "small"u8.ToArray(), 0);              // case-sensitive: another file
        Assert.Throws<InvalidOperationException>(() => writer.Write("/home/notes.txt", new byte[1], 0));
        Assert.Throws<InvalidOperationException>(() => writer.Write("/nope/x", new byte[1], 0));
        var fs = new BoardFileSystem(card);
        Assert.Equal(new[] { "home/Notes.txt", "home/notes.txt" }, fs.Files.Select(f => f.Name));
        Assert.Equal(1100, fs.Read("home/Notes.txt")!.Length);
        Assert.Equal("small"u8.ToArray(), fs.Read("home/notes.txt"));
        Assert.Equal((2000 - 321 - 4) * 512L, fs.FreeBytes);                   // 3 sectors and 1
    }

    [Fact]
    public void UsrInstallMakesTheFoldersThenSendsTheFilesOneAtATime()
    {
        var files = new[] { new UsrFile("/usr/src/c/a.c", "AB"u8.ToArray()), new UsrFile("/usr/src/vasm/b.vma", new byte[] { 0x0A }) };
        var install = ReceiveInstall.Usr(files);
        byte[] Feed(string text) => text.SelectMany(c => install.OnReceived((byte)c)).ToArray();
        string FeedText(string text) => Encoding.ASCII.GetString(Feed(text));
        Assert.Equal("mkdir /usr\r", Encoding.ASCII.GetString(install.Start()));
        Assert.Empty(Feed("rmdir  time\n/ $ "));                                                  // an earlier command's prompt: not mkdir's
        Assert.Equal($"mkdir {UsrFiles.Folders[1]}\r", FeedText("mkdir /usr\nfile exists\n/ $ "));     // a folder there already is fine
        for (int i = 2; i < UsrFiles.Folders.Length; i++)
            Assert.Equal($"mkdir {UsrFiles.Folders[i]}\r", FeedText($"mkdir {UsrFiles.Folders[i - 1]}\n/ $ "));
        // the old images an earlier Install /usr left in /usr/include: none here
        Assert.Equal("ls /usr/include\r", FeedText($"mkdir {UsrFiles.Folders[^1]}\n/ $ "));
        Assert.Equal("ls /usr/include/c\r", FeedText("ls /usr/include\nc/          interface/  pas/        system/\n/ $ "));
        Assert.Equal("ls /usr/include/interface\r", FeedText("ls /usr/include/c\ncmath.asm  czp.asm\n/ $ "));
        Assert.Equal("ls /usr/include/pas\r", FeedText("ls /usr/include/interface\nzeropage.asm\n/ $ "));
        Assert.Equal("ls /usr/include/system\r", FeedText("ls /usr/include/pas\n/ $ "));
        Assert.Equal("receive\r", FeedText("ls /usr/include/system\nfloat.asm  long.asm\n/ $ "));
        Assert.Empty(install.OldImages);
        // one file at a time: the next only after "saved", then the end
        byte[] first = Feed("receive\nready\n");
        Assert.Equal(PackedTransfer.Escaped(PackedTransfer.Record(new PackedFile(files[0].Path, 0, files[0].Data))), first);
        byte[] second = Feed("saved /usr/src/c/a.c\n");
        Assert.Equal(1, install.Installed);
        Assert.Contains("b.vma (2 of 2)", install.Progress);
        var sent = PackedTransfer.Read(first.Concat(second).Append(PackedTransfer.End).ToArray());
        Assert.Equal(files.Select(f => f.Path), sent.Select(f => f.Path));
        Assert.All(sent, f => Assert.Equal(0, f.Flags));
        Assert.Equal(files.Select(f => f.Data), sent.Select(f => f.Data));
        Assert.Equal(new[] { PackedTransfer.End }, Feed("saved /usr/src/vasm/b.vma\n"));
        Assert.Empty(Feed("/ $ "));
        Assert.True(install.Done);
        Assert.Null(install.Error);

        // an error from receive stops it, with what receive said
        var bad = ReceiveInstall.Usr(files);
        bad.Start();
        foreach (string folder in UsrFiles.Folders) foreach (char c in $"mkdir {folder}\n/ $ ") bad.OnReceived((byte)c);
        foreach (char c in "ls /usr/include\n/ $ ") bad.OnReceived((byte)c);
        var after = "receive\nready\nsaved /usr/src/c/a.c\nbad data /usr/src/vasm/b.vma\n".SelectMany(c => bad.OnReceived((byte)c)).ToArray();
        Assert.Equal(PackedTransfer.End, after[^1]);                                              // only the end after "bad data"
        foreach (char c in "/ $ ") bad.OnReceived((byte)c);
        Assert.False(bad.Running);
        Assert.Contains("after 1 of 2 files: bad data /usr/src/vasm/b.vma", bad.Error);

        // an older receive (hex only) answers with its usage
        var old = ReceiveInstall.Usr(files);
        old.Start();
        foreach (string folder in UsrFiles.Folders) foreach (char c in $"mkdir {folder}\n/ $ ") old.OnReceived((byte)c);
        foreach (char c in "ls /usr/include\n/ $ ") old.OnReceived((byte)c);
        foreach (char c in "receive\nusage: receive path\n/ $ ") old.OnReceived((byte)c);
        Assert.Contains("Install /bin first", old.Error);

        var noBin = ReceiveInstall.Usr(new[] { new UsrFile("/usr/src/c/a.c", new byte[1]) });
        noBin.Start();
        foreach (char c in "mkdir /usr\nfile not found\n/ $ ") noBin.OnReceived((byte)c);
        Assert.Contains("Install /bin first", noBin.Error);

        // old images: only /usr/include/images and /usr/include/*/*.u, as many to an rm as fit 63 characters
        var clean = ReceiveInstall.Usr(files);
        clean.Start();
        string Clean(string text) => Encoding.ASCII.GetString(text.SelectMany(c => clean.OnReceived((byte)c)).ToArray());
        foreach (string folder in UsrFiles.Folders.SkipLast(1)) Clean($"mkdir {folder}\n/ $ ");
        Assert.Equal("ls /usr/include\r", Clean($"mkdir {UsrFiles.Folders[^1]}\n/ $ "));
        Assert.Equal("ls /usr/include/c\r", Clean("ls /usr/include\nc/        images    notes.u   readme    system/\n/ $ "));
        Assert.Equal("ls /usr/include/system\r", Clean("ls /usr/include/c\ncmath.asm  cmath.u  coled.u  old/  u\n/ $ "));
        Assert.Equal("rm /usr/include/images /usr/include/c/cmath.u\r", Clean("ls /usr/include/system\nfloat.asm  float.u  float.uu  long.u\n/ $ "));
        Assert.Equal(new[] { "/usr/include/images", "/usr/include/c/cmath.u", "/usr/include/c/coled.u", "/usr/include/system/float.u", "/usr/include/system/long.u" }, clean.OldImages);
        Assert.Contains("Removing old unit images", clean.Progress);
        Assert.Equal("rm /usr/include/c/coled.u /usr/include/system/float.u\r", Clean("rm /usr/include/images /usr/include/c/cmath.u\n/ $ "));
        Assert.Equal("rm /usr/include/system/long.u\r", Clean("rm /usr/include/c/coled.u /usr/include/system/float.u\n/usr/include/system/float.u: file not found\n/ $ "));
        Assert.Equal("receive\r", Clean("rm /usr/include/system/long.u\n/ $ "));     // a file not there does not stop it
        Assert.Null(clean.Error);

        Assert.Equal("hexdump.vma", UsrFiles.BoardName("HexDump.VMA"));
        Assert.Equal("", UsrFiles.BoardName("a name with spaces.c"));
        Assert.Equal("biosinterface", UsrFiles.BoardName("BIOSInterface.asm"));
    }

    /// <summary>
    /// Every source Install /usr sends fits a BIOS file (screenbuffer.asm is the largest, then
    /// float.asm): one over the limit would be left out, with a warning.
    /// </summary>
    [Fact]
    public void EveryUsrFileFitsABiosFile()
    {
        var leftOut = new List<string>();
        var files = UsrFiles.Find(null, leftOut);
        Assert.Empty(leftOut);
        Assert.Contains(files, f => f.Path == "/usr/include/system/float.asm");
        Assert.Contains(files, f => f.Path == "/usr/include/system/floatprint.asm");   // float.asm uses it
        Assert.Contains(files, f => f.Path == "/usr/include/system/screenbuffer");
        Assert.Contains("big.asm (40,000 bytes)", UsrFiles.LeftOutMessage(new List<string> { "Applets/System/big.asm (40,000 bytes)" }));
        Assert.Null(UsrFiles.LeftOutMessage(new List<string>()));
    }

    /// <summary>
    /// Every source Install /usr puts in /usr/src shows on the board's 80-column console without
    /// wrapping: no line is wider than UsrFiles.MaxSourceColumns (79), a tab counted as the
    /// console shows it (to the next multiple of 8). Names each file and line that is wider.
    /// Left as they are: other people's text (Pascal-P4's interpreter pint and the files it
    /// includes, the licences, Gordon's manual) and the string constants pas cannot split, since
    /// a string ends at its line's end (giblp's IL, pasm's table of mnemonics). pcom's code file's
    /// pieces are not text.
    /// </summary>
    [Fact]
    public void EveryUsrSourceLineFitsTheConsole()
    {
        var asTheyAre = new HashSet<string>
        {
            "/usr/src/p4/pint.pas", "/usr/src/p4/pstore.inc", "/usr/src/p4/pload1.inc", "/usr/src/p4/pload2.inc",
            "/usr/src/p4/pload3.inc", "/usr/src/p4/pexec1.inc", "/usr/src/p4/pexec2.inc", "/usr/src/p4/pexec3.inc",
            "/usr/src/p4/pexec4.inc", "/usr/src/p4/license", "/usr/src/gibl/license", "/usr/src/gibl/manual.txt",
        };
        var strings = new HashSet<string> { "/usr/src/gibl/giblp1.inc 4", "/usr/src/gibl/giblp1.inc 5", "/usr/src/gibl/giblp1.inc 6",
            "/usr/src/gibl/giblp1.inc 7", "/usr/src/p4/pasm.pas 17" };
        var wide = new List<string>();
        var sources = UsrFiles.Find().Where(f => f.Path.StartsWith("/usr/src/", StringComparison.Ordinal)).ToList();
        Assert.Contains(sources, f => f.Path == "/usr/src/gibl/giblp1.inc");
        Assert.Contains(sources, f => f.Path == "/usr/src/p4/pint.pas");
        // not text: pcom's code file's pieces (pcom.j-, pcom.j0 ...) hold zeros
        foreach (var file in sources.Where(f => !asTheyAre.Contains(f.Path) && !f.Data.Contains((byte)0)))
        {
            string[] lines = System.Text.Encoding.Latin1.GetString(file.Data).Split('\n');
            for (int i = 0; i < lines.Length; i++)
            {
                int columns = UsrFiles.Columns(lines[i]);
                if (columns > UsrFiles.MaxSourceColumns && !strings.Contains($"{file.Path} {i + 1}"))
                    wide.Add($"{file.Path} line {i + 1}: {columns} columns");
            }
        }
        Assert.True(wide.Count == 0, string.Join("\n", wide));
        Assert.Equal(79, UsrFiles.MaxSourceColumns);
        Assert.Equal(17, UsrFiles.Columns("\tab\tc"));
        Assert.Equal(8, UsrFiles.Columns("abcdefg\t"));
    }

    /// <summary>
    /// No text file Install /usr sends (sources, units, licences, manual pages) holds a control
    /// byte but tab and LF: no CP/M end-of-file ^Z (0x1A) after the last line, which the
    /// Pascal samples once had and edit showed as a stray character.
    /// </summary>
    [Fact]
    public void UsrSourcesHoldNoControlBytes()
    {
        var found = new List<string>();
        foreach (var file in UsrFiles.Find().Where(f => !f.Path.EndsWith(".u", StringComparison.Ordinal)
            && !f.Path.Contains("/pcom.j", StringComparison.Ordinal) && f.Path != Hopper6502.Asm.UnitImage.IndexPath))
        {
            int at = Array.FindIndex(file.Data, b => (b < 0x20 && b != (byte)'\t' && b != (byte)'\n') || b == 0x7F);
            if (at >= 0) found.Add($"{file.Path}: 0x{file.Data[at]:X2} at {at}");
        }
        Assert.True(found.Count == 0, string.Join("\n", found));
    }

    [Fact]
    public void UsrFilesDropCarriageReturns()
    {
        Assert.Equal("a\nb\n"u8.ToArray(), UsrFiles.WithoutCarriageReturns("a\r\nb\r\n"u8.ToArray()));
        byte[] plain = "a\nb\n"u8.ToArray();
        Assert.Same(plain, UsrFiles.WithoutCarriageReturns(plain));
        Assert.All(UsrFiles.Find().Where(f => !f.Path.EndsWith(".u", StringComparison.Ordinal) && !f.Path.Contains("/pcom.j", StringComparison.Ordinal)), f => Assert.DoesNotContain((byte)'\r', f.Data));
    }

    /// <summary>
    /// Each unit in /usr/include of at least UnitImage.MinSource bytes, and each C runtime unit of at
    /// least UnitImage.MinCSource (CMath, CMath32, COled), gets its pre-built image
    /// (Docs/AsmUnits.md) in the same folder of /usr/lib, built as the board's asm will check it
    /// (from the source as sent, LF line ends), and /usr/lib/images, first, lists their units.
    /// </summary>
    [Fact]
    public void UsrLibGetsPreBuiltUnits()
    {
        var files = UsrFiles.Find();
        var images = new[] { "/usr/lib/system/float.u", "/usr/lib/system/long.u", "/usr/lib/c/coled.u", "/usr/lib/c/cmath.u", "/usr/lib/c/cmath32.u" };
        foreach (string path in images)
        {
            var image = files.Single(f => f.Path == path).Data;
            string unit = "/usr/include" + path["/usr/lib".Length..^2] + ".asm";
            Assert.Equal(path, Hopper6502.Asm.UnitImage.ImagePath(unit));
            var (size, a, b) = Hopper6502.Asm.UnitImage.Checksum(files.Single(f => f.Path == unit).Data);
            Assert.Equal(new byte[] { (byte)'H', (byte)'U', (byte)Hopper6502.Asm.UnitImage.Version, (byte)size, (byte)(size >> 8), (byte)a, (byte)(a >> 8), (byte)b, (byte)(b >> 8) }, image[..9]);
        }
        Assert.DoesNotContain(files, f => f.Path == "/usr/lib/system/print.u");          // small: quicker from its source
        Assert.DoesNotContain(files, f => f.Path == "/usr/lib/c/cprint.u");              // a small C runtime unit too
        Assert.DoesNotContain(files, f => f.Path == "/usr/lib/system/screenbuffer.u");   // one that cannot be pre-built
        Assert.DoesNotContain(files, f => f.Path.StartsWith("/usr/include/", StringComparison.Ordinal) && f.Path.EndsWith(".u", StringComparison.Ordinal));
        var imagePaths = files.Where(f => f.Path.EndsWith(".u", StringComparison.Ordinal)).Select(f => f.Path).ToList();
        Assert.All(imagePaths, p => Assert.StartsWith("/usr/lib/", p));
        var listed = files.Where(f => Hopper6502.Asm.UnitImage.ImagePath(f.Path) is { } i && imagePaths.Contains(i)).Select(f => f.Path).ToList();
        Assert.Equal(imagePaths.Count, listed.Count);
        Assert.Equal(Hopper6502.Asm.UnitImage.IndexPath, files.First(f => f.Path.StartsWith("/usr/lib/", StringComparison.Ordinal)).Path);
        Assert.Equal(Hopper6502.Asm.UnitImage.Index(listed), files.Single(f => f.Path == Hopper6502.Asm.UnitImage.IndexPath).Data);
        Assert.Subset(imagePaths.ToHashSet(), images.ToHashSet());
        // every folder a file goes in is made, after the folder it goes in
        foreach (var f in files) Assert.Contains(f.Path[..f.Path.LastIndexOf('/')], UsrFiles.Folders);
        for (int i = 1; i < UsrFiles.Folders.Length; i++)
            Assert.Contains(UsrFiles.Folders[i][..UsrFiles.Folders[i].LastIndexOf('/')], UsrFiles.Folders[..i]);
        // the emulator's card gets the C runtime's, and their list
        var c = UsrFiles.CRuntime();
        Assert.Contains(c, f => f.Path == "/usr/lib/c/coled.u");
        Assert.Equal(Hopper6502.Asm.UnitImage.Index(new[] { "/usr/include/c/cmath.asm", "/usr/include/c/cmath32.asm", "/usr/include/c/coled.asm" }), c.Single(f => f.Path == Hopper6502.Asm.UnitImage.IndexPath).Data);
    }

    [Fact]
    public void HexInstallTypesEachCommandInTurn()
    {
        var install = new HexInstall(new[] { ("/bin/ls", ":LS\r\n"), ("/bin/pwd", ":PWD\r\n") });
        byte[] Feed(string text) => text.Select(c => install.OnReceived((byte)c)).Where(r => r.Length > 0).SelectMany(r => r).ToArray();
        Assert.Equal("hex /bin/ls\r", Encoding.ASCII.GetString(install.Start()));
        Assert.Equal("y", Encoding.ASCII.GetString(Feed("hex /bin/ls\noverwrite (y/n)? ")));
        Assert.Equal(":LS\r\n", Encoding.ASCII.GetString(Feed("y\nsend hex:\n")));
        Assert.Equal("Installing /bin/ls (1 of 2)", install.Progress);
        Assert.Equal("hex /bin/pwd\r", Encoding.ASCII.GetString(Feed(".\n/ $ ")));
        Assert.Equal(":PWD\r\n", Encoding.ASCII.GetString(Feed("hex /bin/pwd\nsend hex:\n")));
        Assert.Empty(Feed(".\n/ $ "));
        Assert.True(install.Done);
        Assert.Null(install.Error);

        var refused = new HexInstall(new[] { ("/bin/ls", ":LS\r\n") });
        refused.Start();
        foreach (char c in "hex /bin/ls\nfile not found\n/ $ ") refused.OnReceived((byte)c);
        Assert.False(refused.Running);
        Assert.Contains("file not found", refused.Error);
    }

    [Fact]
    public void HexInstallPutsTheProgramsOnTheEmulatedBoard()
    {
        using var board = new Board();
        board.Session.FillCard(Array.Empty<BinProgram>());                   // formatted, /bin empty
        board.BootToPrompt();
        var programs = built.Value.Where(p => p.Name is "ls" or "pwd" or "df").ToList();
        var install = new HexInstall(programs.Select(p => ("/bin/" + p.Name, p.Result.ToIntelHex())).ToList());
        board.Session.Send(install.Start());
        for (long ran = 0; install.Running && ran < 2_000_000_000; ran += 80_000)
        {
            board.Session.RunForCycles(80_000);
            foreach (byte b in board.Session.TakeOutput())
            {
                byte[] reply = install.OnReceived(b);
                if (reply.Length > 0) board.Session.Send(reply);
            }
        }
        Assert.True(install.Done, install.Error);
        var fs = new BoardFileSystem(board.Session.CardSnapshot());
        Assert.Equal(new[] { "bin/df", "bin/ls", "bin/pwd" }, fs.Files.Select(f => f.Name).Order());
        Assert.All(programs, p => Assert.Equal(p.Result.Image, fs.Read("bin/" + p.Name)));
    }

    [Fact]
    public void UsrHasTheBenchmarksInIntegerBasic()
    {
        // Install /usr puts the five regular benchmarks in Integer BASIC in /usr/src/int
        var paths = UsrFiles.Find().Select(f => f.Path).Where(p => p.StartsWith("/usr/src/int/", StringComparison.Ordinal));
        Assert.Equal(new[] { "/usr/src/int/crunch.int", "/usr/src/int/fibo.int", "/usr/src/int/mandelbrot.int", "/usr/src/int/nrl.int", "/usr/src/int/sieve.int" }, paths);
        Assert.Contains("/usr/src/int", UsrFiles.Folders);
    }

    [Fact]
    public void UsrHasThePascalBenchmarksAndRuntime()
    {
        // Install /usr puts Ken's Pascal benchmarks in /usr/src/pas (lower case, LF line ends)
        // and the Pascal runtime in /usr/include/pas
        var files = UsrFiles.Find();
        var sources = files.Where(f => f.Path.StartsWith("/usr/src/pas/", StringComparison.Ordinal)).ToList();
        Assert.Equal(new[] { "/usr/src/pas/crunch.pas", "/usr/src/pas/fibo.pas", "/usr/src/pas/mandel.pas", "/usr/src/pas/nrl.pas",
                             "/usr/src/pas/nrlr.pas", "/usr/src/pas/nrlw.pas", "/usr/src/pas/sieve.pas" }, sources.Select(f => f.Path));
        Assert.All(sources, f => Assert.DoesNotContain((byte)'\r', f.Data));
        Assert.Equal(new[] { "/usr/include/pas/pedit.asm", "/usr/include/pas/pfile.asm", "/usr/include/pas/pframe.asm", "/usr/include/pas/plocal.asm", "/usr/include/pas/pmath.asm", "/usr/include/pas/pnum.asm", "/usr/include/pas/povl.asm", "/usr/include/pas/pread.asm", "/usr/include/pas/preal.asm", "/usr/include/pas/pruntime.asm", "/usr/include/pas/pscale.asm", "/usr/include/pas/pset.asm", "/usr/include/pas/pstr.asm", "/usr/include/pas/psys.asm" },
                     files.Where(f => f.Path.StartsWith("/usr/include/pas/", StringComparison.Ordinal)).Select(f => f.Path));
        Assert.Contains("/usr/src/pas", UsrFiles.Folders);
        Assert.Contains("/usr/include/pas", UsrFiles.Folders);
    }

    [Fact]
    public void UsrHasTheFolioSamples()
    {
        // Install /usr puts the Folio programs in /usr/src/folio (lower case, LF line ends), for folio's load
        var sources = UsrFiles.Find().Where(f => f.Path.StartsWith("/usr/src/folio/", StringComparison.Ordinal)).ToList();
        Assert.Equal(new[] { "/usr/src/folio/crunch.fol", "/usr/src/folio/fibo.fol", "/usr/src/folio/mandel.fol", "/usr/src/folio/sieve.fol", "/usr/src/folio/tasks.fol" },
                     sources.Select(f => f.Path));
        Assert.All(sources, f => Assert.DoesNotContain((byte)'\r', f.Data));
        Assert.Contains("/usr/src/folio", UsrFiles.Folders);
    }

    [Fact]
    public void UsrHasNoHopperSources()
    {
        // the Hopper compiler is the IDE's: no library, samples or Hopper Assembly on the board
        var files = UsrFiles.Find();
        Assert.DoesNotContain(files, f => f.Path.EndsWith(".hs", StringComparison.Ordinal) || f.Path.EndsWith(".hsa", StringComparison.Ordinal));
        Assert.DoesNotContain(UsrFiles.Folders, f => f.Contains("hopper", StringComparison.Ordinal) || f.EndsWith("hasm", StringComparison.Ordinal));
    }

}
