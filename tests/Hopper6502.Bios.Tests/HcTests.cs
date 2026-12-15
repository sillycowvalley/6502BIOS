using System.Text;
using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// hc, the first pass of the board's Hopper compiler (Applets/Hopper/Compiler, Docs/Hopper.md
/// section 4), on the emulated board: the files it reads, in the order the IDE's compiler reads
/// them, and the tokens it makes of each, byte for byte as the IDE's Lexer makes them.
/// </summary>
public class HcTests
{
    private readonly ITestOutputHelper log;

    public HcTests(ITestOutputHelper log) { this.log = log; }

    private const string BoardRoot = "/usr/include/hopper";

    /// <summary>A card with hc in /bin, the library where Install /usr puts it, the samples and benchmarks in /usr/src/hopper, and these files.</summary>
    internal static BiosMachine Board(params (string Path, string Text)[] files)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hc", Builds.Applet("Hopper/Compiler/hc.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/hopper", "usr/include/hopper/source", "usr/include/hopper/source/system", "usr/src", "usr/src/hopper" })
            m.Disk.MakeFolder(folder);
        Copy(m, "Applets/Hopper/Source/System", "usr/include/hopper/source/system");
        Copy(m, "Applets/Hopper/Samples", "usr/src/hopper");
        Copy(m, "Benchmarks", "usr/src/hopper");
        var folders = new HashSet<string>(m.Disk.Folders().Select(f => f.Path.TrimStart('/')));
        foreach (var (path, text) in files)
        {
            // the folders it is in first
            var parts = path.Split('/');
            for (int i = 1; i < parts.Length; i++)
            {
                string folder = string.Join("/", parts[..i]);
                if (folders.Add(folder)) m.Disk.MakeFolder(folder);
            }
            m.Disk.Write(path, Encoding.ASCII.GetBytes(text.Replace("\r", "")), false);
        }
        m.Boot();
        return m;
    }

    private static void Copy(BiosMachine m, string repoFolder, string diskFolder)
    {
        foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.hs").OrderBy(f => f, StringComparer.Ordinal))
            m.Disk.Write(diskFolder + "/" + Path.GetFileName(file).ToLowerInvariant(),
                File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
    }

    private string Run(BiosMachine m, string line, long maxCycles = 2_000_000_000)
    {
        long start = m.Cycles;
        string text = m.Command(line, maxCycles).Replace("\r", "");
        log.WriteLine($"$ {line}\n{text}({m.Cycles - start:N0} cycles)");
        return text;
    }

    /// <summary>name.hsy, read back: its names, and each file's path and token stream.</summary>
    internal sealed record Hsy(List<string> Names, List<(string Path, byte[] Tokens)> Files);

    internal static Hsy ReadHsy(byte[] bytes)
    {
        Assert.Equal("HSY", Encoding.ASCII.GetString(bytes, 0, 3));
        Assert.Equal(0, bytes[3]);
        int at = 4;
        int count = bytes[at] | bytes[at + 1] << 8;
        at += 2;
        var names = new List<string>();
        for (int i = 0; i < count; i++)
        {
            int length = bytes[at++];
            names.Add(Encoding.ASCII.GetString(bytes, at, length));
            at += length;
        }
        int files = bytes[at++];
        var list = new List<(string, byte[])>();
        for (int i = 0; i < files; i++)
        {
            int length = bytes[at++];
            string path = Encoding.ASCII.GetString(bytes, at, length);
            at += length;
            int size = bytes[at] | bytes[at + 1] << 8;
            at += 2;
            list.Add((path, bytes[at..(at + size)]));
            at += size;
        }
        Assert.Equal(bytes.Length, at);
        return new Hsy(names, list);
    }

    // the keywords and symbols in Tokens.asm's order
    private static readonly string[] Keywords =
    {
        "array", "bool", "break", "byte", "case", "char", "const", "continue", "default", "delegate",
        "dictionary", "directory", "else", "enum", "false", "file", "flags", "float", "for", "foreach",
        "friend", "get", "if", "in", "int", "library", "list", "long", "loop", "pair", "program", "record",
        "ref", "return", "set", "string", "switch", "system", "true", "type", "typeof", "uint", "unit",
        "uses", "var", "variant", "while", "addrof", "inline", "noopt", "reserve",
    };

    private static readonly string[] Symbols =
    {
        "++", "--", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "==", "!=", "<=", ">=", "<<", ">>", "&&", "||",
        "{", "}", "(", ")", "[", "]", ";", ",", ":", ".", "?", "+", "-", "*", "/", "%", "=", "<", ">", "!", "&", "|", "^", "~",
    };

    /// <summary>The IDE's tokens of a file in hc's encoding (Tokens.asm), names numbered in <paramref name="names"/>.</summary>
    internal static byte[] Encode(List<Token> tokens, List<string> names)
    {
        var bytes = new List<byte>();
        int last = 1;
        foreach (var t in tokens)
        {
            while (t.Place.Line > last)
            {
                int step = Math.Min(255, t.Place.Line - last);
                bytes.Add(0x01);
                bytes.Add((byte)step);
                last += step;
            }
            switch (t.Kind)
            {
                case TokenKind.End: bytes.Add(0x00); break;
                case TokenKind.Identifier:
                {
                    int n = names.IndexOf(t.Text);
                    if (n < 0) { n = names.Count; names.Add(t.Text); }
                    bytes.Add(0x02);
                    bytes.Add((byte)n);
                    bytes.Add((byte)(n >> 8));
                    break;
                }
                case TokenKind.Keyword: bytes.Add((byte)(0x40 + Array.IndexOf(Keywords, t.Text))); break;
                case TokenKind.Integer:
                case TokenKind.Float:
                    bytes.Add(t.Kind == TokenKind.Integer ? (byte)0x03 : (byte)0x04);
                    bytes.AddRange(BitConverter.GetBytes((uint)t.Value));
                    break;
                case TokenKind.Character: bytes.Add(0x05); bytes.Add((byte)t.Value); break;
                case TokenKind.String:
                    bytes.Add(0x06);
                    bytes.Add((byte)t.StringValue!.Length);
                    bytes.AddRange(t.StringValue.Select(c => (byte)c));
                    break;
                case TokenKind.Symbol: bytes.Add((byte)(0x10 + Array.IndexOf(Symbols, t.Text))); break;
            }
        }
        return bytes.ToArray();
    }

    /// <summary>
    /// The files the IDE's compiler reads for the program, in its order (each once), with the
    /// paths the board gives them, and their text.
    /// </summary>
    internal static List<(string BoardPath, string FullPath, string Text)> IdeFiles(string repoPath, string boardFolder)
    {
        string root = TestPaths.Repo("Applets/Hopper");
        var read = new List<(string, string, string)>();
        string programFolder = Path.GetDirectoryName(Path.GetFullPath(repoPath))!;
        var result = HopperCompiler.Compile(repoPath, new HopperOptions
        {
            Root = root,
            ReadFile = p =>
            {
                if (!File.Exists(p)) return null;
                string text = File.ReadAllText(p).Replace("\r", "");
                if (!read.Any(r => string.Equals(r.Item2, p, StringComparison.OrdinalIgnoreCase)))
                {
                    string library = Path.Combine(root, "Source");
                    string board = p.StartsWith(library, StringComparison.OrdinalIgnoreCase)
                        ? BoardRoot + p[root.Length..].Replace('\\', '/')
                        : boardFolder + "/" + Path.GetRelativePath(programFolder, p).Replace('\\', '/');
                    read.Add((board, p, text));
                }
                return text;
            },
        });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return read;
    }

    public static IEnumerable<object[]> Programs() =>
        Directory.GetFiles(TestPaths.Repo("Applets/Hopper/Samples"), "*.hs").Concat(Directory.GetFiles(TestPaths.Repo("Benchmarks"), "*.hs"))
            .OrderBy(f => f, StringComparer.Ordinal).Select(f => new object[] { Path.GetRelativePath(TestPaths.Repo(""), f).Replace('\\', '/') });

    [Theory]
    [MemberData(nameof(Programs))]
    public void HcReadsWhatTheIdeReadsAndMakesItsTokens(string program)
    {
        string name = Path.GetFileNameWithoutExtension(program).ToLowerInvariant();
        var m = Board();
        m.Command("cd /usr/src/hopper");
        Assert.Equal($"Wrote {name}.hsy\n", Run(m, "hc " + name));
        var hsy = ReadHsy(m.Disk.Read($"usr/src/hopper/{name}.hsy"));

        var ide = IdeFiles(TestPaths.Repo(program), "/usr/src/hopper");
        Assert.Equal(ide.Select(f => f.BoardPath.ToLowerInvariant()), hsy.Files.Select(f => f.Path.ToLowerInvariant()));
        var names = new List<string>();
        var defines = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < ide.Count; i++)
        {
            var expected = Encode(new Lexer(ide[i].FullPath, ide[i].Text, defines).Tokens(), names);
            Assert.True(expected.SequenceEqual(hsy.Files[i].Tokens), $"{ide[i].BoardPath}: the tokens differ at byte "
                + Enumerable.Range(0, Math.Min(expected.Length, hsy.Files[i].Tokens.Length) + 1).First(k => k >= expected.Length || k >= hsy.Files[i].Tokens.Length || expected[k] != hsy.Files[i].Tokens[k]));
        }
        Assert.Equal(names, hsy.Names);
    }

    /// <summary>The tokens the IDE's Lexer makes of these files, one after another (#defines carry on), in hc's encoding.</summary>
    private static (List<byte[]> Tokens, List<string> Names) Expected(params string[] texts)
    {
        var names = new List<string>();
        var defines = new HashSet<string>(StringComparer.Ordinal);
        return (texts.Select(t => Encode(new Lexer("x", t, defines).Tokens(), names)).ToList(), names);
    }

    private const string EveryToken = """
        program Probe
        {
            uses "lib/a"            // beside the program
            uses "../shared/c.hs"   // a folder up, with its extension
            uses "lib/a"            // read once
            // every kind of token
            x _ y_1 Z9 array addrof reserve noopt
            0 1 42 4294967295 0x0 0xffFF 0xDEADBEEF 0b1 0b1010 000123
            0.5 1.5 3.14159265 2.5e3 1e5 1E-3 6.02e23 0.000001 1.0e-19 99999999999999999.9 3.4E38 1.18E-38
            'a' '\n' '\t' '\\' '\'' '\x41' '\e' '"'
            "plain" "with \"quotes\"" "esc\r\n\t\f\b\e\x7E" "" "'"
            ++ -- += -= *= /= %= &= |= == != <= >= << >> && || { } ( ) [ ] ; , : . ? + - * / % = < > ! & | ^ ~
            /* a /* nested */ comment "with */ in a string" */ after
            #define ONE
            #ifdef ONE
            one
            #else
            notone
            #endif
            #ifndef TWO
            two
            #endif
            #if defined(ONE) && !defined(TWO) || defined(THREE)
            yes
            #else
            no
            #endif
            #if (defined(ONE) || defined(TWO)) && defined(TWO)
            #define INACTIVE junk here
            no2
            #endif
            #ifdef INACTIVE
            no3
            #endif
        }
        """;

    private const string UnitA = "unit A\n{\n    uses \"b\"\n    a1 a2 ONE\n#ifdef ONE\n    seen\n#endif\n}\n";
    private const string UnitB = "unit B\n{\n    b1 1.25\n}\n";
    private const string UnitC = "unit C\n{\n\n\n    c1\n}\n";

    [Fact]
    public void HcFindsRelativeUnitsAndMakesEveryKindOfToken()
    {
        var m = Board(("p/x/probe.hs", EveryToken), ("p/x/lib/a.hs", UnitA), ("p/x/lib/b.hs", UnitB), ("p/shared/c.hs", UnitC));
        m.Command("cd /p/x");
        Assert.Equal("Wrote probe.hsy\n", Run(m, "hc probe"));
        var hsy = ReadHsy(m.Disk.Read("p/x/probe.hsy"));
        Assert.Equal(new[] { "/p/x/probe.hs", "/p/x/lib/a.hs", "/p/x/lib/b.hs", "/p/shared/c.hs" }, hsy.Files.Select(f => f.Path));
        var (tokens, names) = Expected(EveryToken, UnitA, UnitB, UnitC);
        for (int i = 0; i < tokens.Count; i++)
            Assert.Equal(tokens[i], hsy.Files[i].Tokens);
        Assert.Equal(names, hsy.Names);
    }

    [Fact]
    public void FloatLiteralsAreTheNearestSingle()
    {
        // random literals: up to 19 significant digits, the power of ten within 19 of them
        var random = new Random(4321);
        var literals = new List<string>();
        for (int i = 0; i < 300; i++)
        {
            int digits = random.Next(1, 20);
            string mantissa = string.Concat(Enumerable.Range(0, digits).Select(k => (char)('0' + (k == 0 ? random.Next(1, 10) : random.Next(10)))));
            int point = random.Next(0, digits);
            string text = mantissa[..(point + 1)] + "." + (point + 1 < digits ? mantissa[(point + 1)..] : "0");
            int exponent = random.Next(-15, 16);
            literals.Add(exponent == 0 ? text : text + "e" + exponent);
        }
        literals.AddRange(new[] { "0.1", "0.2", "0.3", "16777217.0", "16777219.0", "33554433.0", "8388609.5", "1.000000059604644775", "0.0" });
        string source = "program F\n{\n" + string.Join("\n", literals) + "\n}\n";
        var m = Board(("f.hs", source));
        Assert.Equal("Wrote f.hsy\n", Run(m, "hc f", 4_000_000_000));
        var hsy = ReadHsy(m.Disk.Read("f.hsy"));
        var (tokens, _) = Expected(source);
        if (!tokens[0].SequenceEqual(hsy.Files[0].Tokens))
        {
            var ide = new Lexer("f", source, new HashSet<string>()).Tokens().Where(t => t.Kind == TokenKind.Float).ToList();
            var board = hsy.Files[0].Tokens;
            var floats = new List<uint>();
            for (int at = 0; at < board.Length; )
            {
                byte b = board[at];
                if (b == 0x04) { floats.Add(BitConverter.ToUInt32(board, at + 1)); at += 5; }
                else at += b switch { 0x01 => 2, 0x02 => 3, 0x03 => 5, 0x05 => 2, 0x06 => board[at + 1] + 2, _ => 1 };
            }
            var wrong = ide.Zip(floats).Where(z => (uint)z.First.Value != z.Second).Select(z => $"{z.First.Text}: {(uint)z.First.Value:X8} not {z.Second:X8}");
            Assert.Fail(string.Join("\n", wrong.Take(20)));
        }
    }

    [Theory]
    [InlineData("program P\n{\n    uses \"nothing\"\n}\n", "/p.hs: no such file: nothing.hs\n")]
    [InlineData("program P\n{\n    uses \"/Source/System/Nothing\"\n}\n", "/p.hs: no such file: /source/system/nothing.hs\n")]
    [InlineData("program P\n{\n\n    $\n}\n", "/p.hs(4): unexpected character\n")]
    [InlineData("program P\n{\n    \"open\n}\n", "/p.hs(3): a string is not closed on its line\n")]
    [InlineData("program P\n{\n    /* open\n}\n", "/p.hs(3): a comment is not closed\n")]
    [InlineData("program P\n{\n#if defined(X)\n}\n", "/p.hs(5): #if without #endif\n")]
    [InlineData("program P\n{\n    4294967296\n}\n", "/p.hs(3): a literal above 4,294,967,295\n")]
    [InlineData("program P\n{\n    12ab\n}\n", "/p.hs(3): a number runs into a name\n")]
    [InlineData("program P\n{\n    1.5e40\n}\n", "/p.hs(3): a float literal the board's compiler cannot make (more than 19 digits, or out of range)\n")]
    [InlineData("program P\n{\n#error stop\n}\n", "/p.hs(3): #error\n")]
    public void HcSaysWhereItStopped(string source, string expected)
    {
        var m = Board(("p.hs", source));
        Assert.Equal(expected, Run(m, "hc p"));
        Assert.DoesNotContain(m.Disk.Files(), f => f.Name == "p.hsy");
    }

    [Fact]
    public void HcSaysHowItIsUsed()
    {
        var m = Board();
        Assert.Equal("usage: hc name\n", Run(m, "hc"));
        Assert.Equal("cannot read /nothing.hs\n", Run(m, "hc nothing"));
    }
}
