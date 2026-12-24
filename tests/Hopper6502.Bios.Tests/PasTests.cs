using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// pas, the Pascal compiler (Applets/Pascal/Docs/Pas.md), on the emulated v2 board at 14 MHz. The
/// card is set up as Install /bin and Install /usr leave it: pas and asm in /bin, the units asm
/// uses in /usr/include (the C runtime's and the Pascal runtime's among them) and the Pascal
/// benchmarks in /usr/src/pas. Each benchmark is Ken's listing unchanged (Applets/Pascal/Samples):
/// pas compiles it there, chains to asm, and the program runs; it must print what the listing
/// does and be no more than 10% slower than its figure in Benchmarks/README.md.
/// </summary>
public class PasTests
{
    private const double Hz = HopperSbcV2.FastClockHz;
    private readonly ITestOutputHelper log;

    public PasTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The cycles in Benchmarks/README.md ("Pascal"), from the Enter after the name to the next prompt.</summary>
    internal static class Recorded
    {
        public const long Sieve = 11_405_713;
        public const long Fibo = 801_540;
        public const long Mandelbrot = 37_111_439;
        public const long Nrl = 1_267_091;
        public const long Crunch = 27_329_849;
        public const long Nrlw = 615_773;
        public const long Nrlr = 10_868_793;
    }

    /// <summary>A card with pas and asm in /bin, /usr/include as Install /usr fills it, the samples in /usr/src/pas, and these files.</summary>
    internal static BiosMachine Board(params (string Path, string Text)[] files) => Board(null, files);

