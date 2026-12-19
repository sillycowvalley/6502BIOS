using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// cc (Applets/C/CC.asm) on the v2 board: it compiles a C program to Hopper Assembly, asm
/// assembles that with the C runtime (Applets/C/Runtime, in /usr/include/c as Install /usr puts
/// it) and the program runs. The C samples and tests/TestData/C/features.c, each checked by what
/// it prints.
/// </summary>
public class CcTests
{
    private readonly ITestOutputHelper log;

    public CcTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>
    /// A board with cc and asm in /bin, /usr/include as Install /usr leaves it (System, Interface
    /// and the C runtime, in lower case) and the C file in /c, the current folder.
    /// </summary>
    internal static BiosMachine Card(string cFile, params (string Path, string Text)[] files) => Card(cFile, null, files);

    /// <summary>As <see cref="Card(string, (string, string)[])"/>, with an SSD1306 on the I2C header if given.</summary>
    internal static BiosMachine Card(string cFile, Ssd1306? oled, params (string Path, string Text)[] files) => Card(cFile, oled, null, false, files);

    /// <summary>As <see cref="Card(string, Ssd1306?, (string, string)[])"/>, with each unit's pre-built image beside it (as Install /usr sends them) if <paramref name="images"/>.</summary>
    internal static BiosMachine Card(string cFile, Ssd1306? oled, bool images, params (string Path, string Text)[] files) =>
        Card(cFile, oled, null, images, files);

    /// <summary>As <see cref="Card(string, Ssd1306?, (string, string)[])"/>, with more done to the card before boot if given.</summary>
    internal static BiosMachine Card(string cFile, Ssd1306? oled, Action<CfDisk>? prepare, params (string Path, string Text)[] files) =>
        Card(cFile, oled, prepare, false, files);

