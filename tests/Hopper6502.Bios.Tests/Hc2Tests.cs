using System.Text;
using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The board's Hopper compiler (Applets/Hopper/Compiler, Docs/Hopper.md section 4) from one
/// command: hc, then hc2, hc3 and hasm, each chaining the next. The hasm source hc3 writes, line
/// for line the IDE's compiler's (its comments aside), and the program hasm makes of it, byte for
/// byte the IDE's.
/// </summary>
public class Hc2Tests
{
    private readonly ITestOutputHelper log;

    public Hc2Tests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Board(params (string Path, string Text)[] files)
    {
        var m = HcTests.Board(files);
        return m;
    }

    /// <summary>HcTests' card with hc2, hc3, hasm and hvm in /bin too.</summary>
    internal static BiosMachine Card(params (string Path, string Text)[] files) => Card(null, files);

    /// <summary>The card, with more files written before it boots.</summary>
    internal static BiosMachine Card(Action<CfDisk>? more, params (string Path, string Text)[] files)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hc", Builds.Applet("Hopper/Compiler/hc.asm").Image, true);
        m.Disk.Write("bin/hc2", Builds.Applet("Hopper/Compiler/hc2.asm").Image, true);
        m.Disk.Write("bin/hc3", Builds.Applet("Hopper/Compiler/hc3.asm").Image, true);
        m.Disk.Write("bin/hasm", Builds.Applet("Hopper/VM/hasm.asm").Image, true);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/hopper", "usr/include/hopper/source", "usr/include/hopper/source/system", "usr/src", "usr/src/hopper" })
            m.Disk.MakeFolder(folder);
        foreach (var (repo, disk) in new[] { ("Applets/Hopper/Source/System", "usr/include/hopper/source/system"), ("Applets/Hopper/Samples", "usr/src/hopper"), ("Benchmarks", "usr/src/hopper") })
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repo), "*.hs"))
                m.Disk.Write(disk + "/" + Path.GetFileName(file).ToLowerInvariant(), File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
        foreach (var (path, text) in files)
            m.Disk.Write(path, Encoding.ASCII.GetBytes(text.Replace("\r", "")), false);
        more?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    /// <summary>The command and the commands it chains: what they print, and the cycles each took.</summary>
    private string Run(BiosMachine m, string line, long maxCycles = 4_000_000_000)
    {
        long start = m.Cycles;
        string text = m.Command(line, maxCycles).Replace("\r", "");
        log.WriteLine($"$ {line}\n{text}({m.Cycles - start:N0} cycles)");
        long chained = m.Cycles;
        string more = m.FollowChain(maxCycles).Replace("\r", "");
        log.WriteLine($"{more}(the chain: {m.Cycles - chained:N0} cycles; in all {m.Cycles - start:N0})");
        return text + more;
    }

    /// <summary>The IDE's hasm source without its comments and blank lines.</summary>
    internal static List<string> Lines(string hasm) =>
        hasm.Replace("\r", "").Split('\n')
            .Select(l => { int c = l.IndexOf(';'); return (c >= 0 && !InString(l, c) ? l[..c] : l).TrimEnd(); })
            .Where(l => l.Length > 0).ToList();

    private static bool InString(string line, int at) => line[..at].Count(ch => ch == '"') % 2 == 1;

    [Theory]
    [InlineData("Applets/Hopper/Samples/Hello.hs")]
    [InlineData("Applets/Hopper/Samples/Files.hs")]
    [InlineData("Applets/Hopper/Samples/Records.hs")]
    [InlineData("Applets/Hopper/Samples/Delegates.hs")]
    [InlineData("Benchmarks/Fibo.hs")]
    [InlineData("Benchmarks/Sieve.hs")]
    [InlineData("Benchmarks/NRL.hs")]
    [InlineData("Benchmarks/Crunch.hs")]
    [InlineData("Benchmarks/Mandelbrot.hs")]
    [InlineData("Benchmarks/FMandelbrot.hs")]
    public void Hc2WritesTheIdesInstructions(string program)
    {
        string name = Path.GetFileNameWithoutExtension(program).ToLowerInvariant();
        var ide = HopperCompiler.Compile(TestPaths.Repo(program), new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        SameAsTheIde(name, ide, Card());
    }

    /// <summary>
    /// hc -g: the same program, and NAME.hsm beside it (hasm -g, from hc3 -g's comments) puts each
    /// instruction on the IDE's line: for every offset the IDE's compiler maps, the map's entry at
    /// or before it names the same file and line.
    /// </summary>
    [Theory]
    [InlineData("Applets/Hopper/Samples/Hello.hs")]
    [InlineData("Applets/Hopper/Samples/Files.hs")]
    [InlineData("Applets/Hopper/Samples/Records.hs")]
    [InlineData("Applets/Hopper/Samples/Delegates.hs")]
    [InlineData("Benchmarks/Fibo.hs")]
    [InlineData("Benchmarks/Sieve.hs")]
    [InlineData("Benchmarks/NRL.hs")]
    [InlineData("Benchmarks/Crunch.hs")]
    [InlineData("Benchmarks/Mandelbrot.hs")]
    [InlineData("Benchmarks/FMandelbrot.hs")]
    public void HcGWritesTheIdesLineMap(string program)
    {
        string name = Path.GetFileNameWithoutExtension(program).ToLowerInvariant();
        var ide = HopperCompiler.Compile(TestPaths.Repo(program), new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        var m = Card();
        m.Command("cd /usr/src/hopper");
        string text = Run(m, "hc -g " + name);
        Assert.Contains($"{name} Created", text);
        Assert.Equal(ide.Program!.ToBytes(), m.Disk.Read($"usr/src/hopper/{name}"));
        var map = LineMap.Read(m.Disk.Read($"usr/src/hopper/{name}.hsm"));
        log.WriteLine($"{map.Entries.Count} entries, {map.Files.Count} files, {m.Disk.Read($"usr/src/hopper/{name}.hsm").Length} bytes");
        var wrong = new List<string>();
        foreach (var (offset, place) in ide.Lines)
        {
            var at = map.At(offset);
            string want = $"{Path.GetFileName(place.File).ToLowerInvariant()}({place.Line})";
            string got = at == null ? "none" : $"{Path.GetFileName(at.Value.File)}({at.Value.Line})";
            if (want != got) wrong.Add($"0x{offset:X4}: the IDE's {want}, the map's {got}");
        }
        Assert.True(wrong.Count == 0, string.Join("\n", wrong.Take(20)) + $"\n({wrong.Count} of {ide.Lines.Count})");
        // the names: each global's kind, each method's named variables (the IDE's, in any order)
        Assert.Equal(ide.Globals, map.Globals);
        var byOffset = ide.Methods.ToDictionary(m => m.Value, m => m.Key);
        var gotNames = map.Variables.Select(v => $"{byOffset[v.Function]} {v.Slot} {v.Kind} {v.Name}").OrderBy(s => s, StringComparer.Ordinal);
        var wantNames = ide.Variables.Select(v => $"{v.Method} {v.Slot} {v.Kind} {v.Name}").OrderBy(s => s, StringComparer.Ordinal);
        Assert.Equal(wantNames, gotNames);
    }

    /// <summary>A fault in a program built with hc -g names its source line (hvm chains hd -l).</summary>
    [Fact]
    public void AFaultNamesItsLine()
    {
        const string bad = "program Bad\n{\n    uses \"/Source/System/IO\"\n    Hopper()\n    {\n        int zero = 0;\n        int x = 7 / zero;\n    }\n}\n";
        var m = Card(disk => disk.Write("bin/hd", Builds.Applet("Hopper/VM/hd.asm").Image, true), ("usr/src/hopper/bad.hs", bad));
        m.Command("cd /usr/src/hopper");
        Run(m, "hc bad");
        string plain = Run(m, "hvm bad");
        Assert.Matches(@"fault 0x04 at 0x[0-9A-F]{4}\n$", plain);   // no map: no line
        Run(m, "hc -g bad");
        Assert.Equal("/usr/src/hopper/bad.hs(7)\n", Run(m, "hd -l bad 0x000A"));
        string text = Run(m, "hvm bad");
        Assert.Matches(@"fault 0x04 at 0x[0-9A-F]{4}\n/usr/src/hopper/bad\.hs\(7\)\n$", text);
        Assert.Equal("usage: hd name\nusage: hd -l name offset\n", Run(m, "hd"));
    }

    /// <summary>
    /// The board compiler's speed: hc NAME, from the Enter to the prompt after hasm's "NAME Created"
    /// (all four passes and their loading), against the recorded cycles (10% guard, as the
    /// benchmarks have).
    /// </summary>
    [Theory]
    [InlineData("hello", Recorded.Hello)]
    [InlineData("files", Recorded.Files)]
    [InlineData("crunch", Recorded.Crunch)]
    public void CompileCycles(string name, long recorded)
    {
        var m = Card();
        m.Command("cd /usr/src/hopper");
        m.Mark();
        m.Type($"hc {name}\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor($"{name} Created\n", 4_000_000_000);
        m.WaitFor("$ ", 50_000_000);
        long cycles = m.LastMatchCycle - start;
        log.WriteLine($"hc {name}: {cycles:N0} cycles, {cycles / (double)HopperSbcV2.FastClockHz:F3} s at 14.7456 MHz");
        Assert.True(cycles <= recorded * 11 / 10, $"hc {name}: {cycles} cycles, recorded {recorded}");
    }

    /// <summary>The cycles CompileCycles measured (stage 6 brings them down).</summary>
    private static class Recorded
    {
        public const long Hello = 7_207_312;
        public const long Files = 13_608_550;
        public const long Crunch = 8_825_165;
    }

    /// <summary>Small programs, each for what the samples and benchmarks do not use.</summary>
    public static readonly Dictionary<string, string> Probes = new()
    {
        ["consts"] = """
            program Consts
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                const string greeting = "Hello" + ", " + "World";
                const float half = 1.0 / 2.0;
                const float three = 3;
                Hopper()
                {
                    float f = 2.5 * 4.0 - 1.0;
                    float g = -half;
                    bool b = 1.5 < 2.5;
                    string s = greeting + '!';
                    int i = int(7.9);
                    float h = float(3) / 2;
                    bool same = "ab" == "a" + "b";
                    long big = long(100000) * 3;
                    IO.WriteLn(s + i.ToString() + big.ToString());
                    if (b && same && (f > g) && (h > three)) { IO.WriteLn("yes"); }
                }
            }
            """,
        ["enums"] = """
            program Enums
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                enum Color { Red, Green = 5, Blue }
                flags Style { Bold = 1, Italic = 2, Under = 4 }
                Hopper()
                {
                    Color c = Color.Blue;
                    Style s = Style.Bold | Style.Under;
                    int n = 5;
                    Color d = Color(n);
                    uint u = uint(c);
                    if (c == Color.Blue) { IO.WriteLn("blue"); }
                    if ((s & Style.Bold) != Style(0)) { IO.WriteLn("bold"); }
                    Style t = ~Style.Italic;
                    float f = float(n) * 2.0;
                    int back = int(f);
                    byte b = byte(f);
                    long l = long(f);
                    uint w = uint(f);
                    float g = float(l);
                    IO.WriteLn(u.ToString() + back.ToString());
                }
            }
            """,
        ["switches"] = """
            program Switches
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                int Classify(char ch)
                {
                    switch (ch)
                    {
                        case 'a'..'z': { return 1; }
                        case '0', '1':
                        case '2': { return 2; }
                    }
                    return 0;
                }
                string Name(uint n)
                {
                    switch (n)
                    {
                        case 1: { return "one"; }
                        case 2, 3: { IO.WriteLn("few"); }
                        default: { return "many"; }
                    }
                    return "two or three";
                }
                int Forever()
                {
                    loop
                    {
                        return 5;
                    }
                }
                Hopper()
                {
                    string s = "b";
                    switch (s)
                    {
                        case "a": { IO.WriteLn("A"); }
                        case "b": { IO.WriteLn("B"); }
                    }
                    long l = 5;
                    switch (l) { case 5: { IO.WriteLn("five"); } }
                    IO.WriteLn(Name(2) + Classify('q').ToString() + Forever().ToString());
                }
            }
            """,
        ["properties"] = """
            program Properties
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "/Source/System/Memory"
                uses "/Source/System/Time"
                uses "/Source/System/String"
                uses "/Source/System/Directory"
                uint count;
                uint Twice { get { return count + count; } }
                Hopper()
                {
                    count = 4;
                    uint free = Memory.Available;
                    long start = Time.Millis;
                    string s = "";
                    if (s.IsEmpty && !"x".IsEmpty) { IO.WriteLn(Twice.ToString()); }
                    if (IO.IsAvailable) { IO.WriteLn("key"); }
                    IO.WriteLn(System.CurrentDirectory + (Time.Seconds - start).ToString() + free.ToString());
                    if (Directory.Exists("/bin")) { IO.WriteLn("bin"); }
                }
            }
            """,
        ["refs"] = """
            program Refs
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                int total;
                Swap(ref int a, ref int b) { int t = a; a = b; b = t; }
                Add(ref int sum, int v) { sum = sum + v; }
                Twice(ref int sum) { Add(ref sum, sum); }
                Hopper()
                {
                    int x = 1;
                    int y = 2;
                    Swap(ref x, ref y);
                    Add(ref total, x);
                    Twice(ref total);
                    Twice(ref y);
                    IO.WriteLn(x.ToString() + y.ToString() + total.ToString());
                }
            }
            """,
        ["longrefs"] = """
            program LongRefs
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                long total;
                float scale;
                Swap(ref long a, ref long b) { long t = a; a = b; b = t; }
                Add(ref long sum, long v) { sum = sum + v; sum += 1; }
                Twice(ref long sum, int n) { Add(ref sum, sum); }
                Half(ref float x) { x = x / 2.0; }
                Hopper()
                {
                    long x = 100000;
                    long y = -2;
                    Swap(ref x, ref y);
                    Add(ref total, y);
                    Twice(ref total, 1);
                    Twice(ref y, 2);
                    float f = 3.0;
                    Half(ref f);
                    scale = 5.0;
                    Half(ref scale);
                    IO.WriteLn(x.ToString() + " " + y.ToString() + " " + total.ToString() + " " + f.ToString() + " " + scale.ToString());
                }
            }
            """,
        ["setters"] = """
            program Setters
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uint count;
                string text;
                long big;
                uint Count { get { return count; } set { count = value; } }
                string Text { get { return text; } set { text = value + "."; } }
                long Big { get { return big; } set { big = value * 2; } }
                uint Reset { get { return 0; } set { count = 0; } }
                Hopper()
                {
                    Count = 5;
                    Count += 2;
                    Count++;
                    Text = "a";
                    Text += "b";
                    Big = 21;
                    Big -= 1;
                    IO.WriteLn(Count.ToString() + " " + Text + " " + Big.ToString());
                    Reset = 9;
                    IO.WriteLn(count.ToString());
                }
            }
            """,
    };

    /// <summary>hc -r builds the program, then runs it through hvm.</summary>
    [Fact]
    public void HcRunsWhatItBuilds()
    {
        var m = Card();
        m.Command("cd /usr/src/hopper");
        string text = Run(m, "hc -r hello");
        Assert.Contains("hello Created\nHello, World!\n", text);
        Assert.Contains("usage: hc [-r] [-g] name", Run(m, "hc -x hello"));
    }

    [Theory]
    [InlineData("consts")]
    [InlineData("enums")]
    [InlineData("properties")]
    [InlineData("refs")]
    [InlineData("longrefs")]
    [InlineData("setters")]
    [InlineData("switches")]
    public void Hc2CompilesWhatTheIdeCompiles(string name)
    {
        string folder = Path.Combine(Path.GetTempPath(), "hc2probes");
        Directory.CreateDirectory(folder);
        string path = Path.Combine(folder, name + ".hs");
        File.WriteAllText(path, Probes[name]);
        var ide = HopperCompiler.Compile(path, new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        SameAsTheIde(name, ide, Card(($"usr/src/hopper/{name}.hs", Probes[name])));
    }

    /// <summary>Unit.Property = value: another unit's property set, as the IDE compiles it.</summary>
    [Fact]
    public void Hc2SetsAnotherUnitsProperty()
    {
        const string meter = """
            unit Meter
            {
                uint level;
                uint Level { get { return level; } set { level = value; } }
            }
            """;
        const string gauge = """
            program Gauge
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "meter"
                Hopper()
                {
                    Meter.Level = 4;
                    Meter.Level += 3;
                    IO.WriteLn(Meter.Level.ToString());
                }
            }
            """;
        string folder = Path.Combine(Path.GetTempPath(), "hc2gauge");
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder, "meter.hs"), meter);
        File.WriteAllText(Path.Combine(folder, "gauge.hs"), gauge);
        var ide = HopperCompiler.Compile(Path.Combine(folder, "gauge.hs"), new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        SameAsTheIde("gauge", ide, Card(("usr/src/hopper/gauge.hs", gauge), ("usr/src/hopper/meter.hs", meter)));
    }

    /// <summary>hc on the board makes the program the IDE made: its hasm source line for line, its bytes.</summary>
    /// <summary>
    /// The library's members that no sample uses, in programs of their own (tests/TestData/Hopper):
    /// hc compiles each to the IDE's instructions.
    /// </summary>
    [Theory]
    [InlineData("Reading.hs")]
    [InlineData("Strings1.hs")]
    [InlineData("Strings2.hs")]
    [InlineData("AllText.hs")]
    [InlineData("WholeFiles.hs")]
    [InlineData("Angles.hs")]
    [InlineData("Bits.hs")]
    public void HcCompilesTheLibraryAsTheIde(string file)
    {
        string path = TestPaths.Repo(Path.Combine("tests", "TestData", "Hopper", file));
        string name = Path.GetFileNameWithoutExtension(file).ToLowerInvariant();
        var ide = HopperCompiler.Compile(path, new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        SameAsTheIde(name, ide, Card(("usr/src/hopper/" + name + ".hs", File.ReadAllText(path))));
    }

    private void SameAsTheIde(string name, HopperResult ide, BiosMachine m)
    {
        Assert.True(ide.Success, string.Join("\n", ide.Messages));
        m.Command("cd /usr/src/hopper");
        // hc chains hc2, which chains hc3, which chains hasm
        string said = Run(m, "hc " + name);
        Assert.Contains($"{name} Created", said);
        var files = m.Disk.AllFiles().Select(f => f.Path).ToList();
        Assert.True(files.Contains($"/usr/src/hopper/{name}.hsa"), said + "\n" + string.Join("\n", files.Where(f => f.Contains("hopper/" + name))));
        string hsa = Encoding.ASCII.GetString(m.Disk.Read($"usr/src/hopper/{name}.hsa"));
        log.WriteLine(hsa);
        Assert.Equal(Lines(ide.Hasm), Lines(hsa));
        // hc3 and hasm ran after it (chained): the passes' files let go; the program, the IDE's bytes
        Assert.DoesNotContain($"/usr/src/hopper/{name}.hsy", files);
        Assert.DoesNotContain($"/usr/src/hopper/{name}.hst", files);
        Assert.Equal(ide.Program!.ToBytes(), m.Disk.Read($"usr/src/hopper/{name}"));
    }
}