    /// <summary>As <see cref="Board((string, string)[])"/>, with more done to the card before boot if given.</summary>
    internal static BiosMachine Board(Action<CfDisk>? prepare, params (string Path, string Text)[] files)
    {
        var m = new BiosMachine(boot: false);
        Builds.Install(m.Disk, "pas", "Pascal/pas.asm");
        Builds.Install(m.Disk, "asm", "Asm/asm.asm");
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c", "usr/include/pas", "usr/src", "usr/src/pas" })
            m.Disk.MakeFolder(folder);
        Copy(m, "Applets/System", "*.asm", "usr/include/system");
        Copy(m, "Interface", "*.asm", "usr/include/interface");
        Copy(m, "Applets/C/Runtime", "*.asm", "usr/include/c");
        Copy(m, "Applets/Pascal/Runtime", "*.asm", "usr/include/pas");
        Copy(m, "Applets/Pascal/Samples", "*.PAS", "usr/src/pas");
        foreach (var (path, text) in files)
            m.Disk.Write(path, System.Text.Encoding.ASCII.GetBytes(text), false);
        prepare?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    /// <summary>Copies a repository folder's files onto the card with lower-case names and LF line ends, as Install /usr does.</summary>
    private static void Copy(BiosMachine m, string repoFolder, string pattern, string diskFolder)
    {
        foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), pattern).OrderBy(f => f, StringComparer.Ordinal))
        {
            string name = Path.GetFileName(file).ToLowerInvariant();
            if (name.Length > 15 && name.EndsWith(".asm")) name = name[..^4];
            byte[] data = File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray();
            if (name.Length > 15 || data.Length > 0x7FFF) continue;
            m.Disk.Write(diskFolder + "/" + name, data, false);
        }
    }

    /// <summary>
    /// Compiles "name" with pas in /usr/src/pas (pas chains to asm); returns what they printed.
    /// -k keeps name.asm for the tests that read it (<paramref name="options"/> "" leaves it off).
    /// </summary>
    private string Compile(BiosMachine m, string name, string options = "-k ")
    {
        m.Command("cd /usr/src/pas");
        string text = (m.Command("pas " + options + name, 8_000_000_000) + m.FollowChain()).Replace("\r", "");
        log.WriteLine($"$ pas {name}\n{text}");
        if (text.Contains("Wrote ")) Assert.DoesNotMatch("(?m)^file not found\\s*$", text);   // pas.001 not beside pas as typed is no error
        return text;
    }

    /// <summary>Builds "name" with pas and asm on the board, runs it and checks its cycles; returns its output without CRs.</summary>
    private string Run(string name, long recorded)
    {
        var m = Board();
        string built = Compile(m, name);
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == $"/usr/src/pas/{name}"), built);
        m.Mark();
        m.Type(name + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
        long cycles = m.LastMatchCycle - start;
        log.WriteLine(text);
        log.WriteLine($"{name} (Pascal): {cycles:N0} cycles, {cycles / Hz:F2} s at 14.7456 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"{name}: {cycles} cycles, recorded {recorded}");
        m.Disk.Check();
        return text;
    }

    [Fact]
    public void Sieve() => Assert.Equal("10 iterations\n1899 primes\n", Run("sieve", Recorded.Sieve));

    [Fact]
    public void Fibo() => Assert.Equal("Fibo (16) = 987\n", Run("fibo", Recorded.Fibo));

    [Fact]
    public void Mandelbrot() => Assert.Equal(RegularBenchmarkTests.MandelbrotPicture(), Run("mandel", Recorded.Mandelbrot));

    /// <summary>Ken's NRL: the sum a longint.</summary>
    [Fact]
    public void Nrl() => Assert.Equal("..........500500\n", Run("nrl", Recorded.Nrl));

    [Fact]
    public void InterfaceAge() =>
        Assert.Equal("Starting:\n" + RegularBenchmarkTests.CruncherNumbers() + "\x07\nFinished.\n", Run("crunch", Recorded.Crunch));

    /// <summary>NRL as Turbo Pascal 3 would have it: the sum in two integers.</summary>
    [Fact]
    public void NrlWords() => Assert.Equal("..........500500\n", Run("nrlw", Recorded.Nrlw));

    /// <summary>NRL as Turbo Pascal 3 would have it: the sum a real, written s:6:0.</summary>
    [Fact]
    public void NrlReal() => Assert.Equal("..........500500\n", Run("nrlr", Recorded.Nrlr));

    /// <summary>
    /// tests/TestData/Pascal/features.pas: constants, a typed string constant, arrays of integers
    /// and of chars (a negative low bound), procedures and functions with parameters, recursion
    /// into a longint, for to and downto, repeat, while, and / or / not as branches and as
    /// values, div and mod, the builtins, longint and real arithmetic, and Write's field widths.
    /// </summary>
    [Fact]
    public void Features()
    {
        var m = Board(("usr/src/pas/features.pas", File.ReadAllText(TestPaths.TestData("Pascal/features.pas")).Replace("\r", "")));
        string built = Compile(m, "features");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/features"), built);
        string text = m.Command("features", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "Hello 10\n" +
            "25 16 9 4 1 \n" +
            "3,-4 42 9 -7\n" +
            "3628800\n" +
            "B66 C b\n" +
            "TRUE FALSE FALSE TRUE\n" +
            "12 3 0 -3 FALSE 5 36\n" +
            "300007 300 7\n" +
            "ok1\n" +
            "ok2\n" +
            "105\n" +
            "    1|  x|  TRUE|  100000\n" +
            "  1024.0 341.333\n" +
            "klmno\n" +
            "TRUE 22\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/varcase.pas: var parameters (globals, locals, array elements of
    /// integers and chars, a var parameter passed on) and case (values, lists, ranges, negative
    /// labels, chars, a selector worked out, else with two statements).
    /// </summary>
    [Fact]
    public void VarParametersAndCase()
    {
        var m = Board(("usr/src/pas/varcase.pas", File.ReadAllText(TestPaths.TestData("Pascal/varcase.pas")).Replace("\r", "")));
        string built = Compile(m, "varcase");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/varcase"), built);
        string text = m.Command("varcase", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "4 3\n" +
            "28\n" +
            "987\n" +
            "QZ\n" +
            "2 1\n" +
            "40 40 10 20 20 30 30 30 50 50 40 50\n" +
            "BC\n" +
            "fifty-six\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/strings.pas: string and string[n] variables, a string constant and
    /// a typed one, :=, + (with chars), Length, Copy, Pos, Concat, s[i] read and written, the
    /// relations, var string parameters (whole and by element), a store that does not fit, and
    /// Write with a width.
    /// </summary>
    [Fact]
    public void Strings()
    {
        var m = Board(("usr/src/pas/strings.pas", File.ReadAllText(TestPaths.TestData("Pascal/strings.pas")).Replace("\r", "")));
        string built = Compile(m, "strings");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/strings"), built);
        string text = m.Command("strings", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "Hello, world 12\n" +
            "Hello|5\n" +
            "world|Helrld\n" +
            "8 0 6 0\n" +
            "eJello, world\n" +
            "JELLO, WORLD\n" +
            "[Hello]\n" +
            "Hello there!\n" +
            "equal\n" +
            "differ\n" +
            "less\n" +
            "greater\n" +
            "le\n" +
            "ge false\n" +
            "abc3c\n" +
            "xyz12345\n" +
            "12345:   12345:\n" +
            "3\n", text);
    }

    /// <summary>
    /// Y loops (Pas.md, Pointer loops): for loops over an array of bytes to a constant, whose
    /// statements keep Y, index [p], Y and step with INY. Across several pages, from a negative
    /// low bound, reading the variable or not, one pass, none, and the variable after the loop.
    /// </summary>
    [Fact]
    public void YLoops()
    {
        const string source =
            "program YL;\n" +
            "var i, s, t : integer;\n  a : array[-3..700] of boolean;\n" +
            "begin\n" +
            "  for i := -3 to 700 do a[i] := i > 300;\n" +
            "  s := 0;\n" +
            "  for i := 5 to 650 do if a[i] then s := s + 1;\n" +
            "  for i := 400 to 400 do a[i] := false;\n" +
            "  for i := 500 to 499 do a[i] := false;\n" +
            "  t := 0;\n" +
            "  for i := -3 to 700 do if a[i] then t := t + 1;\n" +
            "  WriteLn(s, ' ', t, ' ', i, ' ', a[399], a[400], a[401], a[-3])\n" +
            "end.\n";
        var m = Board(("usr/src/pas/yl.pas", source));
        string built = Compile(m, "yl");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/yl"), built);
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/yl.asm"));
        Assert.Contains("], Y", asm);
        Assert.Contains("INY", asm);
        string text = m.Command("yl", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal("350 399 700 TRUEFALSETRUEFALSE\n", text);
    }

    /// <summary>
    /// div and mod, integer and longint, signed, against C#: sums over dividends from small to
    /// near the type's end and divisors on both sides of 256 (both truncate toward zero; mod has
    /// the dividend's sign, as Turbo Pascal). Integer arithmetic wraps at 16 bits, longint at 32.
    /// </summary>
    [Fact]
    public void DivAndMod()
    {
        const string source =
            "program DivMod;\n" +
            "var a, i, j : integer;\n  s, t, l, m, n : longint;\n" +
            "begin\n" +
            "  s := 0;\n" +
            "  t := 0;\n" +
            "  for a := -20 to 20 do\n" +
            "    for j := -300 to 300 do\n" +
            "      if j <> 0 then\n" +
            "      begin\n" +
            "        i := a * 50 + 3;\n" +
            "        s := s + ((i div j) * 31 + (i mod j));\n" +
            "        i := a * 1600 + 7;\n" +
            "        s := s + ((i div j) * 31 + (i mod j));\n" +
            "        l := a;\n" +
            "        l := l * 98765 + 13;\n" +
            "        m := j;\n" +
            "        n := m * 4099;\n" +
            "        t := t + (l div m) + (l mod m) + (l div n) + (l mod n)\n" +
            "      end;\n" +
            "  WriteLn(s, ' ', t);\n" +
            "  i := 32767; j := 7; WriteLn(i div j, ' ', i mod j);\n" +
            "  i := -32768; j := 7; WriteLn(i div j, ' ', i mod j);\n" +
            "  i := -32768; j := 256; WriteLn(i div j, ' ', i mod j);\n" +
            "  i := 32767; j := -32768; WriteLn(i div j, ' ', i mod j);\n" +
            "  l := 2147483647; m := 65536; WriteLn(l div m, ' ', l mod m);\n" +
            "  l := -2147483647; m := 3; WriteLn(l div m, ' ', l mod m);\n" +
            "  l := -256; m := -65536; WriteLn(Abs(l), ' ', Abs(m), '|', l:8, '|', m:9, '|')\n" +
            "end.\n";
        long s = 0;
        int t = 0;
        for (int a = -20; a <= 20; a++)
            for (int j = -300; j <= 300; j++)
            {
                if (j == 0) continue;
                foreach (int i in new[] { a * 50 + 3, a * 1600 + 7 })
                    s += (short)((short)((short)(i / j) * 31) + (short)(i % j));
                int l = a * 98765 + 13, m = j, n = m * 4099;
                unchecked { t = t + l / m + l % m + l / n + l % n; }
            }
        string expected = $"{(int)s} {t}\n" +
                          $"{32767 / 7} {32767 % 7}\n" +
                          $"{-32768 / 7} {-32768 % 7}\n" +
                          $"{-32768 / 256} {-32768 % 256}\n" +
                          $"{32767 / -32768} {32767 % -32768}\n" +
                          $"{2147483647 / 65536} {2147483647 % 65536}\n" +
                          $"{-2147483647 / 3} {-2147483647 % 3}\n" +
                          "256 65536|    -256|   -65536|\n";

        var board = Board(("usr/src/pas/divmod.pas", source));
        string built = Compile(board, "divmod");
        Assert.True(board.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/divmod"), built);
        string text = board.Command("divmod", 4_000_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(expected, text);
    }

    /// <summary>
    /// tests/TestData/Pascal/records.pas: a type section (a record, another name for it, an array
    /// type, an alias of integer), record variables, an array of records and one of an unnamed
    /// record type, fields of integer, char, longint, boolean and real, whole-record copies, var
    /// record parameters, and a field passed as a var integer.
    /// </summary>
    [Fact]
    public void Records()
    {
        var m = Board(("usr/src/pas/records.pas", File.ReadAllText(TestPaths.TestData("Pascal/records.pas")).Replace("\r", "")));
        string built = Compile(m, "records");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/records"), built);
        string text = m.Command("records", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "P(3,4)\n" +
            "Q(13,24)\n" +
            "R(13,24)\n" +
            "a(10,-1)\n" +
            "P(3,4)\n" +
            "c(30,-3)\n" +
            "d(40,-4)\n" +
            "c(31,-2)\n" +
            "140 104\n" +
            "100000 TRUE FALSE  2.5 300000\n" +
            "14\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/forward.pas: forward functions and procedures (the body without its
    /// parameters, mutual recursion), shl and shr by constants (inline) and by variables
    /// (PRuntime), worked out when compiling, and a packed array.
    /// </summary>
    [Fact]
    public void ForwardShiftsPacked()
    {
        var m = Board(("usr/src/pas/forward.pas", File.ReadAllText(TestPaths.TestData("Pascal/forward.pas")).Replace("\r", "")));
        string built = Compile(m, "forward");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/forward"), built);
        string text = m.Command("forward", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "TRUE TRUE FALSE\n" +
            "21 42\n" +
            "16 32 40 15 0 2560 125\n" +
            "5 0 0 1 13312 18\n" +
            "81 80 2592 2\n" +
            "edcb\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/enums.pas: enumerated types (named and unnamed), Ord, Succ, Pred and
    /// the relations on them, an enumeration as a for variable, a parameter, a function's result
    /// and a case selector, subranges (of integers, chars and an enumeration) as types and as
    /// array indexes, and arrays indexed by an enumeration, char and boolean.
    /// </summary>
    [Fact]
    public void EnumsAndSubranges()
    {
        var m = Board(("usr/src/pas/enums.pas", File.ReadAllText(TestPaths.TestData("Pascal/enums.pas")).Replace("\r", "")));
        string built = Compile(m, "enums");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/enums"), built);
        string text = m.Command("enums", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "1 2 3 TRUE FALSE TRUE\n" +
            "0 10 20 30\n" +
            "1 11 22 32 0\n" +
            "red\n" +
            "9 81\n" +
            "TRUE FALSE FALSE\n" +
            "78\n" +
            "rg 1\n" +
            "fast 2\n" +
            "8 QR\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/data.pas: more globals than zero page holds. The first 16 arrays,
    /// records and strings get a pointer in zero page; the rest of them, and the scalars once
    /// zero page is full, are in the data area (PRuntime.Claim): arrays read in for and while
    /// loops and passed by element, scalars read, written and passed as var, records copied
    /// and passed as var, strings, and an array of records and one of chars.
    /// </summary>
    [Fact]
    public void DataArea()
    {
        var m = Board(("usr/src/pas/data.pas", File.ReadAllText(TestPaths.TestData("Pascal/data.pas")).Replace("\r", "")));
        string built = Compile(m, "data");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/data"), built);
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/data.asm"));
        Assert.Contains("PRuntime.Claim();", asm);
        string text = m.Command("data", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "10 30 4 175\n" +
            "118 79 176 106 300079\n" +
            "3 13 q 4 17\n" +
            "Jello|hello, world|12 8\n" +
            "afk TRUE\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/struct.pas: arrays and records of anything (Desig): an array of
    /// arrays ([i, j] and [i][j]), a record with a packed array of char, a record, an array of
    /// longints and a variant part in it, an array of those records, whole copies of arrays and
    /// records, an array and a record by value (a copy) and by var, and a routine's own array
    /// of records and record.
    /// </summary>
    [Fact]
    public void Structures()
    {
        var m = Board(("usr/src/pas/struct.pas", File.ReadAllText(TestPaths.TestData("Pascal/struct.pas")).Replace("\r", "")));
        string built = Compile(m, "struct");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/struct"), built);
        string text = m.Command("struct", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "111 134 123\n" +
            "1343 -5 122\n" +
            "60\n" +
            "ad 7 42 300000 1 513 z\n" +
            "ad 7 42 300000 2 \x01\x02\n" +
            "7 43 42 1 2\n" +
            "400000\n" +
            "4 16 25 20\n", text);
    }

    /// <summary>
    /// {$S+} (small code): struct.pas and a recursive function give the same output as without it,
    /// through PFrame's calls, in less code.
    /// </summary>
    [Fact]
    public void SmallCode()
    {
        string source = File.ReadAllText(TestPaths.TestData("Pascal/struct.pas")).Replace("\r", "");
        const string fibo = "program F;\nfunction Fibo(n : integer) : integer;\nbegin\n  if n <= 1 then Fibo := n else Fibo := Fibo(n - 1) + Fibo(n - 2)\nend;\nbegin\n  WriteLn(Fibo(16))\nend.\n";
        var m = Board(("usr/src/pas/fast.pas", source), ("usr/src/pas/small.pas", "{$S+}" + source),
            ("usr/src/pas/fib.pas", "{$S+}\n" + fibo));
        foreach (string name in new[] { "fast", "small", "fib" })
            Assert.True(Compile(m, name).Contains(name + ": "), name);
        Assert.Contains("PFrame.", System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/small.asm")));
        Assert.DoesNotContain("pframe", System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/fast.asm")));
        int fast = m.Disk.Read("usr/src/pas/fast").Length, small = m.Disk.Read("usr/src/pas/small").Length;
        log.WriteLine($"struct.pas: {fast} bytes, {small} with {{$S+}}");
        Assert.True(small < fast * 95 / 100, $"{small} against {fast}");
        Assert.Equal(m.Command("fast", 200_000_000).Replace("\r", ""), m.Command("small", 200_000_000).Replace("\r", ""));
        Assert.Equal("987\n", m.Command("fib", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// tests/TestData/Pascal/pointers.pas: a pointer type before its record (^Node), New, nil, a
    /// linked list built in a routine and walked (p^.next^.val), Dispose of a node in its
    /// middle, Mark and Release, a pointer to an integer, and with: on p^ in a routine (its
    /// address kept in the frame), on a record, and on p^ in the program's statements.
    /// </summary>
    [Fact]
    public void PointersAndWith()
    {
        var m = Board(("usr/src/pas/pointers.pas", File.ReadAllText(TestPaths.TestData("Pascal/pointers.pas")).Replace("\r", "")));
        string built = Compile(m, "pointers");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/pointers"), built);
        string text = m.Command("pointers", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "15 5 4 fxe\n" +
            "11\n" +
            "15\n" +
            "1235\n" +
            "11 TRUE TRUE\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/nested.pas: routines that use outer routines' variables (locals,
    /// value and var parameters, an array) two levels out, through the display, also in a
    /// recursion (Fact's Below); and for over a routine's own integer and char variables
    /// (to, downto, a limit worked out once, a loop that does not run, nested loops).
    /// </summary>
    [Fact]
    public void NestedAndFor()
    {
        var m = Board(("usr/src/pas/nested.pas", File.ReadAllText(TestPaths.TestData("Pascal/nested.pas")).Replace("\r", "")));
        string built = Compile(m, "nested");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/nested"), built);
        string text = m.Command("nested", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "6328 5\n" +
            "5040\n" +
            "20 4 abcde 30\n" +
            "14950\n" +
            "xyz\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/sets.pas: sets of an enumeration, of char and of 0..15 (their
    /// sizes), [a, b..c] and [], + - *, in (as a condition, under not, as a value, out of range),
    /// = <> <= >=, sets as value parameters (an expression passed), a set in a record.
    /// </summary>
    [Fact]
    public void Sets()
    {
        var m = Board(("usr/src/pas/sets.pas", File.ReadAllText(TestPaths.TestData("Pascal/sets.pas")).Replace("\r", "")));
        string built = Compile(m, "sets");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/sets"), built);
        string text = m.Command("sets", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "23456\n" +
            "5 0 3 2\n" +
            "+!\n" +
            "-!\n" +
            "-.\n" +
            "63\n" +
            "19 FALSE FALSE\n" +
            "023456\n" +
            "TRUE TRUE TRUE FALSE TRUE TRUE\n" +
            "ok\n", text);
    }

    /// <summary>
    /// Mem[address] read and written (TP3's, a byte as an integer; a value's low byte is stored,
    /// a char too), and Millis, the board's milliseconds since it started (GIBL's gaps).
    /// </summary>
    [Fact]
    public void MemAndMillis()
    {
        var m = Board(("usr/src/pas/memt.pas",
            "program MemT;\nvar a, i : integer; t0, t1 : longint;\nbegin\n" +
            "  a := $C000;\n" +
            "  for i := 0 to 9 do Mem[a + i] := i * 3;\n" +
            "  WriteLn(Mem[a + 4], ' ', Mem[a] + Mem[a + 9], ' ', Mem[$C002]);\n" +
            "  Mem[a] := 300;\n" +
            "  Mem[a + 1] := 'Z';\n" +
            "  WriteLn(Mem[a], ' ', Chr(Mem[a + 1]));\n" +
            "  t0 := Millis;\n" +
            "  for i := 1 to 3000 do a := a + 1;\n" +
            "  t1 := Millis;\n" +
            "  WriteLn(t1 > t0, ' ', t0 >= 0)\n" +
            "end.\n"));
        string built = Compile(m, "memt");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/memt"), built);
        Assert.Equal("12 27 6\n44 Z\nTRUE TRUE\n", m.Command("memt", 200_000_000).Replace("\r", ""));
        Assert.Equal(44, m.Sbc.PeekRam(0xC000));
    }

    /// <summary>
    /// KeyPressed and Read(Kbd, c) (TP3's, GIBL's gap 4): the program waits for a key without
    /// reading it, then reads keys that are not shown.
    /// </summary>
    [Fact]
    public void KeyPressedAndKbd()
    {
        var m = Board(("usr/src/pas/keys.pas",
            "program Keys;\nvar c, d : char; waited : boolean;\nbegin\n  WriteLn('wait');\n  waited := false;\n" +
            "  while not KeyPressed do waited := true;\n" +
            "  Read(Kbd, c, d);\n" +
            "  WriteLn('got ', c, d, ' ', waited, ' ', KeyPressed)\nend.\n"));
        string built = Compile(m, "keys");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/keys"), built);
        m.Mark();
        m.Type("keys\r");
        m.WaitFor("wait", 50_000_000);
        m.Run(5_000_000);                                   // it waits
        m.Type("xY");
        string text = m.WaitFor("$ ", 100_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.StartsWith("\ngot xY TRUE FALSE\n", text);   // the keys were not shown
    }

    /// <summary>ParamCount and ParamStr (TP3's, GIBL's gap 5): the command line's words.</summary>
    [Fact]
    public void ParamCountAndParamStr()
    {
        var m = Board(("usr/src/pas/par.pas",
            "program Par;\nvar s : string[20]; i : integer;\nbegin\n  WriteLn(ParamCount);\n" +
            "  for i := 0 to ParamCount do WriteLn(i, ' ', ParamStr(i));\n" +
            "  s := ParamStr(2);\n  WriteLn(Length(s), ' [', ParamStr(9), ']')\nend.\n"));
        string built = Compile(m, "par");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/par"), built);
        Assert.Equal("2\n0 par\n1 alpha\n2 beta\n4 []\n", m.Command("par alpha beta", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// {$I-} and IOResult (TP3's, GIBL's gap 6): a Reset of a file that is not there is kept for
    /// IOResult instead of stopping the program; IOResult clears it; {$I+} checks again.
    /// </summary>
    [Fact]
    public void IoChecksOff()
    {
        var m = Board(("usr/src/pas/io.pas",
            "program Io;\nvar f : text; e : integer; c : char;\nbegin\n" +
            "  Assign(f, 'none.txt');\n  {$I-}\n  Reset(f);\n  {$I+}\n  e := IOResult;\n  WriteLn(e, ' ', IOResult);\n" +
            "  Assign(f, 'ok.txt');\n  Rewrite(f);\n  WriteLn(f, 'hi');\n  Close(f);\n" +
            "  {$I-} Reset(f); {$I+}\n  WriteLn(IOResult);\n  Read(f, c);\n  WriteLn(c);\n" +
            "  Assign(f, 'none.txt');\n  Reset(f);\n  WriteLn('not here')\nend.\n"));
        string built = Compile(m, "io");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/io"), built);
        string text = m.Command("io", 200_000_000).Replace("\r", "");
        Assert.StartsWith("1 0\n0\nh\n", text);
        Assert.DoesNotContain("not here", text);            // {$I+} again: it stops
    }

    /// <summary>
    /// Exit leaves a procedure, a function (with its value) and the program; Break leaves the
    /// innermost while, repeat, for (integer and char) and a loop over an array (no pointer then);
    /// Halt ends the program.
    /// </summary>
    [Fact]
    public void ExitBreakHalt()
    {
        var m = Board(("usr/src/pas/way.pas",
            "program Way;\nvar i, j, n : integer; c : char; a : array[1..10] of char;\n" +
            "procedure P(k : integer);\nbegin\n  if k > 2 then Exit;\n  Write('p', k, ' ')\nend;\n" +
            "function F(k : integer) : integer;\nbegin\n  F := k * 10;\n  if k > 2 then Exit;\n  F := k\nend;\n" +
            "begin\n  P(1); P(3); WriteLn(F(2), ' ', F(5));\n" +
            "  i := 0;\n  while true do begin i := i + 1; if i = 4 then Break end;\n  WriteLn('w', i);\n" +
            "  i := 0;\n  repeat i := i + 1; if i = 6 then Break until i > 100;\n  WriteLn('r', i);\n" +
            "  n := 0;\n  for i := 1 to 10 do begin\n    for j := 1 to 10 do begin if j > 2 then Break; n := n + 1 end;\n" +
            "    if i = 5 then Break\n  end;\n  WriteLn('f', i, ' ', n);\n" +
            "  for c := 'a' to 'z' do if c = 'e' then Break;\n  WriteLn('c', c);\n" +
            "  for i := 1 to 10 do a[i] := 'x';\n  a[7] := 'y';\n" +
            "  for i := 1 to 10 do if a[i] = 'y' then Break;\n  WriteLn('a', i);\n" +
            "  if n = 10 then begin WriteLn('halt'); Halt end;\n  WriteLn('not here')\nend.\n"));
        string built = Compile(m, "way");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/way"), built);
        Assert.Equal("p1 2 50\nw4\nr6\nf5 10\nce\na7\nhalt\n", m.Command("way", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// {$I name} reads an include file where it stands: declarations, a routine and statements;
    /// ".pas" is added to a name without one; the line after an include is counted on. Two includes
    /// side by side, and a while whose look-ahead reaches an include, read right.
    /// </summary>
    [Fact]
    public void IncludeFiles()
    {
        var m = Board(
            ("usr/src/pas/inc.pas",
                "program Inc;\n{$I defs.inc}\n{$I more}\nvar i : integer;\nbegin\n  Show(Limit);\n  i := 0;\n" +
                "  while i < 3 do begin\n    {$I step.inc}\n  end;\n  WriteLn(i, ' ', Twice(i))\nend.\n"),
            ("usr/src/pas/defs.inc", "const Limit = 7;\nprocedure Show(n : integer);\nbegin\n  WriteLn('n=', n)\nend;\n"),
            ("usr/src/pas/more.pas", "function Twice(n : integer) : integer;\nbegin\n  Twice := n + n\nend;\n"),
            ("usr/src/pas/step.inc", "i := i + 1;\nWrite(i, ' ')\n"),
            ("usr/src/pas/bad.pas", "program Bad;\n{$I oops.inc}\nbegin\nend.\n"),
            ("usr/src/pas/oops.inc", "var x : integer;\ny : ;\n"),
            ("usr/src/pas/none.pas", "program None;\n{$I gone.inc}\nbegin\nend.\n"),
            ("usr/src/pas/deep.pas", "program Deep;\n{$I deep.inc}\nbegin\nend.\n"),
            ("usr/src/pas/deep.inc", "{$I defs.inc}\n"),
            ("usr/src/pas/after.pas", "program After;\n{$I defs.inc}\nbegin\n  Show(1);\n  x := 2\nend.\n"));
        string built = Compile(m, "inc");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/inc"), built);
        Assert.Equal("n=7\n1 2 3 3 6\n", m.Command("inc", 200_000_000).Replace("\r", ""));
        Assert.Contains("oops.inc line 2: expression expected", Compile(m, "bad"));
        Assert.Contains("line 2: cannot read include gone.inc", Compile(m, "none"));
        Assert.Contains("deep.inc line 1: not taken yet", Compile(m, "deep"));
        Assert.Contains("line 5: unknown name: X", Compile(m, "after"));   // main's lines after an include
    }

    /// <summary>
    /// A statement over several includes: a while whose look-ahead (Loops' scan) reads on through
    /// three files and comes back, and a case in the middle of them.
    /// </summary>
    [Fact]
    public void StatementAcrossIncludes()
    {
        var m = Board(
            ("usr/src/pas/across.pas", "program Across;\nvar i, n : integer;\nbegin\n  i := 0; n := 0;\n{$I w1.inc}\n{$I w2.inc}\n{$I w3.inc}\n  WriteLn(i, ' ', n)\nend.\n"),
            ("usr/src/pas/w1.inc", "  while i < 5 do\n  begin\n    i := i + 1;\n"),
            ("usr/src/pas/w2.inc", "    n := n + i;\n    case i of\n"),
            ("usr/src/pas/w3.inc", "      1: n := n + 100\n    end\n  end;\n"));
        string built = Compile(m, "across");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/across"), built);
        Assert.Equal("5 115\n", m.Command("across", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// What Pascal-P4 needs (stage 2): a local array bigger than a frame (in the data area, as Turbo
    /// Pascal 3's {$A+}); an outer routine's variable as an index into an array of records with a set;
    /// a subrange of more than 32767 values; a goto from a routine to a label of the program's
    /// statements; and Read of reals.
    /// </summary>
    [Fact]
    public void P4Stage2()
    {
        var m = Board(("usr/src/pas/p4s2.pas",
            "program P4s2;\nlabel 9;\n" +
            "type datatype = (undef, int, reel, sett); settype = set of 0..47; address = -1..2001;\n" +
            "     bit20 = -26143..26143;\n" +
            "var store : array[0..9] of record case datatype of int: (vi: integer); sett: (vs: settype) end;\n" +
            "    f : text; r : real; i : integer; b : bit20;\n" +
            "procedure Big;\nvar a : array[0..199] of integer; k : integer; s : integer;\n" +
            "begin for k := 0 to 199 do a[k] := k; s := 0; for k := 0 to 199 do s := s + a[k]; WriteLn(s) end;\n" +
            "procedure L;\nvar k : address;\n  procedure N;\n  var j : integer;\n" +
            "  begin j := 8; store[k].vi := j; WriteLn(store[k].vi) end;\nbegin k := 2; N end;\n" +
            "procedure Out(d : integer);\n  procedure Inner;\n  begin if d = 3 then begin WriteLn('out'); goto 9 end end;\n" +
            "begin Inner; Out(d + 1) end;\n" +
            "begin\n  Big; L;\n  b := -26000; WriteLn(b);\n" +
            "  Assign(f, 'nums.txt'); Rewrite(f); WriteLn(f, '1.5 -2.25e1 3E-2 +7 1234567 0.000125'); Close(f);\n" +
            "  Reset(f); for i := 1 to 6 do begin Read(f, r); WriteLn(r:0:6) end;\n" +
            "  Out(0);\n  WriteLn('not here');\n9:\n  WriteLn('end')\nend.\n"));
        string built = Compile(m, "p4s2");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/p4s2"), built);
        // the IDE's assembler takes pas's output (PRuntime.BreakSP, PRuntime.Width are public) and makes the board's bytes
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/p4s2.asm"), m.Disk.Read("usr/src/pas/p4s2"));
        Assert.Equal("19900\n8\n-26000\n1.500000\n-22.500000\n0.030000\n7.000000\n1234567.000000\n0.000125\nout\nend\n",
            m.Command("p4s2", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// A multiply by a power of two (2 to 32768, on either side) is shifts, 256 and over a byte moved
    /// first; integers and longints, negatives too.
    /// </summary>
    [Fact]
    public void MultiplyByAPowerOfTwo()
    {
        var m = Board(("usr/src/pas/pow2.pas",
            "program Pow2;\nvar i, j : integer; l : longint;\n" +
            "begin\n  i := 3; j := -5; l := 70000;\n" +
            "  WriteLn(i * 2, ' ', i * 256, ' ', 256 * j, ' ', i * 1024, ' ', j * 4096, ' ', 1 * 512);\n" +
            "  WriteLn((i + 1) * 256 + 7, ' ', i * 16384, ' ', i * 8, ' ', l * 256, ' ', l * 2);\n" +
            "  WriteLn(i shl 9, ' ', (j - 1019) shr 9)\nend.\n"));
        string built = Compile(m, "pow2");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/pow2"), built);
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/pow2.asm"), m.Disk.Read("usr/src/pas/pow2"));
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/pow2.asm"));
        Assert.DoesNotContain("Mul16", asm);
        Assert.DoesNotContain("CMath32.Mul", asm);
        Assert.Equal("6 768 -1280 3072 -20480 512\n1031 -16384 24 17920000 140000\n1536 126\n",
            m.Command("pow2", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// What Pascal-P4 needs (stage 2b): a file's buffer variable f^ with Get and Put, Trunc, widths
    /// worked out when the program runs (to the console and to a file), and output as a text
    /// argument.
    /// </summary>
    [Fact]
    public void P4Stage2b()
    {
        var m = Board(("usr/src/pas/p4s2b.pas",
            "program P4s2b;\nvar f, g : text; c : char; r : real; w : integer; a : array[1..2] of integer; s : string[5];\n" +
            "procedure Copy(var x, y : text);\nbegin\n  while not eof(x) do\n  begin\n" +
            "    if eoln(x) then c := '/' else c := x^;\n    get(x); y^ := c; put(y)\n  end\nend;\n" +
            "procedure Say(var t : text; n : integer);\nbegin WriteLn(t, 'n=', n:w) end;\n" +
            "begin\n  w := 4; a[1] := 42; a[2] := 6; s := 'hi';\n" +
            "  Assign(f, 'in.txt'); Rewrite(f); WriteLn(f, 'ab'); WriteLn(f, 'cd'); Close(f);\n" +
            "  Reset(f); WriteLn(f^); Assign(g, 'out.txt'); Rewrite(g); Copy(f, g); WriteLn(g); Close(g);\n" +
            "  Reset(g); while not eoln(g) do begin Read(g, c); Write(c) end; WriteLn;\n" +
            "  r := 79 / 10; WriteLn(Trunc(r), ' ', Trunc(-r), ' ', Trunc(3));\n" +
            "  WriteLn('[', a[1]:a[2], '][', 'x':w, '][', true:w + 2, '][', s:w, '][', 7:3, ']');\n" +
            "  Assign(f, 'w.txt'); Rewrite(f); WriteLn(f, a[1]:a[2], '|', s:w); Close(f);\n" +
            "  Reset(f); while not eoln(f) do begin Read(f, c); Write(c) end; WriteLn;\n" +
            "  Say(output, 5)\nend.\n"));
        string built = Compile(m, "p4s2b");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/p4s2b"), built);
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/p4s2b.asm"), m.Disk.Read("usr/src/pas/p4s2b"));
        Assert.Equal("a\nab/cd/\n7 -7 3\n[    42][   x][  TRUE][  hi][  7]\n    42|  hi\nn=   5\n",
            m.Command("p4s2b", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// DirEntry(folder, n) lists a folder: the current one ('') and one named by a string
    /// variable, a folder's name with '/' after it, '' past the last; asked again from 0 it starts
    /// over. IsBreak is false while no Ctrl+C came.
    /// </summary>
    [Fact]
    public void DirEntryAndIsBreak()
    {
        var m = Board(("usr/src/pas/dir.pas",
            "program Dir;\nvar n : integer; s, f : string;\n" +
            "begin\n  n := 0; s := DirEntry('', n);\n  while s <> '' do begin WriteLn(s); n := n + 1; s := DirEntry('', n) end;\n" +
            "  WriteLn(n);\n  WriteLn(DirEntry('', 0));\n  f := '/usr';\n  WriteLn(DirEntry(f, 0), ' ', DirEntry(f, 1), '.');\n" +
            "  WriteLn(DirEntry(f, 9), '.');\n  WriteLn(IsBreak)\nend.\n"));
        string built = Compile(m, "dir");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/dir"), built);
        var names = m.Disk.AllEntries().Where(f => f.Path.StartsWith("/usr/src/pas/", StringComparison.Ordinal) && f.Path.Count(c => c == '/') == 4)
            .OrderBy(f => f.Entry).Select(f => f.Name).ToList();
        var usr = m.Disk.AllEntries().Where(f => f.Path.StartsWith("/usr/", StringComparison.Ordinal) && f.Path.Count(c => c == '/') == 2)
            .OrderBy(f => f.Entry).Select(f => f.Name + (f.Folder ? "/" : "")).ToList();
        string expected = string.Concat(names.Select(n => n + "\n")) + names.Count + "\n" + names[0] + "\n" +
            usr[0] + " " + usr[1] + ".\n.\nFALSE\n";
        Assert.Equal(expected, m.Command("dir", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// A long program's statements are put off in runs (trials first); a run that comes to a label
    /// a routine goes to writes nothing of the program's strings while it is tried.
    /// </summary>
    [Fact]
    public void StringsBeforeAFarLabel()
    {
        var b = new System.Text.StringBuilder("program Far;\nlabel 1;\nvar g : integer;\nprocedure Q;\nbegin\n  if g > 1000 then goto 1\nend;\n");
        b.Append("begin\n  WriteLn('start');\n  g := 0;\n");
        for (int i = 0; i < 120; i++) b.Append($"  g := g + {i % 7};\n");
        b.Append("  Q;\n  WriteLn('ok ', g);\n1:\n  WriteLn('end')\nend.\n");
        var m = Board(("usr/src/pas/far.pas", b.ToString()));
        string built = Compile(m, "far");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/far"), built);
        int sum = Enumerable.Range(0, 120).Sum(i => i % 7);
        Assert.Equal($"start\nok {sum}\nend\n", m.Command("far", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// ReadAt(name, block, v, n) reads n bytes of a file from block * 256 into a variable (an
    /// array element here) and gives the bytes read: fewer at the end, 0 past it or with no such
    /// file; the name a string constant or a string variable.
    /// </summary>
    [Fact]
    public void ReadAtReadsBlocks()
    {
        var data = new byte[600];
        for (int i = 0; i < data.Length; i++) data[i] = (byte)(i * 7 + 3);
        var m = Board(d => d.Write("usr/src/pas/data.bin", data, false), ("usr/src/pas/ra.pas",
            "program Ra;\nvar a : array[0..299] of char; n, i : integer; f : string;\n" +
            "begin\n  n := ReadAt('data.bin', 1, a[2], 256);\n  WriteLn(n, ' ', Ord(a[2]), ' ', Ord(a[257]), ' ', Ord(a[1]));\n" +
            "  f := 'data.bin'; n := ReadAt(f, 2, a[0], 200); WriteLn(n, ' ', Ord(a[0]), ' ', Ord(a[87]));\n" +
            "  WriteLn(ReadAt(f, 3, a[0], 10), ' ', ReadAt('none', 0, a[0], 10))\nend.\n"));
        string built = Compile(m, "ra");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/ra"), built);
        Assert.Equal($"256 {data[256]} {data[511]} 0\n88 {data[512]} {data[599]}\n0 0\n", m.Command("ra", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// The scanner looks a keyword up from its first letter: kwStart and kwToken match the keywords
    /// string (alphabetical), for each letter the first keyword at or after it.
    /// </summary>
    [Fact]
    public void KeywordIndexMatchesKeywords()
    {
        string scanner = File.ReadAllText(TestPaths.Repo("Applets/Pascal/Scanner.asm"));
        string list = System.Text.RegularExpressions.Regex.Match(scanner, "const string keywords = \"([^\"]*)\";").Groups[1].Value;
        var words = list.Split("\\0").Where(w => w.Length > 0).ToList();
        Assert.True(words.Count > 30, list);
        Assert.Equal(words.OrderBy(w => w, StringComparer.Ordinal), words);
        int[] Array(string name) => System.Text.RegularExpressions.Regex.Match(scanner, $"const byte\\[\\] {name} = \\{{([^}}]*)\\}};").Groups[1].Value
            .Split(',').Select(v => int.Parse(v.Trim())).ToArray();
        int[] start = Array("kwStart"), token = Array("kwToken");
        var offsets = new List<int>();
        int o = 0;
        foreach (var w in words) { offsets.Add(o); o += w.Length + 1; }
        for (int c = 0; c < 26; c++)
        {
            int i = words.FindIndex(w => w[0] >= 'A' + c);
            if (i < 0) i = words.Count;
            Assert.Equal(i < words.Count ? offsets[i] : o, start[c]);
            Assert.Equal(32 + i, token[c]);
        }
    }

    /// <summary>
    /// A method's strings are one const string, after each other (each with its 0), a new one when
    /// a group would pass 255 bytes; code names each as (sNNNN+0xOO).
    /// </summary>
    [Fact]
    public void StringsShareAConstant()
    {
        var b = new System.Text.StringBuilder("program Strs;\nvar f : text;\nbegin\n");
        var expected = new System.Text.StringBuilder();
        for (int k = 0; k < 30; k++) { b.Append($"  WriteLn('line {k:D2} \"q\"');\n"); expected.Append($"line {k:D2} \"q\"\n"); }
        b.Append("  Assign(f, 'o.txt'); Rewrite(f); WriteLn(f, 'to a file':12); Close(f);\n");
        b.Append("  Reset(f); ReadLn(f); WriteLn('end')\nend.\n");
        expected.Append("end\n");
        var m = Board(("usr/src/pas/strs.pas", b.ToString()));
        string built = Compile(m, "strs");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/strs"), built);
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/strs.asm"));
        Assert.Equal(2, System.Text.RegularExpressions.Regex.Matches(asm, "const string s").Count);
        Assert.Contains("+0x", asm);
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/strs.asm"), m.Disk.Read("usr/src/pas/strs"));
        Assert.Equal(expected.ToString(), m.Command("strs", 200_000_000).Replace("\r", ""));
        Assert.Equal("   to a file\n", System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/o.txt")));
    }

    /// <summary>
    /// An element whose size is not a power of two (a record of 3 or 6 bytes) has its address worked
    /// out by PRuntime.ElemAt: in a global array, a routine's own array (its frame), an array
    /// reached through a var parameter and through a pointer, with negative indexes and a record
    /// in a record.
    /// </summary>
    [Fact]
    public void ElementsOfOddSize()
    {
        var m = Board(("usr/src/pas/odd.pas",
            "program Odd;\ntype r3 = record a : integer; c : char end;\n" +
            "     r6 = record x : integer; y : r3; z : char end;\n" +
            "     a3 = array[-2..9] of r3; p6 = ^a6; a6 = array[1..5] of r6;\n" +
            "var g : a3; h : a6; p : p6; i, s : integer;\n" +
            "procedure Fill(var v : a3; k : integer);\nvar j : integer;\n" +
            "begin for j := -2 to 9 do begin v[j].a := j * k; v[j].c := Chr(65 + j + 2) end end;\n" +
            "function Local(n : integer) : integer;\nvar l : a6; j, t : integer;\n" +
            "begin for j := 1 to 5 do begin l[j].x := j * n; l[j].y.a := j; l[j].z := 'q' end;\n" +
            "  t := 0; for j := 1 to 5 do t := t + l[j].x + l[j].y.a; Local := t end;\n" +
            "begin\n  Fill(g, 3); s := 0;\n  for i := -2 to 9 do s := s + g[i].a;\n" +
            "  WriteLn(s, ' ', g[-2].c, g[9].c);\n" +
            "  New(p); for i := 1 to 5 do begin p^[i].x := i; p^[i].y.c := Chr(96 + i); h[i] := p^[i] end;\n" +
            "  s := 0; for i := 1 to 5 do s := s + h[i].x * 10 + Ord(p^[i].y.c) - 96;\n" +
            "  WriteLn(s, ' ', h[5].y.c, ' ', Local(7))\nend.\n"));
        string built = Compile(m, "odd");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/odd"), built);
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/odd.asm"));
        Assert.Contains("PRuntime.ElemAt", asm);
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/odd.asm"), m.Disk.Read("usr/src/pas/odd"));
        // sum of j*3 for j = -2..9 = 3 * 42 = 126; 10*(1..5) + (1..5) = 165; 7*(1..5) + (1..5) = 120
        Assert.Equal("126 AL\n165 e 120\n", m.Command("odd", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// A long method is split: once one has written 288 lines, its further statements (runs of them
    /// in a begin ... end) go in methods of their own, dLNNNN, compiled after the routine, so asm
    /// never reads one too long; a frame's variables still reach them, and a statement a goto comes
    /// to stays where it is.
    /// </summary>
    [Fact]
    public void LongMethodsAreSplit()
    {
        var b = new System.Text.StringBuilder("program Split;\nlabel 9;\nvar s : integer; c : char;\n");
        b.Append("procedure Long(n : integer);\nvar t, k, j : integer;\nbegin\n  t := n;\n");
        for (int k = 1; k <= 100; k++) b.Append($"  if t > 30000 then t := 1 else t := t + {k};\n");
        // a case of 40 arms (the rest of its arms put off: a case of them in a method), in a loop, some arms blocks with a block in them
        b.Append("  for j := 0 to 39 do\n    case j of\n");
        for (int k = 0; k < 40; k++)
            b.Append(k % 4 == 0
                ? $"      {k}: begin t := t + {k}; if t > 0 then begin t := t - 1; t := t + 2 end end;\n"
                : $"      {k}: t := t + {k} * 2 + Ord(c) - 65;\n");   // (a char widened: Gen.Fmt keeps X)
        b.Append("    end;\n  for k := 1 to 3 do begin t := t + k end;\n  WriteLn(t)\nend;\n");
        b.Append("begin\n  s := 0; c := 'A';\n");
        for (int k = 1; k <= 150; k++) b.Append($"  s := s + {k}; if s > 30000 then s := 1;\n");
        b.Append("  Long(5);\n  if s < 0 then goto 9;\n  WriteLn('ok');\n9:\n  WriteLn(s)\nend.\n");
        var m = Board(("usr/src/pas/split.pas", b.ToString()));
        string built = Compile(m, "split");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/split"), built);
        Assert.DoesNotContain("corrupt", built);
        string[] asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/split.asm")).Replace("\r", "").Split('\n');
        Assert.Contains(asm, l => l.StartsWith("    dL"));
        int longest = 0, start = -1;
        for (int i = 0; i < asm.Length; i++)
        {
            if (asm[i].StartsWith("    ") && !asm[i].StartsWith("     ") && asm[i].EndsWith("()")) start = i;
            else if (asm[i] == "    }" && start >= 0) { longest = Math.Max(longest, i - start); start = -1; }
        }
        Assert.InRange(longest, 1, 400);
        Assert.Equal(AsmImageTests.BoardOnCard(m, "/usr/src/pas/split.asm"), m.Disk.Read("usr/src/pas/split"));
        int t = 5 + 5050;
        for (int j = 0; j < 40; j++) t += j % 4 == 0 ? j + 1 : j * 2;
        Assert.Equal($"{t + 6}\nok\n11325\n", m.Command("split", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// The names that fit: 4 routines (both overlays loaded for each) and 317 constants compile (the
    /// limit now; it moves with pas's size); far too many say so.
    /// </summary>
    [Fact]
    public void NamesAtTheLimit()
    {
        static string Source(int n)
        {
            var b = new System.Text.StringBuilder("program Lim;\nvar g : integer;\n");
            for (int r = 0; r < 4; r++) b.Append($"procedure P{r};\nbegin\n  g := g + {r}\nend;\n");
            b.Append("const\n");
            for (int i = 0; i < n; i++) b.Append($"  n{i:D4} = {i};\n");
            b.Append("procedure Q;\nbegin\n  g := n0000\nend;\nbegin\n  P0; Q\nend.\n");
            return b.ToString();
        }
        var m = Board(("usr/src/pas/lim.pas", Source(317)), ("usr/src/pas/over.pas", Source(600)));
        string built = Compile(m, "lim");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/lim"), built);
        Assert.Contains("too many names or too much data", Compile(m, "over"));
    }

    /// <summary>
    /// A typed string constant longer than one line of asm's (GIBL's): its bytes are written 16 to
    /// a line.
    /// </summary>
    [Fact]
    public void LongTypedConstant()
    {
        string text = string.Concat(Enumerable.Range(0, 15).Select(i => $"line {i:D2}. "));
        var m = Board(("usr/src/pas/longc.pas", $"program LongC;\nconst\n  s : string[200] = '{text}';\nbegin\n  WriteLn(s);\n  WriteLn(Length(s))\nend.\n"));
        string built = Compile(m, "longc");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/longc"), built);
        Assert.Equal(text + "\n" + text.Length + "\n", m.Command("longc", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// More than 256 names (P4 has some 500): 240 constants after the 36 standard names, then a record type and its
    /// fields, a pointer type, an array of records, a typed string constant, a string, a forward
    /// function with a var record parameter and a recursive one, all with entries past 255; and
    /// a routine's locals given back at its end (their memory used again).
    /// </summary>
    [Fact]
    public void ManyNames()
    {
        var source = new System.Text.StringBuilder("program Many;\nconst\n");
        for (int i = 0; i < 240; i++) source.Append($"  c{i} = {i};\n");
        source.Append(
            "  greeting : string[8] = 'hi';\n" +
            "type\n" +
            "  PNode = ^Node;\n" +
            "  Node = record val : integer; next : PNode end;\n" +
            "  Pair = record a, b : integer end;\n" +
            "var\n" +
            "  p, q : PNode;\n" +
            "  r : Pair;\n" +
            "  ps : array [1..3] of Pair;\n" +
            "  s : string[20];\n" +
            "  k : integer;\n" +
            "function Sum(var x : Pair) : integer; forward;\n" +
            "function Fact(n : integer) : integer;\n" +
            "var t : integer;\n" +
            "begin\n" +
            "  t := n;\n" +
            "  if n <= 1 then Fact := 1 else Fact := t * Fact(n - 1)\n" +
            "end;\n" +
            "function Sum;\n" +
            "begin\n" +
            "  Sum := x.a + x.b\n" +
            "end;\n" +
            "procedure Locals;\n" +
            "var l1, l2, l3, l4, l5, l6, l7, l8 : integer;\n" +
            "begin\n" +
            "  l1 := c1; l8 := c239; WriteLn(l1 + l8)\n" +
            "end;\n" +
            "begin\n" +
            "  New(p); p^.val := c123; New(q); q^.val := c7; p^.next := q;\n" +
            "  r.a := c200; r.b := c99;\n" +
            "  ps[2] := r;\n" +
            "  with ps[2] do a := a + c1;\n" +
            "  s := greeting;\n" +
            "  for k := 1 to 3 do Locals;\n" +
            "  WriteLn(p^.val, ' ', p^.next^.val, ' ', Sum(r), ' ', ps[2].a, ' ', Fact(c6), ' ', s, ' ', c239)\n" +
            "end.\n");
        var m = Board(("usr/src/pas/many.pas", source.ToString()));
        string built = Compile(m, "many");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/many"), built);
        Assert.Equal("240\n240\n240\n123 7 299 201 720 hi 239\n", m.Command("many", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// tests/TestData/Pascal/alpha.pas: packed arrays of char as names (P4's alfa): := a string
    /// of their length, passed by value (a string too), compared with each other and with a
    /// string (= <> < <= > >=), sorted; goto and labels in a function and in the program's
    /// statements (back and forward).
    /// </summary>
    [Fact]
    public void CharArraysAndGoto()
    {
        var m = Board(("usr/src/pas/alpha.pas", File.ReadAllText(TestPaths.TestData("Pascal/alpha.pas")).Replace("\r", "")));
        string built = Compile(m, "alpha");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/alpha"), built);
        string text = m.Command("alpha", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal(
            "3 4 0 TRUE TRUE TRUE FALSE\n" +
            "begin   |end     |repeat  |while   |\n" +
            "ge\n" +
            "55\n" +
            "done\n", text);
    }

    /// <summary>
    /// tests/TestData/Pascal/files.pas: text files: Assign (a string and a string variable),
    /// Rewrite, Write and WriteLn to a file (integers, chars, strings, a boolean, an array of
    /// char, widths; past the first buffer), Close, Reset, Read of integers and chars, ReadLn,
    /// Eof and Eoln; the files on the card after it.
    /// </summary>
    [Fact]
    public void TextFiles()
    {
        var m = Board(("usr/src/pas/files.pas", File.ReadAllText(TestPaths.TestData("Pascal/files.pas")).Replace("\r", "")));
        string built = Compile(m, "files");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/files"), built);
        string text = m.Command("files", 400_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal("bcdef  143 6\n5\n60   hello|hello\n", text);
        Assert.Equal("  10 b\n  20 c\n  30 d\n  40 e\n  50 f\n-7|  end|TRUE",
                     System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/nums.txt")));
        m.Disk.Check();
    }

    /// <summary>Compiles tests/TestData/Pascal's name.pas on the board and runs it; returns its output without CRs.</summary>
    private string RunTestData(string name, out BiosMachine m)
    {
        m = Board(($"usr/src/pas/{name}.pas", File.ReadAllText(TestPaths.TestData($"Pascal/{name}.pas")).Replace("\r", "")));
        string built = Compile(m, name);
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == $"/usr/src/pas/{name}"), built);
        string text = m.Command(name, 400_000_000).Replace("\r", "");
        log.WriteLine(text);
        return text;
    }

    /// <summary>
    /// tests/TestData/Pascal/editing.pas: Insert (in the middle, past the end, of itself, cut at
    /// the string's length), Delete (past the end, of nothing), Str with a width, Val with its error
    /// positions and ranges; a program long enough for statements to be put off.
    /// </summary>
    [Fact]
    public void InsertDeleteStrVal()
    {
        Assert.Equal("abc\nababc-c\nab123456789012345678 20\nhelloworld\nhello\nhello\n[]\nxyz\nxqyz\n<BCDEFG\n" +
                     "42|\n  -1234567|\n  -5|\n20000000|\n  0|\n" +
                     "123 0\n-32768 0\n7 3\n7 1\n7 5\n431 0\n-1 0\n-2147483648 0\n-2147483648 10\n-2147483648 10\n70000 0\n17 0\n1\n2\n",
                     RunTestData("editing", out _));
    }

    /// <summary>
    /// tests/TestData/Pascal/locals.pas: a routine's own strings, strings by value and string results:
    /// recursive (each call has its own), forward, through Exit, an outer routine's from the one inside
    /// it, by var, on both sides of + and a comparison; and the heap whole again after 1,000 calls.
    /// </summary>
    [Fact]
    public void StringsInRoutines()
    {
        Assert.Equal("hello abc|abc|7|9\nJeJello abc\n  eXXllo abc|\n   |\neq\n0 a**** a***\n1 a*** a**\n2 a** a*\n3 a* a\n" +
                     "fedcba\nfedcbax321-abcdef\n<q....>q..<q>\nsame\nless\nab..dcegf\nabxc92\noZtinpar!9 Zar4o\ngt\noZtinpar!! Zar!\n" +
                     "fwd Fw1\nfwd FqFqw1\nfwd FqFqqFqFqqw1\nother FqFqqFqFqqqFqFqq\nother FqFqqFqFqq\nother FqFq\n0 c* c\n" +
                     "0 c** c*\n1 c* c\nlcoloc\n<ba..> given back\n",
                     RunTestData("locals", out _));
    }

    /// <summary>
    /// tests/TestData/Pascal/strfuncs.pas: functions of a string and of a char joined and compared, in
    /// every order, the left side waiting more than one deep.
    /// </summary>
    [Fact]
    public void StringFunctionsInExpressions()
    {
        Assert.Equal("ABABzAzBCBzBzCABC\n1\n2\n3\n4\n5\nABCzq2zF1\n6\n   Az\n",
                     RunTestData("strfuncs", out _));
    }

    /// <summary>
    /// tests/TestData/Pascal/strplaces.pas: a routine's strings written to and read from a file, in
    /// Insert, Delete, Str, Val and SizeOf, two routines out, beside typed constants, and 255 long.
    /// </summary>
    [Fact]
    public void StringsInRoutinesEverywhere()
    {
        Assert.Equal("line one|places.txt   typedww\nlaces.txt   typedww<places.txtplaces.txt   typedww5770212121\nalotyped1920\n" +
                     "ge\naces.txt   typedww<<places.txtplaces.txt   typedww77770212121\nclotyped1820\nge\nplaces.txt   typedwwclotyped\n" +
                     "<<places.txtaces.txt   typedww77\n1234560\n2552556\np.l.a.c.e.s...t.x.t.\n|TRUE\n",
                     RunTestData("strplaces", out _));
    }

    /// <summary>
    /// tests/TestData/Pascal/strovl.pas: overlays with strings of their own, by value and as a result.
    /// </summary>
    [Fact]
    public void StringsInOverlays()
    {
        Assert.Equal("[ABCDEFABCDEF.]\n[ABCDEF.ABCDEF.]\nABCDEF.\n[::.]\n[:.:.]\nONETWO\n",
                     RunTestData("strovl", out _));
    }

    /// <summary>A routine's strings when the heap is full: the program says so and stops, and gives the shell back.</summary>
    [Fact]
    public void StringsOutOfMemory()
    {
        var m = Board(("usr/src/pas/deep.pas", "program Deep;\nprocedure More(n : integer);\nvar a, b, c, d, e, f : string;\n" +
                                               "begin a := 'x'; if n = 100 then WriteLn('all'); More(n + 1); end;\nbegin More(1); end.\n"));
        string built = Compile(m, "deep");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/deep"), built);
        string text = m.Command("deep", 400_000_000);
        Assert.Contains("out of memory", text);
        Assert.DoesNotContain("all", text);
        Assert.Contains("out of memory", m.Command("deep", 400_000_000));   // the shell runs it again
    }

    /// <summary>
    /// tests/TestData/Pascal/builtins.pas: Hi, Lo, Swap (of constants and variables), UpCase,
    /// SizeOf of types and variables, FillChar, Move (past 256 bytes, overlapping both ways), Random
    /// in its ranges, Delay, the screen's escape sequences and Halt(3), which fails.
    /// </summary>
    [Fact]
    public void SystemBuiltins()
    {
        Assert.Equal("2 1 258 192 -256\n2 1 259\n2411 7 21 7 5 10 10 300 42\nZA[5\nxxxe\nTRUE\nTRUE\nab****ghi\n0\n0\nAAAAA\n0 5 TRUE\n",
                     RunTestData("builtins", out var m).Split("TRUE 0.")[0]);
        string text = m.Command("builtins", 400_000_000).Replace("\r", "");
        Assert.Matches("\nTRUE 0\\.\\d\\d\\d\nTRUE\n\x1B\\[2J\x1B\\[H\x1B\\[5;10H\x1B\\[K\n$", text);
        Assert.Equal(2, m.Sbc.PeekRam(0x0642));             // the exit status: Failed (Halt of any n but 0)
    }

    /// <summary>
    /// tests/TestData/Pascal/typed.pas: typed constants of every simple type, arrays of them (of two
    /// dimensions, of chars as a string), changed as variables are, and kept between a routine's and
    /// an overlay's calls.
    /// </summary>
    [Fact]
    public void TypedConstants()
    {
        Assert.Equal("5 -2 -16384 100000 -7 x TRUE 1\n10 20 30 -1 70000 3 helloabC\n75 c 31 12 abcz\n6 6\n1:79 2:710 10ovl 11ovl 4 662\n",
                     RunTestData("typed", out _));
    }

    /// <summary>A typed constant longer than one of asm's data groups: 200 integers, each read back.</summary>
    [Fact]
    public void LongTypedArray()
    {
        int[] v = Enumerable.Range(0, 200).Select(i => i * 137 % 20011 - 10000).ToArray();
        string rows = string.Join(",\n", v.Chunk(10).Select(c => string.Join(", ", c)));
        var m = Board(("usr/src/pas/longa.pas", $"program LongA;\nconst\n  a : array[1..200] of integer = (\n{rows});\nvar i : integer;\nbegin\n  for i := 1 to 200 do WriteLn(a[i])\nend.\n"));
        string built = Compile(m, "longa");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/longa"), built);
        Assert.Equal(string.Join("\n", v) + "\n", m.Command("longa", 400_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// tests/TestData/Pascal/erase.pas: ReadLn of strings (cut at their length, an empty line) and of
    /// a longint, Rename and Erase, their errors kept under {$I-}: the program ends well after them.
    /// </summary>
    [Fact]
    public void EraseRenameAndReadLn()
    {
        Assert.Equal("[one line t]\n[two]\n-123456789 77x\n[]TRUE\none line t\n1\n1\n1\n1\nTRUE\n", RunTestData("erase", out var m));
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));             // the errors were the program's to see to
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path is "/usr/src/pas/a.txt" or "/usr/src/pas/b.txt" or "/usr/src/pas/q" or "/usr/src/pas/r1");
        m.Disk.Check();
    }

    /// <summary>ReadLn of a string, a longint, and an integer with the rest of its line, typed at the console.</summary>
    [Fact]
    public void ReadLnTyped()
    {
        var m = Board(("usr/src/pas/ask.pas",
            "program Ask;\nvar s : string[20]; n : string[5]; l : longint; i : integer;\nbegin\n" +
            "  Write('s?'); ReadLn(s); WriteLn('[', s, ']');\n  Write('l?'); ReadLn(l); WriteLn(l);\n" +
            "  Write('i?'); ReadLn(i, s); WriteLn(i, '[', s, ']');\n  Write('n?'); ReadLn(n); WriteLn('[', n, ']')\nend.\n"));
        string built = Compile(m, "ask");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/ask"), built);
        m.Mark();
        m.Type("ask\r");
        string text = "";
        foreach (string line in new[] { "Hello there", "-100000", "-12 rest", "abcdefgh" })
        {
            text += m.WaitFor("?", 200_000_000);
            m.Type(line + "\r");
        }
        text = (text + m.WaitFor("$ ", 200_000_000)).Replace("\r", "");
        log.WriteLine(text);
        foreach (string expected in new[] { "\n[Hello there]\n", "\n-100000\n", "\n-12[ rest]\n", "\n[abcde]\n" })
            Assert.Contains(expected, text);
    }

    /// <summary>
    /// tests/TestData/Pascal/reals.pas: real constants (1.5, 1E10, 2.5e-3), typed constants of reals,
    /// integers that become reals, comparisons, Round, Int, Frac, Sqrt, Str and Val of a real, reals
    /// in a text file, and reals past a longint, infinite and not a number.
    /// </summary>
    [Fact]
    public void Reals()
    {
        string[] lines =
        {
            "1.500 3.141593 2.71828   -1.5|10000000000 0.0025",
            "1.25  0.1  -2.0 300.0",
            "-3.00",
            "2.50   3.75   2.75  1.50 -1.5708",
            "7.0",
            "-3.0",
            "100000",
            "3.50",
            "eq",
            "gt",
            "lt",
            "3-30201235327677",
            "3.00  -3.00  0.0 123456.0  1000000000 -1.0 65536.0 256.0",
            "0.75  -0.75  0.5  0.0",
            "1.4142135  2.0 0.50 0.0 100000.0 1.7320508   nan  5.0",
            "[   3.142]",
            "[3.500000]",
            "-0.5",
            "3.250 0",
            "-1200.0 0",
            "-1200.0 4",
            "1",
            "3",
            "1500.00",
            "1",
            "120",
            "700000",
            "   3.1416|-1200.0000",
            "1.000000",
            "two",
            "12345678848",
            "4294967296",
            "1.5 2.25-4294967296",
            "[    10000000000] -4000000000.0| 100000002004087734272.0|   inf     nan    inf1000000015047466219876688855040",
            "0.1 -3.0 1500.0 3.75 3.5",
        };
        Assert.Equal(string.Join("\n", lines) + "\n", RunTestData("reals", out var m));
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));
    }

    /// <summary>
    /// Real constants, and Int, Frac, Sqrt and Round of them, are C#'s to the bit (a constant's scaling
    /// may be one unit in the last place out when its power of ten is large).
    /// </summary>
    [Fact]
    public void RealsToTheBit()
    {
        var random = new Random(1);
        var texts = new List<string> { "0.1", "16777217.0", "33554435.0", "0.5", "8388607.5", "4294967295", "1E38", "1E-37", "123456789.0", "32767.49" };
        while (texts.Count < 120)
            texts.Add($"{random.Next(0, 100000)}.{random.Next(0, 10000):D4}" + (random.Next(4) == 0 ? $"E{random.Next(-8, 9)}" : ""));
        string source = "program Bits;\ntype u = record case boolean of false : (r : real); true : (l : longint) end;\n" +
                        $"const a : array[1..{texts.Count}] of real = ({string.Join(",\n", texts)});\n" +
                        "var i : integer; x : u;\nbegin\n" +
                        $"  for i := 1 to {texts.Count} do\n  begin\n    x.r := a[i]; Write(x.l);\n    x.r := Int(a[i]); Write(' ', x.l);\n" +
                        "    x.r := Frac(a[i]); Write(' ', x.l);\n    x.r := Sqrt(a[i]); Write(' ', x.l);\n" +
                        "    if a[i] < 32767 then Write(' ', Round(a[i])); WriteLn\n  end\nend.\n";
        var m = Board(("usr/src/pas/bits.pas", source));
        string built = Compile(m, "bits");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/bits"), built);
        string[] got = m.Command("bits", 2_000_000_000).Replace("\r", "").TrimEnd('\n').Split('\n');
        Assert.Equal(texts.Count, got.Length);
        for (int i = 0; i < texts.Count; i++)
        {
            float exact = float.Parse(texts[i], System.Globalization.CultureInfo.InvariantCulture);
            string[] n = got[i].Split(' ');
            int bits = int.Parse(n[0]);
            int power = texts[i].Contains('E') ? 1 : 0;
            Assert.InRange(bits - BitConverter.SingleToInt32Bits(exact), -power, power);
            float v = BitConverter.Int32BitsToSingle(bits);
            Assert.Equal(BitConverter.SingleToInt32Bits(MathF.Truncate(v)), int.Parse(n[1]));
            Assert.Equal(BitConverter.SingleToInt32Bits(v - MathF.Truncate(v)), int.Parse(n[2]));
            Assert.Equal(BitConverter.SingleToInt32Bits(MathF.Sqrt(v)), int.Parse(n[3]));
            if (v < 32767) Assert.Equal((int)Math.Round((double)v, MidpointRounding.AwayFromZero), int.Parse(n[4]));
        }
    }

    /// <summary>What the builtins and typed constants do not take is said so, with its line.</summary>
    [Theory]
    [InlineData("const a : array[1..3] of integer = (1, 2);\nbegin end.", "line 2: ")]
    [InlineData("const a : array[1..2] of integer = (1, 2, 3);\nbegin end.", "line 2: ")]
    [InlineData("const a : integer = 'x';\nbegin end.", "line 2: ")]
    [InlineData("const a : integer = 1.5;\nbegin end.", "line 2: type mismatch")]
    [InlineData("var i : integer;\nbegin i := 1.5 end.", "line 3: type mismatch")]
    [InlineData("var i : integer; r : real;\nbegin r := 1; i := r end.", "line 3: type mismatch")]
    [InlineData("var a : array[1..3] of integer;\nbegin a[1.5] := 1 end.", "line 3: type mismatch")]
    [InlineData("type t = 1.5..3;\nbegin end.", "line 2: type mismatch")]
    [InlineData("var i : integer;\nbegin i := 1; case i of 1.5 : end end.", "line 3: constant expected")]
    [InlineData("var r : real;\nbegin r := 1; r := Chr(r) end.", "line 3: type mismatch")]
    [InlineData("begin Mem[1.5] := 1 end.", "line 2: type mismatch")]
    [InlineData("var r : real;\nbegin r := Round('a') end.", "line 3: type mismatch")]
    [InlineData("var r : real;\nbegin r := 5 div 1.5 end.", "line 3: type mismatch")]
    [InlineData("var r : real;\nbegin r := 1. end.", "line 3: ")]
    [InlineData("type r = record a : integer end;\nconst a : r = (a : 1);\nbegin end.", "line 3: not taken yet")]
    [InlineData("var s : string[3];\nbegin s := Insert('a', s, 1) end.", "line 3: ")]
    [InlineData("begin Hi(3) end.", "line 2: ")]
    [InlineData("type s = string[4];\nprocedure f(a : s); begin end;\nbegin f(5) end.", "line 4: type mismatch")]
    [InlineData("type s = string[4];\nfunction f : s; begin f := 5 end;\nbegin end.", "line 3: type mismatch")]
    [InlineData("type s = string[4];\nprocedure f(var a : s); begin end;\nfunction g : s; begin g := '' end;\nbegin f(g) end.", "line 5: wrong arguments")]
    [InlineData("type s = string[4];\nprocedure f; var a : array[1..3] of s; begin end;\nbegin end.", "line 3: not taken yet")]
    public void BuiltinErrors(string source, string message)
    {
        var m = Board(("usr/src/pas/bad.pas", "program Bad;\n" + source + "\n"));
        Assert.Contains(message, Compile(m, "bad"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path == "/usr/src/pas/bad");
    }

    /// <summary>An error stops the chain: pas says where and what, writes no .asm, and asm does not run.</summary>
    [Fact]
    public void AnErrorStopsTheChain()
    {
        var m = Board(("usr/src/pas/bad.pas", "program Bad;\nbegin\n  WriteLn(1);\n  Foo := 2\nend.\n"));
        string text = Compile(m, "bad");
        Assert.Contains("line 4: unknown name: FOO", text);
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));     // the exit status: Failed
        Assert.DoesNotContain("asm bad", text);
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/usr/src/pas/bad.a", StringComparison.Ordinal));
        // and pas runs again after it
        string again = Compile(m, "sieve");
        Assert.Contains("sieve: ", again);
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));        // asm's success
        Assert.DoesNotContain("$ asm", again);          // asm is chained as a quiet line
    }

    /// <summary>A source that is not there, and no source at all, are said so.</summary>
    [Fact]
    public void NoSource()
    {
        var m = Board();
        Assert.Contains("file not found: none.pas", Compile(m, "none"));
        Assert.Contains("usage: pas [-k] [-r] name", (m.Command("pas", 200_000_000)).Replace("\r", ""));
    }

    /// <summary>
    /// Ctrl+C or the NMI button stops a compiled program in each kind of loop and in a recursion
    /// (PRuntime.Break is its break handler; there is no check in its loops): it comes back to the
    /// prompt without finishing, and the shell goes on as usual.
    /// </summary>
    [Theory]
    [InlineData("while", "k := 0;\n  while k >= 0 do k := k + 1 - 1", false)]
    [InlineData("while", "k := 0;\n  while k >= 0 do k := k + 1 - 1", true)]
    [InlineData("repeat", "k := 0;\n  repeat k := k + 1 - 1 until k < 0", false)]
    [InlineData("for", "for i := 1 to 30000 do\n    for j := 1 to 30000 do k := k + 1", false)]
    [InlineData("pointer", "k := 0;\n  i := 0;\n  while k <= 10 do\n  begin\n    a[k] := true;\n    k := k + i\n  end", false)]
    [InlineData("pointer", "k := 0;\n  i := 0;\n  while k <= 10 do\n  begin\n    a[k] := true;\n    k := k + i\n  end", true)]
    [InlineData("recursion", "k := F(40)", false)]
    [InlineData("recursion", "k := F(40)", true)]
    public void ABreakStopsTheProgram(string kind, string statement, bool nmi)
    {
        string source = "program Spin;\nvar i, j, k : integer;\n  a : array[0..10] of boolean;\n" +
                        "function F(n : integer) : integer;\nbegin\n  if n < 2 then F := n else F := F(n - 1) + F(n - 2)\nend;\n" +
                        $"begin\n  WriteLn('start');\n  {statement};\n  WriteLn('done')\nend.\n";
        var m = Board(("usr/src/pas/spin.pas", source));
        string built = Compile(m, "spin");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/spin"), built);
        m.Mark();
        m.Type("spin\r");
        m.WaitFor("start", 50_000_000);
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/spin.asm"));
        Assert.Contains("STA 0x0644", asm);                 // PRuntime.Break is the break handler
        Assert.DoesNotContain("BBS0", asm);
        m.Run(20_000_000);                              // well into the loop
        if (nmi) m.Sbc.PressNmi(); else m.Type("\x03");
        string text = m.WaitFor("$ ", 50_000_000).Replace("\r", "");
        log.WriteLine($"{kind}: {text}");
        Assert.DoesNotContain("done", text);
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));         // the exit status: success
        Assert.Contains("usage: pas [-k] [-r] name", m.Command("pas", 200_000_000));
    }

    /// <summary>pas -r compiles, assembles and runs.</summary>
    [Fact]
    public void CompileAndRun()
    {
        var m = Board();
        string text = Compile(m, "-r fibo");
        Assert.Contains("Fibo (16) = 987", text);
    }

    /// <summary>
    /// pas chains "asm -d": a build leaves the program and no .asm; -k keeps it; after an assembly
    /// error (a forward heading with no body: asm's "no method") it stays, and no program is made.
    /// -r with it ("-rd") runs the program after the .asm is gone.
    /// </summary>
    [Fact]
    public void TheAsmGoesOnceTheProgramIsMade()
    {
        var m = Board(("usr/src/pas/t.pas", "program t;\nbegin\n  writeln('built')\nend.\n"),
                      ("usr/src/pas/f.pas", "program f;\nprocedure p; forward;\nbegin\n  p\nend.\n"));
        bool Has(string name) => m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/" + name);

        Assert.Contains("t: ", Compile(m, "t", ""));
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));
        Assert.True(Has("t"));
        Assert.False(Has("t.asm"));

        Assert.Contains("built", Compile(m, "-r t", ""));
        Assert.False(Has("t.asm"));

        Compile(m, "t");                                  // -k
        Assert.True(Has("t"));
        Assert.True(Has("t.asm"));

        string failed = Compile(m, "f", "");
        Assert.Contains("Wrote f.asm", failed);
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));        // Failed: asm's error
        Assert.True(Has("f.asm"));
        Assert.False(Has("f"));
        m.Disk.Check();
    }
}