    /// <summary>The card: more done to it before boot if <paramref name="prepare"/>, the units' pre-built images if <paramref name="images"/>.</summary>
    internal static BiosMachine Card(string cFile, Ssd1306? oled, Action<CfDisk>? prepare, bool images, params (string Path, string Text)[] files)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("bin/cc2", Builds.Applet("C/CC2.asm").Image, true);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        UsrInclude(m.Disk, images, "c");
        m.Disk.Write("c/" + Path.GetFileName(cFile).ToLowerInvariant(), File.ReadAllBytes(cFile), false);
        foreach (var (path, text) in files)
            m.Disk.Write(path, Encoding.ASCII.GetBytes(text), false);
        if (oled != null) m.Sbc.I2c.Attach(oled);
        prepare?.Invoke(m.Disk);
        m.Boot();
        m.Command("cd /c");
        return m;
    }

    /// <summary>
    /// /usr/include as Install /usr leaves it: System, Interface and the C runtime in lower case,
    /// LF line ends, and with <paramref name="images"/> each pre-built image Install /usr makes (a unit
    /// of at least UnitImage.MinSource bytes) in /usr/lib, and their list (UnitImage.IndexPath).
    /// </summary>
    internal static void UsrInclude(CfDisk disk, bool images, params string[] moreFolders) => UsrInclude(disk, images, null, moreFolders);

    /// <summary>
    /// As <see cref="UsrInclude(CfDisk, bool, string[])"/>, with each source changed by <paramref name="edit"/>
    /// (its board path, its bytes) after its image was built: as if it was edited on the card.
    /// </summary>
    internal static void UsrInclude(CfDisk disk, bool images, Func<string, byte[], byte[]>? edit, params string[] moreFolders)
    {
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c" }
            .Concat(images ? new[] { "usr/lib", "usr/lib/system", "usr/lib/interface", "usr/lib/c" } : Array.Empty<string>()).Concat(moreFolders))
            disk.MakeFolder(folder);
        var listed = new List<string>();
        var later = new List<(string, byte[])>();
        void Lower(string repoFolder, string diskFolder)
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.asm").OrderBy(f => f, StringComparer.Ordinal))
            {
                string name = Path.GetFileName(file).ToLowerInvariant();
                if (name.Length > 15) name = name[..^4];
                if (name.Length > 15) continue;
                byte[] source = File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray();
                later.Add((diskFolder + "/" + name, source));
                if (images && UnitImage.WantsImage("/" + diskFolder + "/" + name, source.Length) && UnitImage.Build(file, source, UnitImage.ContextFor(file), out _) is { } image)
                {
                    later.Add((UnitImage.ImagePath("/" + diskFolder + "/" + name)![1..], image));
                    listed.Add("/" + diskFolder + "/" + name);
                }
                if (edit != null) later[later.FindIndex(x => x.Item1 == diskFolder + "/" + name)] = (diskFolder + "/" + name, edit("/" + diskFolder + "/" + name, source));
            }
        }
        Lower("Applets/System", "usr/include/system");
        Lower("Interface", "usr/include/interface");
        Lower("Applets/C/Runtime", "usr/include/c");
        if (listed.Count > 0) disk.Write(UnitImage.IndexPath[1..], UnitImage.Index(listed), false);   // first, as Install /usr puts it
        foreach (var (path, data) in later) disk.Write(path, data, false);
    }

    private static string Sample(string name) => TestPaths.Repo(Path.Combine("Applets", "C", "Samples", name));

    /// <summary>Types the command and returns everything it printed (without CRs) up to the next prompt.</summary>
    private static string Run(BiosMachine m, string command, long maxCycles = 20_000_000_000)
    {
        m.Mark();
        m.Type(command + "\r");
        m.WaitFor("\n", 50_000_000);
        string text = m.WaitFor("/c $ ", maxCycles);
        return text[..^"/c $ ".Length].Replace("\r", "");
    }

    /// <summary>
    /// Types "cc -k NAME" in /c: cc chains to "@cc2 -k NAME.c", which writes NAME.asm and chains to
    /// "@asm NAME.asm", quiet lines the shell runs without showing them; -k keeps NAME.asm for the
    /// tests that read it (<paramref name="options"/> "" leaves it off). Returns everything they
    /// printed (without CRs).
    /// </summary>
    internal static string Compile(BiosMachine m, string name, string options = "-k ")
    {
        m.Mark();
        m.Type("cc " + options + name + "\r");
        m.WaitFor("\n", 50_000_000);
        string text = m.WaitFor("/c $ ", 20_000_000_000);
        text += m.FollowChain();            // cc2 (and the asm it chains to)
        return text.Replace("\r", "");
    }

    /// <summary>cc, which chains to asm: the program NAME in /c. Returns their output.</summary>
    private string Build(BiosMachine m, string name)
    {
        string text = Compile(m, name);
        log.WriteLine(text);
        Assert.Contains("Wrote " + name + ".asm", text);
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));    // the exit status: success
        Assert.Contains(name + ": ", text);
        Assert.Contains(" bytes", text);
        return text;
    }

    [Theory]
    [InlineData("hello.c", "Hello World!\n")]
    [InlineData("if.c", "+")]
    [InlineData("Test.c", "... ... ... ")]
    [InlineData("Func.c", "Fibo(12)=144\n")]
    [InlineData("Fibo.c", "Fibo (16) = 987\n")]
    [InlineData("Loop.c", "\n10000\n")]
    [InlineData("Noel.c", "Noel's RetroLab Benchmark\n..........\n500500\n")]
    [InlineData("sieve.c", "10 iterations\n\n1899 primes\n")]
    public void Samples(string sample, string expected)
    {
        string name = Path.GetFileNameWithoutExtension(sample).ToLowerInvariant();
        var m = Card(Sample(sample));
        Build(m, name);
        string text = Run(m, "/c/" + name);
        log.WriteLine(text);
        Assert.StartsWith(expected, text);
    }

    /// <summary>
    /// dirEntry(folder, n): the names of a folder's entries (a folder's with '/'), 0 past the last;
    /// the next n carries on from the last one asked, any other starts again.
    /// </summary>
    [Fact]
    public void DirEntryListsAFolder()
    {
        const string source =
            "void main() {\n" +
            "    char* s;\n" +
            "    int n;\n" +
            "    n = 0;\n" +
            "    s = dirEntry(\"\", n);\n" +
            "    while (s != 0) {\n" +
            "        printf(\"%s\\n\", s);\n" +
            "        n++;\n" +
            "        s = dirEntry(\"\", n);\n" +
            "    }\n" +
            "    printf(\"[%s]\\n\", dirEntry(\"\", 1));\n" +
            "    printf(\"%s\\n\", dirEntry(\"/c/sub\", 0));\n" +
            "    if (dirEntry(\"/c/sub\", 1) == 0) {\n" +
            "        printf(\"end\\n\");\n" +
            "    }\n" +
            "}\n";
        var m = Card(Sample("hello.c"), null, d => { d.MakeFolder("c/sub"); d.Write("c/sub/one.txt", new byte[] { 65 }, false); },
            ("c/ls.c", source));
        Build(m, "ls");
        string text = Run(m, "/c/ls");
        log.WriteLine(text);
        Assert.Equal("hello.c\nls.c\nsub/\nls\nls.asm\n[ls.c]\none.txt\nend\n", text);
    }

    [Fact]
    public void Mandelbrot()
    {
        var m = Card(Sample("mandel.c"));
        Build(m, "mandel");
        string text = Run(m, "/c/mandel", 40_000_000_000);
        log.WriteLine(text);
        string[] rows = text.Split('\n');
        Assert.Equal(".......,,,,,,,,,,,,,,,,,,,,,'''''''''~~~==+%*O  ;;%=~~~~''''',,,,,,,,,.........", rows[1]);
        Assert.Equal(",,,,'                                                   %;+==~~'''',,,,,,,,,,,.", rows[12]);
        Assert.Equal(26, rows.Length);     // 25 rows, nothing after them
        Assert.Equal("", rows[25]);
    }

    /// <summary>
    /// Recursion (tests/TestData/C/recursion.c): one, two and three parameters (char, int,
    /// char*), each other's, in a loop, both sides of a + and arguments that are calls, with
    /// variables in zero page saved around the calls that need them, and one function in a frame.
    /// </summary>
    [Fact]
    public void Recursion()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "recursion.c")));
        Build(m, "recursion");
        string text = Run(m, "/c/recursion");
        log.WriteLine(text);
        Assert.Equal(
            "down 210\n" +
            "ack 9 44\n" +
            "fill 1070 aj\n" +
            "odd 67 even 116\n" +
            "tree 201\n" +
            "fib 233\n" +
            "big 832040\n" +
            "args 32 15\n", text);
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/recursion.asm"));
        Assert.Contains("[CRuntime.FP], Y", asm);               // big() keeps a frame
    }

    /// <summary>
    /// A recursion too deep for the 6502 stack (sum(200): 6 bytes a level) stops cleanly: a
    /// recursive function in zero page checks the stack at its start, prints "stack full" and
    /// returns from main as failed (exit status 2), and the board carries on. sum(20) fits.
    /// </summary>
    [Fact]
    public void DeepRecursionStopsWithStackFull()
    {
        const string source = "int sum(int n) {\n    if (n == 0) { return 0; }\n    return n + sum(n - 1);\n}\nvoid main() {\n    printf(\"%d\\n\", sum(20));\n    printf(\"%d\\n\", sum(200));\n    printf(\"not here\\n\");\n}\n";
        var m = Card(Sample("hello.c"), ("c/deep.c", source));
        Build(m, "deep");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/deep.asm"));
        Assert.Contains("        TSX\n        CPX #0x30\n", asm);
        Assert.Equal("210\nstack full\n", Run(m, "/c/deep"));
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));          // the exit status: Failed
        Build(m, "hello");                                  // the board carries on
        Assert.Equal("Hello World!\n", Run(m, "/c/hello"));
    }

    /// <summary>Fibo.c's fibo(): n in zero page, pushed around the first call only, the second a jump.</summary>
    [Fact]
    public void FiboKeepsItsParameterInZeroPage()
    {
        var m = Card(Sample("Fibo.c"));
        Build(m, "fibo");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/fibo.asm"));
        Assert.DoesNotContain("CRuntime.FP", asm);              // no frame
        Assert.Contains("        LDA 0x72\n        PHA\n        LDA 0x73\n        PHA\n", asm);
        Assert.Contains("        DEC 0x72\n        cfibo();\n        PLA\n        STA 0x73\n        PLA\n        STA 0x72\n", asm);
        Assert.Contains("        TSX\n        CPX #0x30\n", asm);  // room for another level?
        Assert.Contains("        JMP L00\n", asm);
        Assert.Equal("Fibo (16) = 987\n", Run(m, "/c/fibo"));
    }

    [Fact]
    public void Features()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "features.c")));
        Build(m, "features");
        string text = Run(m, "/c/features");
        log.WriteLine(text);
        Assert.Equal(
            "add 7\n" +
            "neg -3\n" +
            "nest 15\n" +
            "fold 17 18\n" +
            "scale 300000\n" +
            "upper AZ\n" +
            "count 10\n" +
            "sign -1 0 1\n" +
            "const hi ok\n" +
            "hex FF 001F 0186A0\n" +
            "mul 42 div 14 mod 2\n" +
            "ldiv 14285\n" +
            "while 9 28\n" +
            "for continue 10 36\n" +
            "buffer abcdefghijklmno\n" +
            "char c 100\n" +
            "total 5050\n" +
            "long neg -1\n" +
            "wrap -32768\n" +
            "compare 3\n" +
            "percent 100%\n" +
            "index pqrq qq\n" +
            "dec 255 65535 -1\n" +
            "shift -24 -4 -20\n" +
            "sdiv -14 -2 -14 42\n" +
            "wdiv 3 100\n" +
            "smul 132 -511\n" +
            "lmul 123456000 -864192 1000000000\n" +
            "ldiv -142857 -1 -3\n" +
            "lbig -5 -16935\n", text);
    }

    /// <summary>
    /// An int's or a char*'s shift by a constant 8 to 15 moves a byte, then shifts the rest a bit
    /// at a time (cc2's shiftTo), on positive and negative values (>> is arithmetic on an int,
    /// logical on a char*); an int's x * 2^n, n 8 to 14, on either side, is that shift (no
    /// CMath.Mul16). A long's (by 8, 12, 16, 24 and 31, and by 2^8 ... 2^30) stays as it was.
    /// Each value is C's, worked out here.
    /// </summary>
    [Fact]
    public void ShiftsByWholeBytes()
    {
        int[] ints = { 0x1234, -4660, 0x7FFF, -1, 0x80, -32768 };
        int[] longs = { 0x12345678, -0x12345678, -1, 0x80, int.MinValue };
        var c = new StringBuilder("int gi;\nlong gl;\nchar* gp;\n");
        var want = new StringBuilder();
        int f = 0;
        foreach (int v in ints)
        {
            c.Append($"void f{f++}() {{\n    gi = {v};\n    gp = {(ushort)v};\n");
            for (int n = 8; n < 16; n++)
            {
                c.Append($"    printf(\"%d %d %x\\n\", gi << {n}, gi >> {n}, gp >> {n});\n");
                int u = (ushort)v >> n;
                want.Append($"{(short)(v << n)} {(short)v >> n} {(u > 0xFF ? u.ToString("X4") : u.ToString("X2"))}\n");
            }
            foreach (int n in new[] { 8, 9, 12, 14 })
            {
                c.Append($"    printf(\"%d %d\\n\", gi * {1 << n}, {1 << n} * gi);\n");
                want.Append($"{(short)(v << n)} {(short)(v << n)}\n");
            }
            c.Append("}\n");
        }
        foreach (int v in longs)
        {
            c.Append($"void f{f++}() {{\n    gl = {(v == int.MinValue ? "0x80000000" : v.ToString())};\n");
            foreach (int n in new[] { 8, 12, 16, 24, 31 })
            {
                c.Append($"    printf(\"%ld %ld\\n\", gl << {n}, gl >> {n});\n");
                want.Append($"{v << n} {v >> n}\n");
            }
            c.Append($"}}\nvoid f{f++}() {{\n");
            foreach (int n in new[] { 8, 16, 24, 30 })
            {
                c.Append($"    printf(\"%ld %ld\\n\", gl * {1L << n}, {1L << n} * gl);\n");
                want.Append($"{v << n} {v << n}\n");
            }
            c.Append("}\n");
        }
        c.Append("void main() {\n");
        for (int i = 0; i < f; i++) c.Append($"    f{i}();\n");
        c.Append("}\n");
        string dir = Path.Combine(Path.GetTempPath(), "CcTests", "shifts");
        Directory.CreateDirectory(dir);
        string file = Path.Combine(dir, "shifts.c");
        File.WriteAllText(file, c.ToString());
        var m = Card(file);
        string built = Build(m, "shifts");
        Assert.DoesNotContain("CMath.Mul16", Encoding.ASCII.GetString(m.Disk.Read("c/shifts.asm")));
        string text = Run(m, "/c/shifts");
        Assert.Equal(want.ToString(), text);
    }

    /// <summary>
    /// tests/TestData/C/bits.c: ^ ~ << >> on char, int and long (a char's is an int), by
    /// constants (inline) and by variables (CShift.Shl16 ...), >> arithmetic on a negative value and
    /// logical on a char*, <<= and >>=, constants folded, and C's precedence for them.
    /// </summary>
    [Fact]
    public void BitsAndShifts()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "bits.c")));
        Build(m, "bits");
        string text = Run(m, "/c/bits");
        log.WriteLine(text);
        Assert.Equal(
            "xor 1DC4 12CB FF\n" +
            "cxor 55 374\n" +
            "lxor 1D3B5977 12345679\n" +
            "xorv 1DC4 0F0F\n" +
            "not -4661 -1 0 -1\n" +
            "cnot -91\n" +
            "lnot -305419897 F0F0F0F0\n" +
            "shl 2468 2340 3400 0 0\n" +
            "sshr -50 -13 -1 -1 -400\n" +
            "shr 0123 09\n" +
            "cshift 100 400 -14336 1\n" +
            "lshl 23456780 45678000 0\n" +
            "lshr 123456 -12500 -1 -1 -800000\n" +
            "fold 1024 9 16 1048576\n" +
            "vshl 1234 2468 1A00 3400 4000\n" +
            "vshr -50 -13 -1 -1 58\n" +
            "vlshl 2468ACF0 34567800 67800000\n" +
            "vlshr -50000 -391 -1 012345\n" +
            "vchar 50 1600 1024\n" +
            "assign 40 -16 24 -16 64\n" +
            "prec 24 4 1 4 5\n" +
            "bits 8\n" +
            "ptr 0C00 1800\n", text);
    }

    /// <summary>
    /// tests/TestData/C/switch.c: switch as cc makes it (an if chain in a loop that runs once):
    /// cases, a default last, first and in the middle, fall-through, break (in an if in a case
    /// too), return, on a char, an int, a long, an expression and a call, in loops (break leaves
    /// the switch, continue goes to the loop, from a switch in a switch too), a loop in a switch
    /// and a switch in a loop cc keeps a pointer for.
    /// </summary>
    [Fact]
    public void Switch()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "switch.c")));
        Build(m, "switch");
        string text = Run(m, "/c/switch");
        log.WriteLine(text);
        Assert.Equal(
            "classify 10 23 23 -4 0\n" +
            "kind 111 100 5 110\n" +
            "first 1 7\n" +
            "fall 3 2 1 50 0\n" +
            "sum 1 2 3\n" +
            "long 1 2 3 4\n" +
            "call 1 2 0\n" +
            "for 7223\n" +
            "while 15\n" +
            "nested 3211\n" +
            "loop 13\n" +
            "chars 2 3\n", text);
    }

    /// <summary>
    /// tests/TestData/C/loops.c: loops cc keeps a pointer for (up and down, steps of 1, of a
    /// constant and of a variable, <, <=, >, >= and !=, a while, the variable read in the loop and
    /// after it, continue, break, return, one in another, loops that never run, an end past 0xFFFF)
    /// and loops it must not (a char index, a bound a called function changes).
    /// </summary>
    [Fact]
    public void Loops()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "loops.c")));
        Build(m, "loops");
        string text = Run(m, "/c/loops");
        log.WriteLine(text);
        Assert.Equal(
            "le 10 10\n" +
            "step 21 69\n" +
            "down -1 abcdefghij\n" +
            "odd 1 abcXeXgXiX\n" +
            "while 22\n" +
            "ne 13 0\n" +
            "never 0 8 30\n" +
            "char ABCDEFGHIJKLMNOPQRSTUVWXYZ 9 10\n" +
            "find 16 -1\n" +
            "nest 1 3 10 7 0123\n" +
            "call 2 1\n" +
            "var 31 12\n" +
            "wcont 8 10 4\n" +
            "noinit 64 103\n" +
            "top 4 300\n", text);
    }

    /// <summary>
    /// tests/TestData/C/ordered.c: pointer loops tested in order (steps other than 1, up and down,
    /// <, <=, >, >=, the step last or not), over bounds that cross pages and end on every byte of
    /// one. What it prints is worked out here, the program line for line with 16-bit ints.
    /// </summary>
    [Fact]
    public void OrderedLoops()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "ordered.c")));
        Build(m, "ordered");
        string text = Run(m, "/c/ordered");
        log.WriteLine(text);
        Assert.Equal(OrderedLoopsPrints(), text);
    }

    private static string OrderedLoopsPrints()
    {
        var a = new byte[700];
        short n = 0, t = 0, c = 0;
        int k;
        for (int b = 0; b < 600; b++)
        {
            for (int s = 2; s < 12; s += 3)
            {
                for (k = 1; k <= b; k += s) a[k] = 1;
                n += (short)k;
                for (k = 0; k < b; ) { a[k] = 2; k += s; t += (short)k; }
                n += (short)k;
                for (k = b; k >= 2; k -= s) a[k] = 6;
                n += (short)k;
            }
            for (k = 1; k < b; k += 7) a[k] = 3;
            n += (short)k;
            for (k = b; k >= 3; k -= 5) a[k] = 4;
            n += (short)k;
            for (k = b + 50; k > 40; ) { a[k] = 5; k -= 6; t++; }
            n += (short)k;
            for (k = 3; k <= b; k += 256) a[k] = 7;
            n += (short)k;
        }
        for (k = 0; k < 700; k++) c = (short)(c + c + c + a[k]);
        return $"{n} {t} {c}\n";
    }

    /// <summary>
    /// tests/TestData/C/conds.c: &&, || and ! in if, else, while and for (as branches) and as values
    /// (0 or 1); the right side runs only when the left did not decide (i++ && f() ...); nested and
    /// negated comparisons; signed, char and long sides; constants.
    /// </summary>
    [Fact]
    public void Conditions()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "conds.c")));
        Build(m, "conds");
        string text = Run(m, "/c/conds");
        log.WriteLine(text);
        Assert.Equal(
            "and 1 0\n" +
            "or 1 1\n" +
            "or1 calls 4\n" +
            "ifelse 25\n" +
            "nested 48\n" +
            "not 1109\n" +
            "val 0 1 1 1 1 0 1\n" +
            "set 1 1\n" +
            "while 5 95\n" +
            "for 8 56\n" +
            "whilenot 4\n" +
            "contbreak 5 6\n" +
            "signed long edge 1 0 1\n" +
            "k1 k 5\n", text);
    }

    /// <summary>
    /// tests/TestData/C/mul.c: multiplies by constants cc makes with shifts, adds and subtracts
    /// (x3 x5 x6 x7 x10 x100 x15 x33 x127, a named constant, 1, either side; negative values;
    /// int wrap-around; char, global, frame and long operands). It has no other * / %, so its
    /// .asm uses no CMath. mulcall.c: constants that still go to CMath (255, 1000, 0x55, -3, -1, 0).
    /// </summary>
    [Fact]
    public void MultipliesByConstants()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "mul.c")),
            ("c/mulcall.c", File.ReadAllText(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "mulcall.c")))));
        Build(m, "mul");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/mul.asm"));
        Assert.DoesNotContain("cmath", asm);
        Assert.DoesNotContain("CMath", asm);
        string text = Run(m, "/c/mul");
        log.WriteLine(text);
        Assert.Equal(
            "int 21 35 42 49 70 700 70 7\n" +
            "neg -21 -70 -700 -105\n" +
            "wrap -31072 -32536 -4072 -32768 -32768\n" +
            "char 2000 glob 108 300 81\n" +
            "long 300000 1000000 700000 -500000 -900000\n" +
            "lwrap 1410065408\n", text);
        Build(m, "mulcall");
        Assert.Contains("CMath.Mul16", Encoding.ASCII.GetString(m.Disk.Read("c/mulcall.asm")));
        text = Run(m, "/c/mulcall");
        log.WriteLine(text);
        Assert.Equal(
            "int 1785 7000 -21 595 0\n" +
            "neg -1785 7 -7000\n" +
            "long 10000000 3100000 -100000\n", text);
    }

    /// <summary>
    /// tests/TestData/C/signs.c: the * / % whose sides cc knows are not negative (Applets/C/Signs.asm)
    /// call CMath's unsigned routines, and only those: a negative dividend or divisor, a global, a
    /// parameter and a counter its for's body stores still divide as C does, toward zero.
    /// </summary>
    [Fact]
    public void UnsignedOnlyWhereKnownNotNegative()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "signs.c")));
        Build(m, "signs");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/signs.asm"));
        int Count(string call) => asm.Split(call).Length - 1;
        Assert.Equal(1, Count("CMath.Div16U();"));
        Assert.Equal(1, Count("CMath.Mod16U();"));
        Assert.Equal(1, Count("CMath.Mul16U();"));
        Assert.Equal(6, Count("CMath.Div16();"));
        Assert.Equal(1, Count("CMath.Div16T();"));   // a dividend worked out in TOP stays there
        Assert.Equal(3, Count("CMath.Mod16();"));
        int q = 0, r = 0, p = 0;
        for (int n = 0; n < 50; n++)
            for (int k = 1; k <= 7; k++)
            {
                q += n / k;
                r += n % k;
                p = (short)(p + n * k);     // an int wraps
            }
        string text = Run(m, "/c/signs");
        log.WriteLine(text);
        Assert.Equal($"u {q} {r} {p}\ns -3 1 -3 -1\n-1 0 0 0 1 g -2 -1 p -4\nb 110\n", text);
    }

    /// <summary>
    /// tests/TestData/C/carry.c: int, long, global and char adds and subtracts of constants whose
    /// carry or borrow moves the high byte (x = x + c ends with if (C) { INC } or if (NC) { DEC }).
    /// </summary>
    [Fact]
    public void Carries()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "carry.c")));
        Build(m, "carry");
        string text = Run(m, "/c/carry");
        log.WriteLine(text);
        Assert.Equal(
            "add 260 -32766 2 107\n" +
            "sub 253 -5 32760 255\n" +
            "long 65537 16777216 -1 16777215\n" +
            "glob 300 char 4 loop 700\n", text);
    }

    /// <summary>
    /// tests/TestData/C/tail.c: a call to the function itself that is its last action (a return's
    /// value, or a void function's last statement) is stores into its own frame and a JMP back to
    /// its start. gcd's arguments swap, rot's rotate across three widths, sum keeps a local and
    /// calls another function in an argument (300 deep: its frames would not fit the 1 KB block),
    /// count is void; depth uses its call's result, so that stays a call.
    /// </summary>
    [Fact]
    public void TailCalls()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "tail.c")));
        Build(m, "tail");
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("c/tail.asm"));
        Assert.Equal(4, asm.Split("JMP L").Length - 1);         // gcd, rot, sum and count jump
        Assert.Equal(2, asm.Split("cdepth();").Length - 1);     // depth calls itself, main calls it
        string text = Run(m, "/c/tail");
        log.WriteLine(text);
        Assert.Equal("21 21 1\n373\n750\n1001\n100\n", text);
    }

    /// <summary>
    /// tests/TestData/C/tail2.c: a recursive function's last call to another function drops its
    /// frame before the callee's arguments are stored, then calls and returns (asm makes that a
    /// JMP). isEven and isOdd go 1000 deep (without tail calls the 6502 stack would overrun); big
    /// and step pass on to each other with 9 and 6 parameter bytes, step to fin in zero page; pong
    /// calls mark with a return after it; mix keeps a call that is not a tail call.
    /// </summary>
    [Fact]
    public void GeneralTailCalls()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "tail2.c")));
        Build(m, "tail2");
        string asm = System.Text.Encoding.ASCII.GetString(m.Disk.Read("c/tail2.asm"));
        log.WriteLine(asm);
        string text = Run(m, "/c/tail2");
        log.WriteLine(text);
        Assert.Equal("1 1 0\n203 410\n1094\n50\n", text);
    }

    /// <summary>
    /// cc's peephole window (Applets/C/AsmOut.asm) on its own: tests/TestData/C/PeepTest.asm writes
    /// its cases through AsmOut, a blank line after each; each comes out as its rule leaves it, and
    /// the cases where a rule must not apply come out as they went in.
    /// </summary>
    [Fact]
    public void PeepholeRules()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("peeptest", Builds.Get(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "PeepTest.asm"))).Image, true);
        m.Boot();
        m.Command("peeptest");
        string text = Encoding.ASCII.GetString(m.Disk.Read("peep.out"));
        log.WriteLine(text);
        Assert.Equal(
            "LDA 0x70\nSTA ZP.TOP0\nPHA\n\n" +                              // STA x, LDA x
            "CMP 0x71\nSTA ZP.TOP0\nLDA ZP.TOP0\n\n" +                      // not: CMP set the flags
            "LDA 0x70\nSTA [0x80], Y\nLDA [0x80], Y\n\n" +                  // not through a pointer
            "STZ ZP.TOP1\nLDA #0x00\n\n" +                                   // STZ x, LDA x
            "LDA #0x01\nSTA 0x70\nSTA 0x71\n\n" +                           // LDA v, STA a, LDA v
            "LDA #0x01\nSTA [0x80]\nLDA #0x01\n\n" +                        // not after STA [p]
            "LDA 0x71\nPHA\nLDA 0x70\nPHA\nLDA #0x05\nSTA ZP.TOP0\nSTZ ZP.TOP1\n\n" +   // a push through ZP.TOP
            "LDA 0x70\nSTA ZP.TOP0\nINC 0x70\nLDA ZP.TOP0\n\n" +           // not: the source changed
            "LDA 0x70\nSTA ZP.TOP0\nLDA [ZP.TOP]\nSTA ZP.TOP0\n\n" +       // not: [ZP.TOP] reads it
            "BVC +2\nLDA 0x70\nLDA 0x71\n\n" +                              // not after a branch
            "LDA 0x70\nSTA ZP.TOP0\n}\nLDA ZP.TOP0\n\n" +                  // not across a block's end
            "LDA [0x80]\nLDA 0x70\n\n" +                                     // not a load through a pointer
            "LDA #(sLongLabelName % 256)\nSTA ZP.TOP0\nLDA ZP.TOP0\n", text);   // a long line
    }

    /// <summary>
    /// AST.PushIdx, PopIdx and PeekIdx (Applets/C/ast.asm) move the return address on the stack, so
    /// none may be reached by a jump or branch: in cc's optimised build a call that ends a method
    /// becomes a JMP (a tail call). Every reference to them in /bin/cc and /bin/cc2 must be a JSR.
    /// The methods' code is read instruction by instruction (an operand byte is not an opcode).
    /// </summary>
    [Fact]
    public void IdxHelpersAreNotTailCalls()
    {
        var length = new int[256];
        foreach (string mnemonic in Hopper6502.Asm.Opcodes.AllMnemonics)
            foreach (Hopper6502.Asm.Mode mode in Enum.GetValues<Hopper6502.Asm.Mode>())
                if (Hopper6502.Asm.Opcodes.TryGet(mnemonic, mode, Hopper6502.Asm.CpuKind.Wdc65C02S, out byte opcode))
                    length[opcode] = Hopper6502.Asm.Opcodes.Length(mode);
        foreach (var r in new[] { Builds.Applet("C/CC.asm"), Builds.Applet("C/CC2.asm") })
        foreach (string name in new[] { "AST.PushIdx", "AST.PopIdx", "AST.PeekIdx", "AsmGen.pushChild" })
        {
            var helper = r.Methods.SingleOrDefault(x => x.Name == name && !x.IsInlined);
            if (helper == null) continue;       // not in this half
            int target = helper.Address;
            foreach (var method in r.Methods.Where(x => !x.IsInlined))
            {
                for (int a = method.Address; a < method.Address + method.Size; a += Math.Max(1, length[r.Memory[a]]))
                {
                    byte op = r.Memory[a];
                    bool jump = op == 0x4C && (r.Memory[a + 1] | r.Memory[a + 2] << 8) == target;
                    bool branch = (op == 0x80 || (op & 0x1F) == 0x10) && a + 2 + (sbyte)r.Memory[a + 1] == target;
                    var at = r.LineAt(a);
                    Assert.False(jump || branch, $"{name} reached by 0x{op:X2} at 0x{a:X4} ({at?.Path}:{at?.Line})");
                }
            }
        }
    }

    /// <summary>
    /// cc and cc2 meet at Tree.treePage (Applets/C/Tree.asm): the tree is built from there and
    /// loaded back there, so both programs must end below it. It is at most a page above the page
    /// after the larger: room for them to grow a little without moving it, and the rest the tree's.
    /// </summary>
    [Fact]
    public void TreePage()
    {
        int page = (int)Builds.Applet("C/CC.asm").Constants["Tree.treePage"];
        int end = Math.Max(Builds.Applet("C/CC.asm").End, Builds.Applet("C/CC2.asm").End);
        Assert.True(end <= page * 256, $"the programs end at 0x{end:X4}: Tree.treePage must be 0x{(end + 255) / 256:X2}");
        Assert.True(page * 256 - end < 512, $"the programs end at 0x{end:X4}: Tree.treePage can be 0x{(end + 255) / 256:X2}");
    }

    /// <summary>An error in the source stops the chain: cc shows it and cc2 and asm do not run.</summary>
    [Fact]
    public void AnErrorStopsTheChain()
    {
        var m = Card(Sample("hello.c"), ("c/bad.c", "void main() {\n    int x;\n    x = ;\n}\n"));
        string text = Compile(m, "bad");
        log.WriteLine(text);
        Assert.Contains("Error: 0x09", text);   // a syntax error, as cc has always shown it
        Assert.DoesNotContain("Wrote", text);
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642)); // the exit status: Failed
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/c/bad.a", StringComparison.Ordinal));
    }

    /// <summary>An error cc2 finds (a break outside a loop) stops the chain too: no .asm, no asm, and the tree is gone.</summary>
    [Fact]
    public void AGenerationErrorStopsTheChain()
    {
        var m = Card(Sample("hello.c"), ("c/bad.c", "void main() {\n    break;\n}\n"));
        string text = Compile(m, "bad");
        log.WriteLine(text);
        Assert.Contains("No output: bad.asm", text);   // from cc2
        Assert.DoesNotContain("bytes", text);         // asm did not run
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));    // the exit status: Failed
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/c/bad.a", StringComparison.Ordinal));
    }

    /// <summary>
    /// A const char* from bytes keeps every byte, 0s too: cc2 writes it as a const byte[] (a
    /// string would end at the first 0), and the bytes are read back as they were written.
    /// </summary>
    [Fact]
    public void ByteArraysKeepTheirZeros()
    {
        var m = Card(Sample("hello.c"), ("c/bytes.c",
            "const char* data = { 1, 0, 2, 'A', 0, 255, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 };\n" +
            "void main() {\n    int i;\n    int s;\n    s = 0;\n" +
            "    for (i = 0; i < 22; i++) { s = s + data[i]; }\n" +
            "    printf(\"%d %d %d %d\\n\", s, data[1], data[2], data[21]);\n}\n"));
        Build(m, "bytes");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/bytes.asm"));
        Assert.Contains("const byte[] cdata = {", asm);
        string text = Run(m, "/c/bytes");
        log.WriteLine(text);
        Assert.Equal("491 0 2 18\n", text);
    }

    /// <summary>
    /// A program that calls nothing in the runtime still uses CZP (its zero page names and
    /// HOPPER_BIOS_APPLET), so asm on the board takes it.
    /// </summary>
    [Fact]
    public void AProgramWithoutRuntimeCallsAssembles()
    {
        var m = Card(Sample("hello.c"), ("c/quiet.c", "int g;\nvoid main() {\n    g = 3;\n}\n"));
        Build(m, "quiet");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/quiet.asm"));
        Assert.Contains("uses \"/usr/include/c/czp\"", asm);
    }

    /// <summary>
    /// 112 functions, each calling the one before: more than the 64 cc2 once took (it takes
    /// AsmGen.maxFunctions, 127).
    /// </summary>
    [Fact]
    public void ManyFunctions()
    {
        var sb = new StringBuilder("int f0(int a) { return a; }\n");
        for (int i = 1; i < 112; i++)
            sb.Append($"int f{i}(int a) {{ return f{i - 1}(a) + 1; }}\n");
        sb.Append("void main() {\n    printf(\"%d\\n\", f111(1));\n}\n");
        var m = Card(Sample("hello.c"), ("c/many.c", sb.ToString()));
        Build(m, "many");
        string text = Run(m, "/c/many");
        log.WriteLine(text);
        Assert.Equal("112\n", text);
    }

    /// <summary>
    /// Function pointers (tests/TestData/C/fnptr.c): void (*f)() and int (*f)() variables, set from
    /// a function's name or from an int, called as f(); function names in a const byte array (their
    /// addresses, low byte first); zero page apart from a pointer's callers, and a recursion through
    /// a pointer. A call through a pointer takes no arguments.
    /// </summary>
    [Fact]
    public void FunctionPointers()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "fnptr.c")),
            ("c/fnargs.c", "void f() {\n}\nvoid main() {\n    void (*g)();\n    g = f;\n    g(1);\n}\n"));
        Build(m, "fnptr");
        string text = Run(m, "/c/fnptr");
        log.WriteLine(text);
        Assert.Equal("table 321 9 0 7\ncalls 363 7\nzp 333\ncycle 15\n", text);
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/fnptr.asm"));
        Assert.Contains("(ca % 256),(ca / 256)", asm);
        Assert.Contains("CRuntime.CallTop();", asm);
        text = Compile(m, "fnargs");
        log.WriteLine(text);
        Assert.Contains("Error: 0x0D", text);
        Assert.DoesNotContain("Wrote", text);
    }

    /// <summary>
    /// cc's Measure and Batch passes (Applets/C/Tree.asm): with cc2's reserve made 21,000 bytes in
    /// cc's image (Tree.reserveFirst), a tree over about 11 KB does not fit in one piece, so cc
    /// measures every body and writes them in batches (NAME.ba ...), and cc2 loads each when it is
    /// wanted. The .asm is byte for byte the one cc writes in one piece, and so is the program.
    /// </summary>
    [Theory]
    [InlineData("Applets/C/Samples/snake.c")]
    [InlineData("Applets/C/Samples/pong.c")]
    [InlineData("tests/TestData/C/features.c")]
    [InlineData("tests/TestData/C/switch.c")]
    [InlineData("tests/TestData/C/recursion.c")]
    public void Batches(string source)
    {
        string file = TestPaths.Repo(source);
        string name = Path.GetFileNameWithoutExtension(file).ToLowerInvariant();
        var one = Card(file);
        Build(one, name);
        var m = SmallTreeCard(file, 21000);
        string text = Compile(m, name);
        log.WriteLine(text);
        Assert.Contains("Wrote " + name + ".asm", text);
        Assert.Equal(Encoding.ASCII.GetString(one.Disk.Read("c/" + name + ".asm")), Encoding.ASCII.GetString(m.Disk.Read("c/" + name + ".asm")));
        Assert.Equal(one.Disk.Read("c/" + name), m.Disk.Read("c/" + name));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path == "/c/" + name + ".ast" || f.Path.StartsWith("/c/" + name + ".b", StringComparison.Ordinal));
    }

    /// <summary>
    /// A call in another call's arguments, to a function whose body is in another batch than the
    /// caller's (GIBL in C: wr(as + ap - 2, centiSeconds() - timerBase)). cc2 checks a call's
    /// arguments against the function's parameters and stops at what follows them, its body: one
    /// in a batch that is not in memory is not looked at (it held the caller's locals here, which
    /// read as more parameters: "Error: 0x0D"). The .asm and the program are those cc makes in one
    /// piece. y's body moves z's against the caller's locals; 0 and 7 both failed.
    /// </summary>
    [Theory]
    [InlineData(0)]
    [InlineData(7)]
    public void ACallToAFunctionInAnotherBatch(int pad)
    {
        var c = new StringBuilder("int g;\nvoid y() {\n");
        for (int i = 0; i < pad; i++) c.Append("    g = 0;\n");
        c.Append("}\nint z() { return 7; }\nvoid wr(int p, int v) { printf(\"%d %d\\n\", p, v); }\n");
        for (int f = 0; f < 40; f++)
        {
            c.Append($"void f{f}() {{\n");
            for (int i = 0; i < 20; i++) c.Append($"    g = g + {i};\n");
            c.Append("}\n");
        }
        c.Append("void main() {\n");
        for (int i = 0; i < 24; i++) c.Append($"    int a{i};\n");
        c.Append("    g = 2;\n    wr(g + 1, z() - g);\n");
        for (int f = 0; f < 40; f++) c.Append($"    f{f}();\n");
        c.Append("    y();\n    printf(\"%d\\n\", g);\n}\n");
        string dir = Path.Combine(Path.GetTempPath(), "CcTests", "batch" + pad);
        Directory.CreateDirectory(dir);
        string file = Path.Combine(dir, "calls.c");
        File.WriteAllText(file, c.ToString());
        var one = Card(file);
        Build(one, "calls");
        var m = SmallTreeCard(file, 21000);
        string text = Compile(m, "calls");
        log.WriteLine(text);
        Assert.Contains("Wrote calls.asm", text);
        Assert.Equal(Encoding.ASCII.GetString(one.Disk.Read("c/calls.asm")), Encoding.ASCII.GetString(m.Disk.Read("c/calls.asm")));
        Assert.Equal(one.Disk.Read("c/calls"), m.Disk.Read("c/calls"));
        Assert.Equal("3 5\n" + (2 + 40 * 190 - (pad > 0 ? 2 + 40 * 190 : 0)) + "\n", m.Command("calls", 200_000_000).Replace("\r", ""));
    }

    /// <summary>
    /// asm's big mode (Docs/Asm.md, "Memory"): with asm started in it (Asm.startMode 3 in its
    /// image), every method's body is read back from the .asm when it is assembled and the program
    /// is made in temporary pieces. The program is byte for byte the one asm makes in one pass, and
    /// the pieces are gone.
    /// </summary>
    [Theory]
    [InlineData("Applets/C/Samples/snake.c")]
    [InlineData("tests/TestData/C/conds.c")]
    [InlineData("tests/TestData/C/features.c")]
    [InlineData("tests/TestData/C/fnptr.c")]
    public void AsmReadsBodiesBack(string source)
    {
        string file = TestPaths.Repo(source);
        string name = Path.GetFileNameWithoutExtension(file).ToLowerInvariant();
        var one = Card(file);
        Build(one, name);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("bin/cc2", Builds.Applet("C/CC2.asm").Image, true);
        var asm = Builds.Applet("Asm/asm.asm");
        byte[] image = (byte[])asm.Image.Clone();
        image[asm.Symbols["Asm.startMode"] - asm.Origin] = 3;
        m.Disk.Write("bin/asm", image, true);
        UsrInclude(m.Disk, false, "c");
        m.Disk.Write("c/" + name + ".c", File.ReadAllBytes(file), false);
        m.Boot();
        m.Command("cd /c");
        Build(m, name);
        Assert.Equal(one.Disk.Read("c/" + name), m.Disk.Read("c/" + name));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/.asm", StringComparison.Ordinal));
    }

    /// <summary>As <see cref="Card(string, (string, string)[])"/>, with cc's Tree.reserveFirst (cc2's room) set to <paramref name="reserve"/> bytes.</summary>
    internal static BiosMachine SmallTreeCard(string cFile, int reserve)
    {
        var m = new BiosMachine(boot: false);
        var cc = Builds.Applet("C/CC.asm");
        byte[] image = (byte[])cc.Image.Clone();
        int at = cc.Symbols["Tree.reserveFirst"] - cc.Origin;
        image[at] = (byte)reserve;
        image[at + 1] = (byte)(reserve >> 8);
        m.Disk.Write("bin/cc", image, true);
        m.Disk.Write("bin/cc2", Builds.Applet("C/CC2.asm").Image, true);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        UsrInclude(m.Disk, false, "c");
        m.Disk.Write("c/" + Path.GetFileName(cFile).ToLowerInvariant(), File.ReadAllBytes(cFile), false);
        m.Boot();
        m.Command("cd /c");
        return m;
    }

    /// <summary>
    /// fmandel.c with 120 more functions of 8 lines each (about 1,200 lines): cc's tree fits, in
    /// batches if it must (Docs/CC.md, "Two programs"; before that 56 fitted, and as one program cc
    /// took 40). cc2 takes 126 functions (AsmGen.maxFunctions); at 125 more, asm runs out of room.
    /// </summary>
    [Fact]
    public void ALargeProgramFits()
    {
        string src = File.ReadAllText(Sample("fmandel.c"));
        var sb = new StringBuilder();
        for (int i = 0; i < 120; i++)
            sb.Append($"int f{i}(int a, int b) {{\n    int c;\n    c = a * b + {i};\n    if (c > 100) {{\n        c = c - a;\n    }}\n    return c;\n}}\n\n");
        int at = src.IndexOf("void main(", StringComparison.Ordinal);
        var m = Card(Sample("hello.c"), ("c/big.c", src[..at] + sb + src[at..]));
        string text = Compile(m, "big");
        log.WriteLine(text);
        Assert.Contains("big: ", text);
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path == "/c/big.ast");
    }

    /// <summary>
    /// tests/TestData/C/fsteps.c: ++ and -- on a float whose value is not used (cc makes f = f + 1.0),
    /// on a local, a global, a parameter, in a for's next and under an if, and double as float.
    /// A float's ++ whose value is used is still refused (not implemented).
    /// </summary>
    [Fact]
    public void FloatSteps()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "fsteps.c")),
            ("c/fvalue.c", "void main() {\n    float f;\n    float y;\n    f = 1.5;\n    y = f++;\n}\n"));
        Build(m, "fsteps");
        string text = Run(m, "/c/fsteps");
        log.WriteLine(text);
        Assert.Equal(
            "inc 2.50\n" +
            "dec 0.50\n" +
            "global -1.00 twice 0.00\n" +
            "loop 4.00 4\n" +
            "0.5 1.5 2.5 next\n" +
            "if 2.50\n", text);
        text = Compile(m, "fvalue");
        log.WriteLine(text);
        Assert.Contains("Error: 0x0C", text);
        Assert.DoesNotContain("Wrote", text);
    }

    [Fact]
    public void Floats()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "floats.c")));
        Build(m, "floats");
        string text = Run(m, "/c/floats");
        log.WriteLine(text);
        Assert.Equal(
            "add 3.75 sub -0.75 mul 3.3750 div 1.5000\n" +
            "neg -1.5 -2.5\n" +
            "const 0.500 square 9.00\n" +
            "avg 2.167\n" +
            "from 7.0 100000.0 3.0\n" +
            "to 9 -9990 A\n" +
            "mixed 9.25 19.98\n" +
            "sum 1.0000\n" +
            "compare ok\n" +
            "equal ok\n" +
            "3.141593 3\n", text);
    }

    [Fact]
    public void ArgumentsGoToMain()
    {
        var m = Card(Sample("Args.c"));
        Build(m, "args");
        Assert.Equal("Executable: /c/args\nArgument:   hello\n", Run(m, "/c/args hello"));
        Assert.Equal("Executable: /c/args\n", Run(m, "/c/args"));
    }

    [Fact]
    public void BlinkStopsOnAKey()
    {
        var m = Card(Sample("blink.c"));
        Build(m, "blink");
        m.Mark();
        m.Type("/c/blink\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(40_000_000);                  // about 3 s: the LED went on and off
        Assert.DoesNotContain("Stopped", m.Output[^40..]);
        m.Type("x");
        Assert.Contains("Stopped\n", m.WaitFor("/c $ ", 100_000_000).Replace("\r", ""));
    }

    private static string Tool(string name) => TestPaths.Repo(Path.Combine("Applets", "C", "Tools", name));

    [Fact]
    public void TypePrintsAFile()
    {
        var m = Card(Tool("Type.c"));
        Build(m, "type");
        string text = Run(m, "/c/type type.c");
        log.WriteLine(text);
        Assert.Contains("FILE* fp = fopen(arg, \"r\");", text);
        Assert.EndsWith("    fclose(fp);\n}", text.TrimEnd('\n'));
    }

    [Fact]
    public void HexDumpDumpsAFile()
    {
        var m = Card(Tool("HexDump.c"), ("c/abc.txt", "ABCDEFGHIJKLMNOPQRS\n"));
        Build(m, "hexdump");
        string text = Run(m, "/c/hexdump abc.txt");
        log.WriteLine(text);
        Assert.Contains("0000: 41 42 43 44 45 46 47 48  49 4A 4B 4C 4D 4E 4F 50  ABCDEFGH IJKLMNOP\n", text);
        Assert.Contains("0010: 51 52 53 0A", text);
    }

    [Fact]
    public void ZpDumpsZeroPage()
    {
        var m = Card(Tool("ZP.c"));
        Build(m, "zp");
        string[] rows = Run(m, "/c/zp").Split('\n', StringSplitOptions.RemoveEmptyEntries);
        log.WriteLine(string.Join("\n", rows));
        Assert.Equal(16, rows.Length);
        Assert.Matches(@"^0000: ([0-9A-F]{2} ){16}$", rows[0]);
        Assert.StartsWith("00F0: ", rows[15]);
    }

    [Fact]
    public void CaptureSavesTypedText()
    {
        var m = Card(Tool("Capture.c"));
        Build(m, "capture");
        m.Mark();
        m.Type("/c/capture notes\r");
        m.WaitFor("Capturing:", 100_000_000);
        m.Type("hello\rworld\x1A");
        string text = m.WaitFor("/c $ ", 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.Contains("Saved 11 bytes to notes\n", text);
        Assert.Equal("hello\nworld", Encoding.ASCII.GetString(m.Disk.Read("c/notes")));
    }

    [Fact]
    public void IntIsSignedAndPointersAreNot()
    {
        const string source =
            "void main() {\n" +
            "    int i; int x; char* p; char* q;\n" +
            "    x = -49;\n" +
            "    printf(\"%d %d\\n\", x * 229 / 100, x % 3);\n" +
            "    for (i = -2; i <= 1; i++) { printf(\"%d \", i); }\n" +
            "    if (x < 5) { printf(\"lt \"); }\n" +
            "    i = 32767; i++; printf(\"%d\\n\", i);\n" +
            "    p = malloc(30000); q = p + 29000;\n" +
            "    if (p < q) { printf(\"pointers\\n\"); }\n" +
            "}\n";
        string file = Path.Combine(Path.GetTempPath(), "hopper-cc-" + Guid.NewGuid().ToString("N"), "signed.c");
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        File.WriteAllText(file, source);
        var m = Card(file);
        Build(m, "signed");
        Assert.Contains("-112 -1\n-2 -1 0 1 lt -32768\npointers\n", Run(m, "/c/signed"));
        m.Disk.Check();
    }

    /// <summary>
    /// Ctrl+C or the NMI button stops a C program as returning from main does (CC.md, Breaks): an
    /// endless loop, a pointer loop whose step is a variable that is 0, and a recursion. Each
    /// prints nothing more and comes back to the prompt with a success exit status, and the board
    /// carries on.
    /// </summary>
    [Theory]
    [InlineData("forever", false)]
    [InlineData("forever", true)]
    [InlineData("zerostep", false)]
    [InlineData("zerostep", true)]
    [InlineData("recurse", false)]
    [InlineData("recurse", true)]
    public void ABreakStopsTheProgram(string name, bool nmi)
    {
        const string forever = "void main() {\n    int i;\n    i = 0;\n    printf(\"go\\n\");\n    while (1) {\n        i = i + 1;\n    }\n}\n";
        const string zeroStep = "int s;\nvoid main() {\n    char* a;\n    int i;\n    a = malloc(100);\n    s = 0;\n    printf(\"go\\n\");\n    for (i = 0; i < 100; i += s) {\n        a[i] = 1;\n    }\n    printf(\"end\\n\");\n}\n";
        const string recurse = "int fibo(int n) {\n    if (n < 2) { return n; }\n    return fibo(n - 1) + fibo(n - 2);\n}\nvoid main() {\n    printf(\"go\\n\");\n    printf(\"%d\\n\", fibo(40));\n}\n";
        string source = name switch { "forever" => forever, "zerostep" => zeroStep, _ => recurse };
        var m = Card(Sample("hello.c"), ("c/" + name + ".c", source));
        Build(m, name);
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/" + name + ".asm"));
        Assert.Contains("STA 0x0644", asm);                 // cbreak() is the BIOS's break handler
        Assert.DoesNotContain("BBS0", asm);                 // no check in the loops
        for (int run = 0; run < 2; run++)                   // and again: the board carries on
        {
            m.Mark();
            m.Type("/c/" + name + "\r");
            m.WaitFor("go\n", 50_000_000);
            int length = m.Output.Length;
            m.Run(30_000_000);
            Assert.Equal(length, m.Output.Length);          // still running
            if (nmi) m.Sbc.PressNmi(); else m.Type("\x03");
            Assert.Equal("/c $ ", m.WaitFor("$ ", 10_000_000).Replace("\r", ""));   // nothing more printed
            Assert.Equal(0, m.Sbc.PeekRam(0x0642));         // the exit status: success
        }
    }

    /// <summary>Every program makes cbreak() its break handler, at cmain()'s start, and has no break check.</summary>
    [Fact]
    public void EveryProgramSetsItsBreakHandler()
    {
        var m = Card(Sample("hello.c"));
        Build(m, "hello");
        string asm = Encoding.ASCII.GetString(m.Disk.Read("c/hello.asm"));
        Assert.Contains("cmain()\n    {\n        TSX\n        STX 0x66\n        LDA #(cbreak % 256)\n        STA 0x0643\n        LDA #(cbreak / 256)\n        STA 0x0644\n", asm);
        Assert.Contains("cbreak()\n{\n    LDX 0x66\n    TXS\n}\n", asm);
        Assert.DoesNotContain("BBS0", asm);
    }

    /// <summary>
    /// cc2 chains "asm -d": a build leaves the program and no .asm (nor the .ast); -k keeps the
    /// .asm; after an assembly error (a runtime unit the .asm uses is not there: asm's "file not
    /// found") it stays, and no program is made.
    /// </summary>
    [Fact]
    public void TheAsmGoesOnceTheProgramIsMade()
    {
        var m = Card(TestPaths.Repo("Applets/C/Samples/hello.c"), null,
                     d => d.Write("bin/rm", Builds.Applet("Commands/rm.asm").Image, true));
        bool Has(string name) => m.Disk.AllFiles().Any(f => f.Path == "/c/" + name);

        Assert.Contains("hello: ", Compile(m, "hello", ""));
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));
        Assert.True(Has("hello"));
        Assert.False(Has("hello.asm"));
        Assert.False(Has("hello.ast"));

        Assert.Contains("Hello World!", Compile(m, "hello", "-r "));
        Assert.False(Has("hello.asm"));

        Compile(m, "hello");                              // -k
        Assert.True(Has("hello.asm"));

        Assert.Contains("Hello World!", Compile(m, "hello", "-rk "));
        Assert.True(Has("hello.asm"));

        m.Command("rm hello.asm hello /usr/include/c/czp.asm");
        string failed = Compile(m, "hello", "");
        Assert.Contains("Wrote hello.asm", failed);
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));        // Failed: asm's error
        Assert.True(Has("hello.asm"));
        Assert.False(Has("hello"));
        m.Disk.Check();
    }
}
