using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Hopper programs compiled by the IDE's <see cref="HopperCompiler"/> and run by vm on the emulated
/// board: each language feature, one program each, and what it must print.
/// </summary>
public class HopperTests
{
    private readonly ITestOutputHelper log;

    public HopperTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>When set (by OpcodeAuditTests), each program's text Compile is given is kept here.</summary>
    internal static List<string>? Captured;

    /// <summary>Compiles the program's text against the library in Applets/Hopper.</summary>
    internal static HopperResult Compile(string source)
    {
        lock (typeof(HopperTests)) { Captured?.Add(source); }
        string path = Path.Combine(TestPaths.Repo("Applets/Hopper"), "Probe.hs");
        var result = HopperCompiler.Compile(path, new HopperOptions
        {
            Root = TestPaths.Repo("Applets/Hopper"),
            ReadFile = p => p == path ? source : File.Exists(p) ? File.ReadAllText(p) : null,
        });
        Assert.True(result.Success, string.Join("\n", result.Messages) + "\n" + result.Hasm);
        return result;
    }

    private string Run(string body, string declarations = "", string command = "prog", Action<BiosMachine>? setUp = null)
    {
        var result = Compile($$"""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "/Source/System/Memory"
                uses "/Source/System/File"
                uses "/Source/System/Directory"
                uses "/Source/System/Path"
                uses "/Source/System/Runtime"
                uses "/Source/System/Input"
                uses "/Source/System/FloatInput"
                uses "/Source/System/Text"
                uses "/Source/System/FileText"
                uses "/Source/System/Trig"
            {{declarations}}
                Hopper()
                {
            {{body}}
                }
            }
            """);
        log.WriteLine(result.Hasm);
        return HvmTests.RunProgram(log, result.Program!, command, setUp: setUp);
    }

    /// <summary>
    /// IO.Read, IO.IsAvailable and IO.IsBreak leave the value stack as it was (the services take
    /// the stack's pointer from SPX, as every service does): what is on it before them is there after.
    /// </summary>
    [Fact]
    public void ReadingKeysKeepsTheValueStack()
    {
        var result = Compile("""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                Hopper()
                {
                    uint a = 1234;
                    loop { if (IO.IsAvailable) { break; } }
                    char c = IO.Read();
                    bool b = IO.IsBreak();
                    char d = IO.Read();
                    IO.WriteLn(a.ToString() + " " + c + d + " " + (b ? "break" : "no break"));
                }
            }
            """);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("prog", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        m.Mark();
        m.Type("hvm prog\r");
        m.WaitFor("\n");
        m.Run(2_000_000);
        m.Type("xy");
        string text = m.WaitFor(m.Prompt, 50_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.StartsWith("1234 xy no break\n", text);
    }

    /// <summary>
    /// The fused forms the optimiser makes (ASETGLI, ADDLW, ADDLLJLELI) give what the instructions
    /// they replace give: a byte constant into byte and word arrays, a negative int added to a long,
    /// a while loop's step and test; and they fault as those do.
    /// </summary>
    [Fact]
    public void FusedFormsComputeAsTheInstructionsTheyReplace()
    {
        Assert.Equal("7 200 0 | -4501500 2147483647 | 0 3 6 9 12 15\n", Run("""
            uint i = 2;
            bytes[i] = 7;
            words[i] = 200;
            IO.Write(bytes[i].ToString() + " " + words[i].ToString());
            words[i] = 0;
            IO.Write(" " + words[i].ToString() + " | ");
            long s = 0;
            int j;
            for (j = -1; j >= -3000; j--) { s = s + j; }
            long t = 2147483646;
            j = 1;
            t = t + j;
            IO.Write(s.ToString() + " " + t.ToString() + " |");
            int k = 0;
            int step = 3;
            while (k <= 15)
            {
                IO.Write(" " + k.ToString());
                k = k + step;
            }
            IO.WriteLn("");
            """, "    byte[10] bytes;\n    uint[10] words;\n"));
    }

    [Theory]
    [InlineData("int k = 32760; int p = 10; while (k <= 32767) { k = k + p; }")]
    [InlineData("long s = 2147483647; int j = 1; s = s + j;")]
    public void FusedFormsFaultOnOverflow(string body)
    {
        Assert.StartsWith("fault 0x0D at 0x", Run(body).TrimStart());
    }

    /// <summary>
    /// #define UNCHECKED (§9.2): + - * ++ -- op= and unary minus wrap in the program's own units, a
    /// byte target modulo 256, int and uint modulo 65,536, long modulo 2^32; without it they fault.
    /// </summary>
    [Fact]
    public void UncheckedArithmeticWraps()
    {
        string body = """
            int i = 32767;
            i = i + 1;
            IO.Write(i.ToString() + " ");
            i = -32768;
            i--;
            IO.Write(i.ToString() + " ");
            uint u = 0;
            u = u - 1;
            IO.Write(u.ToString() + " ");
            u = 300;
            u = u * 300;
            IO.Write(u.ToString() + " ");
            byte b = 250;
            b += 10;
            IO.Write(b.ToString() + " ");
            int m = -32768;
            m = -m;
            IO.Write(m.ToString() + " ");
            long l = 2147483647;
            l = l + 1;
            IO.WriteLn(l.ToString());
            """;
        Assert.Equal("-32768 32767 65535 24464 4 -32768 -2147483648\n", Run("#define UNCHECKED\n" + body).Replace("\r", ""));
        Assert.StartsWith("fault 0x0D at 0x", Run(body).TrimStart());
    }

    [Fact]
    public void HelloWorld()
    {
        Assert.Equal("Hello, World!\n", Run("""IO.WriteLn("Hello, World!");"""));
    }

    [Fact]
    public void IntegersMeetAndWiden()
    {
        Assert.Equal("1234 -3 -1 -3 1 true true 300 100000 60000 8 4080 16377 48 -5 240\n", Run("""
            int a = 1000;
            uint u = 40000;
            byte b = 200;
            long l = 50000;
            IO.Write((a + 234).ToString() + " ");
            IO.Write((-7 / 2).ToString() + " ");
            a = -7;
            IO.Write((a % 3).ToString() + " ");
            IO.Write((a / 2).ToString() + " ");
            IO.Write((7 % -3).ToString() + " ");
            IO.Write((u > a).ToString() + " ");
            IO.Write((u > -1).ToString() + " ");
            IO.Write((b + 100).ToString() + " ");
            IO.Write((l * 2).ToString() + " ");
            IO.Write((u + b * 100).ToString() + " ");
            IO.Write((b & 0x0F).ToString() + " ");
            IO.Write((0x0F00 | 0x00F0).ToString() + " ");
            IO.Write((a << 2 >> 2).ToString() + " ");
            IO.Write((3 << 4).ToString() + " ");
            int m = -5;
            IO.Write(m.ToString() + " ");
            IO.WriteLn((~byte(0x0F)).ToString());
            """));
    }

    [Fact]
    public void LongsCarryAndCompare()
    {
        Assert.Equal("500500 -2147483648 70000 true -70000 1 65536\n", Run("""
            long s = 0;
            for (int j = 1; j <= 1000; j++)
            {
                s += j;
            }
            IO.Write(s.ToString() + " ");
            long low = -2147483647;
            low--;
            IO.Write(low.ToString() + " ");
            uint u = 35000;
            long t = u;
            t = t + u;
            IO.Write(t.ToString() + " ");
            IO.Write((t > 65535).ToString() + " ");
            IO.Write((-t).ToString() + " ");
            IO.Write((t / 70000).ToString() + " ");
            IO.WriteLn((long(65535) + 1).ToString());
            """));
    }

    /// <summary>long's &amp; | ^ ~ &lt;&lt; &gt;&gt; and strings' ordering (tests/TestData/Hopper/Bits.hs).</summary>
    [Fact]
    public void LongBitsAndStringOrdering()
    {
        var result = HopperCompiler.Compile(TestPaths.Repo("tests/TestData/Hopper/Bits.hs"), new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal("218367497 14465688 -1851608128 -16777216 1\nbefore\n!truetruetruetrue\n",
            HvmTests.RunProgram(log, result.Program!, "prog"));
    }

    /// <summary>A long's shift count past 31 faults, as an int's past 15 does.</summary>
    [Fact]
    public void ALongShiftPast31Faults()
    {
        string text = Run("""
            long l = 1;
            int n = 31;
            IO.WriteLn((l << n).ToString());
            n++;
            IO.WriteLn((l >> n).ToString());
            """);
        Assert.StartsWith("-2147483648\n", text);
        Assert.Contains("0x0D", text);
    }

    [Fact]
    public void StringsAndChars()
    {
        Assert.Equal("Hopper! 7 p true false Hop er! x+ A z true 42 false HOP\n", Run("""
            string s = "Hop";
            s = s + "per";
            s += '!';
            IO.Write(s + " ");
            IO.Write(s.Length.ToString() + " ");
            IO.Write(s[3].ToString() + " ");
            IO.Write((s == "Hopper!").ToString() + " ");
            IO.Write((s != "Hopper!").ToString() + " ");
            IO.Write(s.Substring(0, 3) + " ");
            IO.Write(s.Substring(4) + " ");
            char c = 'x';
            IO.Write(c + "+ ");
            IO.Write(Char.ToUpper('a').ToString() + " ");
            IO.Write('Z'.ToLower().ToString() + " ");
            IO.Write('7'.IsDigit().ToString() + " ");
            IO.Write(byte(42).ToString() + " ");
            string empty;
            IO.Write((!empty.IsEmpty).ToString() + " ");
            string up;
            for (uint i = 0; i < 3; i++)
            {
                up += s[i].ToUpper();
            }
            IO.WriteLn(up);
            """));
    }

    [Fact]
    public void ArraysAreValues()
    {
        Assert.Equal("10 0 5 45 3 255 3\n", Run("""
            int[10] a;
            for (int i = 0; i < 10; i++)
            {
                a[i] = i;
            }
            IO.Write(a.Count.ToString() + " ");
            int[] b = a;
            b[0] = 5;
            IO.Write(a[0].ToString() + " ");
            IO.Write(b[0].ToString() + " ");
            IO.Write(Sum(a).ToString() + " ");
            bytes[1] += 3;
            IO.Write(bytes[1].ToString() + " ");
            bytes[2] = 255;
            IO.Write(bytes[2].ToString() + " ");
            IO.WriteLn(bytes.Count.ToString());
            """, """
                byte[3] bytes;

                int Sum(int[] values)
                {
                    int total = 0;
                    for (uint i = 0; i < values.Count; i++)
                    {
                        total += values[i];
                    }
                    return total;
                }
            """));
    }

    [Fact]
    public void Statements()
    {
        Assert.Equal("small medium large | 1 3 5 7 9 | 0 1 2 | digit letter other other | two one none | 6\n", Run("""
            uint[3] sizes;
            sizes[0] = 5;
            sizes[1] = 50;
            sizes[2] = 500;
            for (uint i = 0; i < sizes.Count; i++)
            {
                if (sizes[i] < 10)
                {
                    IO.Write("small ");
                }
                else if (sizes[i] < 100)
                {
                    IO.Write("medium ");
                }
                else
                {
                    IO.Write("large ");
                }
            }
            IO.Write("| ");
            int n = 0;
            while (n < 10)
            {
                n++;
                if ((n % 2) == 0)
                {
                    continue;
                }
                IO.Write(n.ToString() + " ");
            }
            IO.Write("| ");
            n = 0;
            loop
            {
                IO.Write(n.ToString() + " ");
                n++;
                if (n == 3)
                {
                    break;
                }
            }
            IO.Write("| ");
            string text = "7a#-";
            for (uint i = 0; i < text.Length; i++)
            {
                switch (text[i])
                {
                    case '0'..'9':
                    {
                        IO.Write("digit ");
                    }
                    case 'a'..'z', 'A'..'Z':
                    {
                        IO.Write("letter ");
                    }
                    default:
                    {
                        IO.Write("other ");
                    }
                }
            }
            IO.Write("| ");
            IO.Write(Name("2") + " " + Name("1") + " " + Name("x") + " | ");
            IO.WriteLn(Triangle(3).ToString());
            """, """
                string Name(string digit)
                {
                    switch (digit)
                    {
                        case "1":
                        {
                            return "one";
                        }
                        case "2":
                        {
                            return "two";
                        }
                    }
                    return "none";
                }

                uint Triangle(uint n)
                {
                    if (n == 0)
                    {
                        return 0;
                    }
                    return n + Triangle(n - 1);
                }
            """));
    }

    [Fact]
    public void MethodsOverloadsRefsAndGlobals()
    {
        Assert.Equal("int uint long string | 2 1 | 1001 42 | 100001 | -12 20\n", Run("""
            Show(-1);
            Show(40000);
            Show(long(5));
            Show("s");
            IO.Write("| ");
            int x = 1;
            int y = 2;
            Swap(ref x, ref y);
            IO.Write(x.ToString() + " " + y.ToString() + " | ");
            Bump(ref counter);
            IO.Write(counter.ToString() + " " + answer.ToString() + " | ");
            IO.Write(Big(100000).ToString() + " | ");
            IO.WriteLn(Int.Min(-12, 7).ToString() + " " + Int.Max(Int.Abs(-20), 3).ToString());
            """, """
                const int start = 1000;
                int counter = start;
                uint answer = Answer();

                uint Answer()
                {
                    return 42;
                }

                Show(int v) { IO.Write("int "); }
                Show(uint v) { IO.Write("uint "); }
                Show(long v) { IO.Write("long "); }
                Show(string v) { IO.Write("string "); }

                Swap(ref int a, ref int b)
                {
                    int t = a;
                    a = b;
                    b = t;
                }

                Bump(ref int c)
                {
                    c++;
                }

                long Big(long v)
                {
                    return v + 1;
                }
            """));
    }

    [Fact]
    public void RecordsAreValues()
    {
        Assert.Equal("3 10 4 7 abc 100000 5 1 7 8 10 2 true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                record Point { int x; int y; }
                record Line { Point a; Point b; string name; long length; uint[3] cells; }

                Point origin;

                int Sum(Line k)
                {
                    return k.a.x + k.b.y;
                }

                Work()
                {
                    Point p;
                    p.x = 3;
                    p.y = 4;
                    Point q = p;
                    q.x = 10;
                    IO.Write(p.x.ToString() + " " + q.x.ToString() + " ");
                    Line l;
                    l.a = p;
                    l.b.y = 7;
                    l.name = "ab";
                    l.name += 'c';
                    l.length = 100000;
                    l.cells[1] = 5;
                    l.cells[2]++;
                    IO.Write(l.a.y.ToString() + " " + l.b.y.ToString() + " " + l.name + " " + l.length.ToString() + " "
                        + l.cells[1].ToString() + " " + l.cells[2].ToString() + " ");
                    Line m = l;
                    m.b.y = 8;
                    IO.Write(l.b.y.ToString() + " " + m.b.y.ToString() + " ");
                    IO.Write(Sum(l).ToString() + " ");
                    origin.x = 2;
                    IO.Write(origin.x.ToString() + " ");
                }
            """));
    }

    /// <summary>
    /// Dictionaries (Hopper_Language.md §3.7): keys in the order they came, a replaced value keeping
    /// its key's place, a removed key added again at the end; values, copied on change; foreach's
    /// pairs over the dictionary as the loop began; every object back on the heap.
    /// </summary>
    [Fact]
    public void DictionariesAreValues()
    {
        Assert.Equal("3 1 true false | b=20 a=11 c=3 | 2 c=3 b=20 | 0 | 17 8 | 100000 x | y=25 z=26 | 1 3 | 1 | true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                record Bag { <byte,string> names; }
                <uint,uint> counts;

                Show(<string,int> d)
                {
                    foreach (var p in d)
                    {
                        IO.Write(" " + p.key + "=" + p.value.ToString());
                    }
                }

                Work()
                {
                    <string,int> d;
                    d["b"] = 2;
                    d["a"] = 1;
                    d["c"] = 3;
                    IO.Write(d.Count.ToString() + " " + d["a"].ToString() + " " + d.Contains("c").ToString() + " " + d.Contains("z").ToString() + " |");
                    d["b"] = 20;
                    d["a"] += 10;
                    Show(d);
                    IO.Write(" | ");
                    <string,int> e = d;
                    e.Remove("a");
                    e.Remove("b");
                    e.Set("b", 20);
                    IO.Write(e.Count.ToString());
                    Show(e);
                    IO.Write(" | ");
                    e.Clear();
                    IO.Write(e.Count.ToString() + " | ");
                    <string,<int> > lists;
                    <int> seven;
                    seven.Append(7);
                    lists["s"] = seven;
                    lists["s"].Append(8);
                    IO.Write(seven.Count.ToString() + lists["s"][0].ToString() + " " + lists.Get("s")[1].ToString() + " | ");
                    <byte,long> big;
                    big[1] = 100000;
                    Bag bag;
                    bag.names[3] = "x";
                    IO.Write(big[1].ToString() + " " + bag.names[3] + " |");
                    <char,byte> letters;
                    letters['y'] = 25;
                    letters['z'] = 26;
                    foreach (var q in letters)
                    {
                        letters.Remove(q.key);
                        letters[q.key] = q.value;
                    }
                    foreach (var q in letters)
                    {
                        IO.Write(" " + q.key + "=" + q.value.ToString());
                    }
                    IO.Write(" | ");
                    counts[5] = 2;
                    counts[5] += 1;
                    IO.Write(counts.Count.ToString() + " " + counts[5].ToString() + " | ");
                    counts.Remove(5);
                    counts[6] = 1;
                    IO.Write(counts.Count.ToString() + " | ");
                    counts.Clear();
                }
            """));
    }

    /// <summary>
    /// Variants and types (Hopper_Language.md §3.8, §3.9, §5.4): a value boxed with its static type,
    /// unboxed by a cast or where its type is wanted, typeof of a plain value and of a variant, type
    /// values compared and switched on, a reference held in a variant; every object back on the heap.
    /// </summary>
    [Fact]
    public void VariantsHoldAValueWithItsType()
    {
        Assert.Equal("byte 5 | int -3 | long 100000 | string hi | list 2 | true false | uint 0x13 | byte type | Point 7 | 9 7 | unknown type 0x1A in Type.ToString() | true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn(" | " + (Memory.Available == before).ToString());
            """, """
                record Point { int x; int y; }
                variant held;

                string Show(variant v)
                {
                    return typeof(v).ToString() + " " + v.ToString();
                }

                Work()
                {
                    variant v = 5;
                    IO.Write(Show(v) + " | ");
                    int minus = -3;
                    IO.Write(Show(minus) + " | ");
                    long big = 100000;
                    variant b = big;
                    IO.Write(Show(b) + " | ");
                    IO.Write(Show("hi") + " | ");
                    <int> numbers;
                    numbers.Append(1);
                    numbers.Append(2);
                    variant l = numbers;
                    <int> back = l;
                    IO.Write(typeof(l).ToString() + " " + back.Count.ToString() + " | ");
                    type t = typeof(minus);
                    IO.Write((t == int).ToString() + " " + (t == uint).ToString() + " | ");
                    IO.Write(typeof(40000).ToString() + " 0x" + byte(byte(dictionary) >> 4).ToHex() + (byte(dictionary) & 15).ToHex() + " | ");
                    switch (typeof(held))
                    {
                        case byte: { IO.Write("byte"); }
                    }
                    IO.Write(" " + typeof(t).ToString() + " | ");
                    Point p;
                    p.x = 7;
                    variant boxed = p;
                    Point q = boxed;
                    IO.Write(typeof(boxed).ToString() == "record" ? "Point " : "? ");
                    IO.Write(q.x.ToString() + " | ");
                    <variant> mixed;
                    mixed.Append(9);
                    mixed.Append(q.x);
                    IO.Write(mixed[0].ToString() + " " + mixed[1].ToString() + " | ");
                    byte n = 26;
                    IO.Write(type(n).ToString());
                }
            """));
    }

    [Theory]
    [InlineData("variant v = 5; uint u = v;")]
    [InlineData("int i = 3; variant v = i; byte b = byte(v);")]
    [InlineData("variant v = \"s\"; <int> l = v;")]
    public void UnboxingAnotherTypeFaults(string body)
    {
        Assert.StartsWith("fault 0x09 at 0x", Run(body).TrimStart());
    }

    /// <summary>
    /// A ref parameter of an object type (Hopper_Language.md §4.5): the callee reads and changes the
    /// caller's variable, a string, a list, a dictionary, a record, an array, a global; passed on by
    /// ref again; every object back on the heap.
    /// </summary>
    [Fact]
    public void RefParametersChangeTheCallersObjects()
    {
        Assert.Equal("abxx 3 2 9 7 5 gg | true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn(" | " + (Memory.Available == before).ToString());
            """, """
                record Point { int x; int y; }
                string title = "g";

                Grow(ref string s) { s = s + "x"; }
                GrowTwice(ref string s) { Grow(ref s); Grow(ref s); }
                Add(ref <uint> l) { l.Append(l.Count); }
                Count(ref <string,uint> d) { d["n"] = d.Count; d.Set("m", 9); }
                Move(ref Point p) { p.x = 7; }
                Poke(ref byte[] a) { a[2] = 5; }

                Work()
                {
                    string s = "ab";
                    GrowTwice(ref s);
                    <uint> l;
                    Add(ref l);
                    Add(ref l);
                    Add(ref l);
                    <string,uint> d;
                    Count(ref d);
                    Point p;
                    Move(ref p);
                    byte[4] a;
                    Poke(ref a);
                    Grow(ref title);
                    title = title.Substring(0, 1);
                    title = title + title;
                    IO.Write(s + " " + l.Count.ToString() + " " + l[2].ToString() + " " + d["m"].ToString() + " "
                        + p.x.ToString() + " " + a[2].ToString() + " " + title);
                    title = "g";
                }
            """));
    }

    /// <summary>
    /// The typed byte-array forms (AGETGLB ASETGLB ASETGLIB AGETLLB ASETLLB): elements by a local
    /// index in local and global bool, byte and char arrays, an array copied before a change while
    /// another holds it, and fault 0x02 outside the array.
    /// </summary>
    [Fact]
    public void ByteArraysByALocalIndex()
    {
        Assert.Equal("7 9 true z | 7 8 | 3 true\n", Run("""
            byte[4] local;
            uint i = 2;
            local[i] = 7;
            gb[i] = 9;
            marks[i] = true;
            chars[i] = 'z';
            IO.Write(local[i].ToString() + " " + gb[i].ToString() + " " + marks[i].ToString() + " " + chars[i] + " | ");
            byte[4] copy = local;
            copy[i] = 8;
            IO.Write(local[i].ToString() + " " + copy[i].ToString() + " | ");
            i = 3;
            gb[i] = 3;
            marks[i] = true;
            IO.WriteLn(gb[i].ToString() + " " + marks[i].ToString());
            """, "    byte[4] gb;\n    bool[4] marks;\n    char[4] chars;\n"));
    }

    /// <summary>
    /// The typed word-array forms (AGETGL ASETGL AGETLL ASETLL): a word element by a local index keeps
    /// its high byte, in local and global int and uint arrays.
    /// </summary>
    [Fact]
    public void WordArraysByALocalIndex()
    {
        Assert.Equal("-300 1000 | -3 65535\n", Run("""
            int[4] local;
            uint i = 2;
            local[i] = -300;
            gw[i] = 1000;
            IO.Write(local[i].ToString() + " " + gw[i].ToString() + " | ");
            byte j = 3;
            gi[j] = -3;
            gw[j] = 65535;
            IO.WriteLn(gi[j].ToString() + " " + gw[j].ToString());
            """, "    uint[4] gw;\n    int[4] gi;\n"));
    }

    /// <summary>
    /// A word array of 256 elements and more gets room for all of them (two bytes each): filling it
    /// leaves the array made after it as it was.
    /// </summary>
    [Fact]
    public void LongWordArraysHaveRoomForEveryElement()
    {
        Assert.Equal("299 44850 | 7 7 7 7\n", Run("""
            for (uint i = 0; i < 4; i++) { after[i] = 7; }
            for (uint i = 0; i < 300; i++) { big[i] = i; }
            uint sum = 0;
            for (uint i = 0; i < 300; i++) { sum = sum + big[i]; }
            IO.WriteLn(big[299].ToString() + " " + sum.ToString() + " | " + after[0].ToString() + " " + after[1].ToString()
                + " " + after[2].ToString() + " " + after[3].ToString());
            """, "    uint[300] big;\n    uint[4] after;\n"));
    }

    [Theory]
    [InlineData("byte[4] a;\n uint i = 4;\n a[i] = 1;")]
    [InlineData("byte[4] a;\n uint i = 4;\n byte b = a[i];")]
    [InlineData("uint i = 4;\n gb[i] = 0;")]
    [InlineData("uint i = 4;\n byte b = gb[i];")]
    public void ByteArraysFaultOutsideByALocalIndex(string body)
    {
        Assert.StartsWith("fault 0x02 at 0x", Run(body, "    byte[4] gb;\n").TrimStart());
    }

    /// <summary>
    /// The instructions the opcode audit found cold, behind EXT now, compute as they did: XOR, NEG,
    /// DIV, MOD, ADDULL, AGETLL, AGETLLB, ASETLLB, PSUBI, DROP, JGTU, and near and (a long body) far
    /// AGETGLBJZB and JNZ, whose sizes the jumps' reach counts with the EXT byte.
    /// </summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void TheColdFormsBehindExtComputeAsBefore(bool far)
    {
        string filler = far ? string.Concat(Enumerable.Repeat("            spare = spare + 1;\n", 40)) : "";
        string text = Run($$"""
            int spare = 0;
            int a = 7;
            int b = -3;
            int x = a ^ 5;
            int n = -a;
            int d = (a + 1) / b;
            int m = (a + 1) % b;
            uint u = 5;
            uint v = 9;
            u = u + v;
            int[4] la;
            byte[4] lb;
            uint k = 2;
            la[k] = 11;
            lb[k] = 12;
            int e = la[k] + lb[k];
            int p = a - 3;
            _ = Seven();
            uint w = 20;
            while (w > u)
            {
                w = w - 1;
            }
            uint i = 0;
            int count = 0;
            while (i < 10)
            {
                if (marks[i])
                {
                    count++;
            {{filler}}
                }
                i++;
            }
            bool going = true;
            int turns = 0;
            while (going)
            {
                turns++;
                going = turns < 3;
            {{filler}}
            }
            IO.WriteLn(x.ToString() + " " + n.ToString() + " " + d.ToString() + " " + m.ToString() + " " + u.ToString()
                + " " + e.ToString() + " " + p.ToString() + " " + w.ToString() + " " + count.ToString() + " " + turns.ToString());
            """, "    bool[10] marks;\n    int Seven() { marks[3] = true; marks[8] = true; return 7; }\n");
        Assert.Equal("2 -7 -2 2 14 23 4 14 2 3\n", text);
    }

    /// <summary>
    /// ADDSTL, STLPUSHL2, STLJMPB, PUSHLCALL and RET0 give what the instructions they fuse give, near
    /// and (a long loop body, STL and JMP) far; and ADDSTL's overflow faults.
    /// </summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void StoresCallsAndReturnsFusedComputeAsTheirParts(bool far)
    {
        string filler = far ? string.Concat(Enumerable.Repeat("            spare = spare + 1;\n", 40)) : "";
        Assert.Equal("9 18 115 true false 1 2 0\n", Run($$"""
            int spare = 0;
            int a = 7;
            int b = 2;
            int c = a + b;
            int d = c * 2;
            int e = d * b;
            int s = 7;
            while (s < 100)
            {
                s = s + e;
            }
            int g;
            int h;
            for (int k = 0; k < 2; k++)
            {
                if (k == 0) { g = 1; }
                else
                {
                    h = 2;
            {{filler}}
                }
            }
            IO.WriteLn(c.ToString() + " " + d.ToString() + " " + s.ToString() + " " + Odd(s).ToString() + " " + Odd(b).ToString()
                + " " + g.ToString() + " " + h.ToString() + " " + (spare % 40).ToString());
            """, "    bool Odd(int n) { if ((n & 1) == 1) { return true; } return false; }\n"));
        Assert.StartsWith("fault 0x0D at 0x", Run("int a = 32000;\n int b = 1000;\n int c = a + b;\n IO.WriteLn(c.ToString());").TrimStart());
    }

    /// <summary>
    /// JLTULL and JLEULL (two uint locals compared, past 32767 too) and RET0 and RETL before a
    /// shared label compute as their parts, near and (a long loop body: PUSHL2 and the inverse over
    /// a JMP) far.
    /// </summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void LocalComparesAndSharedReturnsComputeAsTheirParts(bool far)
    {
        string filler = far ? string.Concat(Enumerable.Repeat("            spare = spare + 1;\n", 40)) : "";
        Assert.Equal("5 6 40001 7 0 4 9 0\n", Run($$"""
            int spare = 0;
            uint i = 0;
            uint n = 5;
            while (i < n)
            {
                i++;
            {{filler}}
            }
            uint a = i;
            while (i <= n)
            {
                i++;
            {{filler}}
            }
            uint big = 40000;
            uint j = 39998;
            while (j <= big) { j++; }
            IO.WriteLn(a.ToString() + " " + i.ToString() + " " + j.ToString() + " " + Pick(true).ToString() + " " + Pick(false).ToString()
                + " " + Other(true, 4, 9).ToString() + " " + Other(false, 4, 9).ToString() + " " + (spare % 40).ToString());
            """, "    int Pick(bool b) { return b ? 7 : 0; }\n    int Other(bool b, int x, int y) { return b ? x : y; }\n"));
    }

    /// <summary>
    /// MOVL, AGETGLBJZB and ADDLWINCJLELI give what the instructions they fuse give, near and (a long
    /// body) far: a local copied, a byte array's element tested, a long sum's loop; and its overflow.
    /// </summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void FusedLoadsTestsAndSumsComputeAsTheirParts(bool far)
    {
        string filler = far ? string.Concat(Enumerable.Repeat("            spare = spare + 1;\n", 40)) : "";
        Assert.Equal("7 3 5050\n", Run($$"""
            int spare = 0;
            int a = 7;
            int c = a;
            marks[2] = true;
            marks[5] = true;
            marks[9] = true;
            int count = 0;
            uint i;
            for (i = 0; i <= 9; i++)
            {
                if (marks[i])
                {
                    count++;
            {{filler}}
                }
            }
            long s = 0;
            int j;
            for (j = 1; j <= 100; j++)
            {
                s = s + j;
            {{filler}}
            }
            IO.WriteLn(c.ToString() + " " + count.ToString() + " " + s.ToString());
            """, "    bool[10] marks;\n"));
    }

    [Fact]
    public void AFusedLongSumFaultsOnOverflow()
    {
        Assert.StartsWith("fault 0x0D at 0x", Run("long s = 2147483000; int j; for (j = 1; j <= 1000; j++) { s = s + j; }").TrimStart());
    }

    /// <summary>
    /// A for loop's index proved in range runs the unchecked forms (ASETGLIBU, AGETGLBJZBU) to the same
    /// answers; one past the array keeps its test and faults 0x02; RET2 (behind EXT) returns a long.
    /// </summary>
    [Fact]
    public void ProvedIndicesNeedNoBoundsTest()
    {
        Assert.Equal("5 4000000\n", Run("""
            uint count = 0;
            for (uint i = 0; i <= 9; i++)
            {
                marks[i] = (i & 1) == 0;
            }
            for (uint i = 0; i <= 9; i++)
            {
                if (marks[i]) { count++; }
            }
            IO.WriteLn(count.ToString() + " " + Big().ToString());
            """, "    bool[10] marks;\n    long Big() { long b = 2000000; return b + b; }\n"));
        Assert.StartsWith("fault 0x02 at 0x", Run("for (uint i = 0; i <= 10; i++) { marks[i] = true; }", "    bool[10] marks;\n").TrimStart());
    }

    /// <summary>
    /// RETL returns a local from frames with and without locals (Fibo's recursion among them); ~
    /// (COM, behind EXT) still complements.
    /// </summary>
    [Fact]
    public void ALocalReturnedByRetl()
    {
        Assert.Equal("987 7 3 -6\n", Run("""
            int five = 5;
            IO.WriteLn(Fibo(16).ToString() + " " + Pick(3, 4).ToString() + " " + Pick(3, 1).ToString() + " " + (~five).ToString());
            """, """
                uint Fibo(uint n) { if (n <= 1) { return n; } return Fibo(n - 1) + Fibo(n - 2); }
                uint Pick(uint a, uint b) { uint c = a + b; if (c > 5) { return c; } return a; }

            """));
    }

    /// <summary>
    /// Time.Millis and Time.Seconds push a long where the value stack is (they once pushed it where
    /// the service's number left X, and the next call faulted 0x07): the program carries on.
    /// </summary>
    [Fact]
    public void TimeIsALongOnTheStack()
    {
        Assert.Equal("true true 7\n", Run("""
            long start = Time.Millis;
            long seconds = Time.Seconds;
            uint sum = 0;
            for (uint i = 0; i < 100; i++) { sum = sum + i; }
            long end = Time.Millis;
            IO.WriteLn((end >= start).ToString() + " " + (seconds >= 0).ToString() + " " + Add(3, 4).ToString());
            """, "    uses \"/Source/System/Time\"\n    uint Add(uint a, uint b) { return a + b; }\n"));
    }

    /// <summary>
    /// A unit's method named as a list's change (Append, Insert, Remove, Clear) is the unit's when
    /// called through the unit's name: File.Append(f, s) as a statement.
    /// </summary>
    [Fact]
    public void AUnitsMethodNamedAsAListChange()
    {
        Assert.Equal("hi!\n", Run("""
            file f = File.Create("/note");
            File.Append(f, "hi");
            File.Append(f, '!');
            f.Flush();
            file g = File.Open("/note");
            IO.WriteLn(g.ReadLine());
            """));
    }

    /// <summary>
    /// The console units: Screen's VT100 sequences (only a changed colour sent), Keyboard's keys
    /// from bytes and an arrow's sequence (with Releases, each key then its release), Sound's
    /// silence, UInt.Random's xorshift from 1, and Diagnostics.SetError's exit status.
    /// </summary>
    [Fact]
    public void TheConsoleUnits()
    {
        var result = Compile("""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "/Source/System/Screen"
                uses "/Source/System/Keyboard"
                uses "/Source/System/Sound"
                uses "/Source/System/Colour"
                Hopper()
                {
                    Screen.Clear();
                    Screen.ShowCursor = false;
                    Screen.DrawChar(2, 1, '#', Colour.Red, Colour.Black);
                    Screen.Print("ab", Colour.Red, Colour.Black);
                    Screen.SetCursor(0, 3);                    // nothing sent until something is written there
                    Keyboard.Releases = true;
                    uint up = uint(Keyboard.ReadKey());
                    uint released = uint(Keyboard.ReadKey());
                    uint q = uint(Keyboard.ReadKey());
                    bool more = Keyboard.IsAvailable;          // q's release is waiting
                    uint r1 = UInt.Random();
                    uint r2 = UInt.Random();
                    IO.WriteLn("|" + up.ToString() + " " + released.ToString() + " " + q.ToString() + " " + more.ToString()
                        + " " + Sound.Busy(0).ToString() + " " + r1.ToString() + " " + r2.ToString() + " " + Screen.ShowCursor.ToString());
                    Diagnostics.SetError(5);
                }
            }
            """);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("prog", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        m.Mark();
        m.Type("hvm prog\r\u001b[A");
        m.Run(20_000_000);
        m.Type("q");
        string text = m.WaitFor(m.Prompt, 400_000_000).Replace("\r", "");
        log.WriteLine(text.Replace("\u001b", "ESC"));
        Assert.Contains("\u001b[0m\u001b[2J\u001b[H\u001b[?25l", text);
        Assert.Contains("\u001b[2;3H\u001b[91m\u001b[40m#\u001b[1;1Hab|", text);            // DrawChar, then Print back at (0, 0): the colours sent once

        Assert.Contains("|57461 59509 113 true 0 385 24609 false\n", text);
        Assert.Equal(5, m.Sbc.PeekRam(0x0642));                                                    // Address.ExitStatus
    }

    /// <summary>
    /// A constant array (const byte[] X = { ... }) is a byte array the entry fills before Hopper():
    /// read by index, counted, passed as a byte[]; a constant string can be
    /// written as its bytes.
    /// </summary>
    [Fact]
    public void ConstantArraysAndStringsOfBytes()
    {
        Assert.Equal("4 17 6 AB! 65 4\n", Run("""
            uint sum = 0;
            for (uint i = 0; i < CELLS.Count; i++) { sum = sum + CELLS[i]; }
            IO.WriteLn(CELLS.Count.ToString() + " " + sum.ToString() + " " + Sum(EDGES).ToString() + " " + WORD + " " + byte(LETTERS[0]).ToString() + " " + LETTERS.Count.ToString());
            """, """
                const byte[] CELLS = { 1, 2, 0x04, 10, };
                const byte[] EDGES = { 3, 3 };
                const char[] LETTERS = { 'A', 'B', 'C', 'D' };
                const string WORD = { 0x41, 0x42, '!' };
                uint Sum(byte[] values)
                {
                    uint total = 0;
                    foreach (var v in values) { total = total + v; }
                    return total;
                }

            """));
    }

    /// <summary>A list's object element removed, then one appended: the removed one is let go once.</summary>
    [Fact]
    public void RemovingThenAppendingAStringLetsItGoOnce()
    {
        Assert.Equal("b true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn(" " + (Memory.Available == before).ToString());
            """, """
                Work()
                {
                    <string> l;
                    l.Append("a");
                    l.Remove(0);
                    l.Append("b");
                    IO.Write(l[0]);
                }
            """));
    }

    [Theory]
    [InlineData("<string,int> d; d[\"a\"] = 1; int v = d[\"b\"];")]
    [InlineData("<uint,int> d; d[1] = 1; d.Remove(2);")]
    public void DictionariesFaultOnAMissingKey(string body)
    {
        Assert.StartsWith("fault 0x03 at 0x", Run(body).TrimStart());
    }

    [Fact]
    public void ListsAreValues()
    {
        Assert.Equal("10 9 -1 104 az 100000 57 1110 3 0 true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                record Point { int x; int y; }
                record Bag { <int> items; }

                Work()
                {
                    <int> numbers;
                    for (int i = 0; i < 10; i++)
                    {
                        numbers.Append(i * i);
                    }
                    IO.Write(numbers.Count.ToString() + " " + numbers[3].ToString() + " ");
                    numbers.Insert(0, -1);
                    numbers.Remove(1);
                    numbers[2] += 100;
                    IO.Write(numbers[0].ToString() + " " + numbers[2].ToString() + " ");
                    <string> words;
                    words.Append("a");
                    words.Append("b");
                    <string> copy = words;
                    copy[0] = "z";
                    IO.Write(words[0] + copy[0] + " ");
                    <long> big;
                    big.Append(100000);
                    IO.Write(big[0].ToString() + " ");
                    <Point> points;
                    Point p;
                    p.x = 5;
                    points.Append(p);
                    points[0].x = 7;
                    IO.Write(p.x.ToString() + points[0].x.ToString() + " ");
                    < <int> > nested;
                    nested.Append(numbers);
                    nested[0].Append(5);
                    IO.Write(nested[0].Count.ToString() + numbers.Count.ToString() + " ");
                    Bag bag;
                    bag.items.Append(3);
                    IO.Write(bag.items[0].ToString() + " ");
                    words.Clear();
                    IO.Write(words.Count.ToString() + " ");
                }
            """));
    }

    [Fact]
    public void DelegatesCallTheirMethods()
    {
        Assert.Equal("7 12 hi! 30 3 x! true false\n", Run("""
            Operation op = Add;
            IO.Write(op(3, 4).ToString() + " ");
            op = Mul;
            IO.Write(op(3, 4).ToString() + " ");
            Notify n = Shout;
            n("hi");
            Operation[2] ops;
            ops[0] = Add;
            ops[1] = Mul;
            IO.Write(ops[1](5, 6).ToString() + " ");
            <Operation> actions;
            actions.Append(Add);
            IO.Write(actions[0](1, 2).ToString() + " ");
            Handler h;
            h.on = Shout;
            h.on("x");
            Operation same = Mul;
            IO.Write((op == same).ToString() + " ");
            IO.WriteLn((op == ops[0]).ToString());
            """, """
                delegate int Operation(int a, int b);
                delegate Notify(string s);
                record Handler { Notify on; }

                int Add(int a, int b) { return a + b; }
                int Mul(int a, int b) { return a * b; }
                Shout(string s) { IO.Write(s + "! "); }
            """));
    }

    [Fact]
    public void ForeachVisitsEachElement()
    {
        Assert.Equal("h-i- 6 10 a.b. 3 true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                Work()
                {
                    foreach (var c in "hi")
                    {
                        IO.Write(c);
                        IO.Write('-');
                    }
                    int[3] a;
                    a[0] = 1;
                    a[1] = 2;
                    a[2] = 3;
                    int sum = 0;
                    foreach (var x in a)
                    {
                        sum += x;
                    }
                    IO.Write(" " + sum.ToString() + " ");
                    <int> l;
                    for (int i = 1; i <= 4; i++) { l.Append(i); }
                    int total = 0;
                    foreach (var y in l)
                    {
                        l.Append(99);
                        if (y == 3) { continue; }
                        total += y;
                        if (y == 4) { break; }
                    }
                    IO.Write((total + 3).ToString() + " ");
                    <string> words;
                    words.Append("a");
                    words.Append("b");
                    foreach (var w in words)
                    {
                        IO.Write(w + ".");
                    }
                    IO.Write(" " + Find(words).ToString() + " ");
                }

                uint Find(<string> ws)
                {
                    uint n = 0;
                    foreach (var w in ws)
                    {
                        n++;
                        if (w == "b") { return n + 1; }
                    }
                    return 0;
                }
            """));
    }

    [Fact]
    public void EnumsAndFlags()
    {
        Assert.Equal("green 6 bold+under true 3 red blue 4\n", Run("""
            Colour c = Colour.Green;
            IO.Write(Name(c) + " ");
            IO.Write(uint(Colour.Blue).ToString() + " ");
            Style s = Style.Bold;
            s |= Style.Under;
            if ((s & Style.Italic) == Style.None) { IO.Write("bold+under "); }
            IO.Write((s != Style.None).ToString() + " ");
            Colour[4] cs;
            cs[1] = Colour.Blue;
            uint n = 3;
            IO.Write(n.ToString() + " ");
            IO.Write(Name(Colour(0)) + " " + Name(cs[1]) + " ");
            IO.WriteLn((uint(s) & 4).ToString());
            """, """
                enum Colour { Red, Green = 5, Blue }
                flags Style { None = 0, Bold = 1, Italic = 2, Under = 4 }

                string Name(Colour c)
                {
                    switch (c)
                    {
                        case Colour.Red: { return "red"; }
                        case Colour.Green: { return "green"; }
                    }
                    return "blue";
                }
            """));
    }

    [Theory]
    [InlineData("int i = -1;\n uint u = uint(i);", "08")]
    [InlineData("uint u = 40000;\n int i = int(u);", "08")]
    [InlineData("uint u = 256;\n byte b = byte(u);", "08")]
    [InlineData("int i = 32767;\n i++;", "0D")]
    [InlineData("uint u = 0;\n u--;", "0D")]
    [InlineData("byte b = 255;\n b += 1;", "0D")]
    [InlineData("long l = 70000;\n uint u = uint(l);", "0D")]
    [InlineData("int[3] a;\n int i = 3;\n a[i] = 1;", "02")]
    [InlineData("string s = \"abc\";\n uint i = 3;\n char c = s[i];", "05")]
    [InlineData("int z = 0;\n int q = 5 / z;", "04")]
    [InlineData("Diagnostics.Die(0x33);", "33")]
    public void FaultsStopTheProgram(string body, string fault)
    {
        Assert.StartsWith($"fault 0x{fault} at 0x", Run(body).TrimStart());
    }

    [Fact]
    public void ADelegateThatHoldsNoneFaults()
    {
        Assert.StartsWith("fault 0x0F at 0x", Run("Action a;\n a();", "    delegate Action();\n").TrimStart());
    }

    [Fact]
    public void ObjectsGoBackToTheHeap()
    {
        Assert.Equal("true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                Work()
                {
                    string s;
                    for (uint i = 0; i < 50; i++)
                    {
                        s = s + i.ToString();
                        string t = s.Substring(1);
                        int[10] a;
                        int[] b = a;
                        b[i % 10] = 1;
                    }
                    _ = Text(s);
                }

                string Text(string s)
                {
                    return s + "!";
                }
            """));
    }

    [Fact]
    public void FilesAreWrittenAndReadBack()
    {
        Assert.Equal("true false true 14 one.two.three. o false false true false false true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                Work()
                {
                    file f = File.Create("notes.txt");
                    IO.Write(f.IsValid().ToString() + " ");
                    f.Append("one");
                    f.Append(byte(10));
                    f.Append("two");
                    f.Append(byte(13));
                    f.Append(byte(10));
                    f.Append('t');
                    f.Append("hree");
                    f.Flush();
                    IO.Write(f.IsValid().ToString() + " ");
                    IO.Write(File.Exists("notes.txt").ToString() + " ");
                    IO.Write(File.GetSize("notes.txt").ToString() + " ");
                    file g = File.Open("notes.txt");
                    loop
                    {
                        string line = g.ReadLine();
                        if (!g.IsValid()) { break; }
                        IO.Write(line + ".");
                    }
                    IO.Write(" ");
                    g = File.Open("notes.txt");
                    IO.Write(char(g.Read()));
                    g.Append('x');                    // a reader cannot append: invalid from now on
                    IO.Write(" " + g.IsValid().ToString() + " ");
                    IO.Write(File.Open("nothing").IsValid().ToString() + " ");
                    IO.Write(File.Rename("notes.txt", "n2.txt").ToString() + " ");
                    IO.Write(File.Exists("notes.txt").ToString() + " ");
                    File.Delete("n2.txt");
                    IO.Write(File.Exists("n2.txt").ToString() + " ");
                }
                """));
    }

    [Fact]
    public void FoldersAreMadeAndListed()
    {
        Assert.Equal("true false true 2 1 /sub/a.txt /sub/b /sub/inner/ [] true / one,two, 2 true\n", Run("""
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                Work()
                {
                    Directory.Create("sub");
                    IO.Write(Directory.Exists("sub").ToString() + " ");
                    IO.Write(File.Exists("sub").ToString() + " ");
                    file f = File.Create("sub/a.txt");
                    f.Append("x");
                    f.Flush();
                    f = File.Create("/sub/b");
                    f.Flush();
                    Directory.Create("/sub/inner");
                    directory d = Directory.Open("sub");
                    IO.Write(d.IsValid().ToString() + " ");
                    IO.Write(d.GetFileCount().ToString() + " ");
                    IO.Write(d.GetDirectoryCount().ToString() + " ");
                    IO.Write(d.GetFile(0) + " " + d.GetFile(1) + " " + d.GetDirectory(0) + " ");
                    IO.Write("[" + d.GetFile(2) + "] ");
                    Directory.Delete("sub");                  // not empty: nothing
                    IO.Write(Directory.Exists("sub").ToString() + " ");
                    IO.Write(System.CurrentDirectory + " ");
                    foreach (var a in System.Arguments)
                    {
                        IO.Write(a + ",");
                    }
                    IO.Write(" " + System.Arguments.Count.ToString() + " ");
                }
                """, command: "prog one two"));
    }

    /// <summary>The root folder exists and opens: its folders (bin, which holds hvm) and its files.</summary>
    [Fact]
    public void TheRootFolderIsListed()
    {
        Assert.Equal("true true 1 /bin/ /prog\n", Run("""
            directory d = Directory.Open("/");
            IO.WriteLn(Directory.Exists("/").ToString() + " " + d.IsValid().ToString() + " " + d.GetDirectoryCount().ToString()
                + " " + d.GetDirectory(0) + " " + d.GetFile(0));
            """));
    }

    [Fact]
    public void PathsAreTakenApart()
    {
        Assert.Equal("b.txt|x|||/a/|/a/|/||/x|/a/b|/a/b|.txt|.|.profile|.\n", Run("""
            IO.Write(Path.GetFileName("/a/b.txt") + "|");
            IO.Write(Path.GetFileName("x") + "|");
            IO.Write(Path.GetFileName("/a/") + "|");
            IO.Write(Path.GetDirectoryName("b.txt") + "|");
            IO.Write(Path.GetDirectoryName("/a/b.txt") + "|");
            IO.Write(Path.GetDirectoryName("/a/b/") + "|");
            IO.Write(Path.GetDirectoryName("/x") + "|");
            IO.Write(Path.GetDirectoryName("/") + "|");
            IO.Write(Path.Combine("", "x") + "|");
            IO.Write(Path.Combine("/a", "/b") + "|");
            IO.Write(Path.Combine("/a/", "b") + "|");
            IO.Write(Path.GetExtension("/a/b.txt") + "|");
            IO.Write(Path.GetExtension("/a.b/c") + "|");
            IO.Write(Path.GetExtension(".profile") + "|");
            IO.WriteLn(Path.GetExtension(""));
            """));
    }

    [Fact]
    public void ASecondOpenFileFaults()
    {
        Assert.StartsWith("fault 0x11 at 0x", Run("""
            file f = File.Create("a");
            file g = File.Create("b");
            """).TrimStart());
    }

    [Fact]
    public void AFileLeftOpenIsWrittenWhenTheProgramEnds()
    {
        BiosMachine? board = null;
        Assert.Equal("", Run("""
            file f = File.Create("left");
            f.Append("kept");
            """, setUp: m => board = m));
        Assert.Equal("kept", System.Text.Encoding.ASCII.GetString(board!.Disk.Read("left")));
    }

    [Fact]
    public void ChainRunsALineAfterTheProgram()
    {
        BiosMachine? board = null;
        Assert.Equal("bye\n", Run("""
            Runtime.Chain("cd bin");
            IO.WriteLn("bye");
            """, setUp: m => board = m));
        Assert.Contains("cd bin\n/bin ", board!.WaitFor("/bin " + board.Prompt, 50_000_000).Replace("\r", ""));
    }

    /// <summary>Input's TryParseUInt, TryParseInt and TryParseByte against .NET's: each text's answer and value.</summary>
    [Fact]
    public void TryParseMatchesDotNet()
    {
        string[] texts = { "0", "7", "65535", "65536", "32767", "32768", "-32768", "-32769", "+12", "-0", "255", "256",
                           "", "-", "+", "12a", " 1", "007", "99999", "1-2" };
        var body = new System.Text.StringBuilder("uint u = 1;\n int i = 1;\n byte b = 1;\n");
        var expected = new System.Text.StringBuilder();
        foreach (string t in texts)
        {
            body.Append($"IO.WriteLn(Input.TryParseUInt(\"{t}\", ref u).ToString() + \" \" + u.ToString() + \" \" + Input.TryParseInt(\"{t}\", ref i).ToString() + \" \" + i.ToString() + \" \" + Input.TryParseByte(\"{t}\", ref b).ToString() + \" \" + b.ToString());\n");
            bool digits = t.Length > 0 && t.All(char.IsAsciiDigit);
            bool uok = digits && ushort.TryParse(t, out var uv);
            ushort.TryParse(t, out uv);
            bool iok = (t.Length > 0 && (t[0] is '+' or '-' ? t.Length > 1 && t[1..].All(char.IsAsciiDigit) : digits)) && short.TryParse(t, out _);
            short.TryParse(t, out var iv);
            bool bok = digits && byte.TryParse(t, out _);
            byte.TryParse(t, out var bv);
            expected.Append($"{(uok ? "true" : "false")} {(uok ? uv : lastU)} {(iok ? "true" : "false")} {(iok ? iv : lastI)} {(bok ? "true" : "false")} {(bok ? bv : lastB)}\n");
            if (uok) lastU = uv;
            if (iok) lastI = iv;
            if (bok) lastB = bv;
        }
        Assert.Equal(expected.ToString(), Run(body.ToString()));
    }
    private int lastU = 1, lastI = 1, lastB = 1;

    /// <summary>Input's TryParseLong against .NET's int.TryParse (digits, an optional sign): each text's answer and value.</summary>
    [Fact]
    public void TryParseLongMatchesDotNet()
    {
        string[] texts = { "0", "-0", "+7", "2147483647", "2147483648", "-2147483648", "-2147483649", "99999999999",
                           "", "-", "+", "12a", " 1", "007", "1-2", "-65536" };
        var body = new System.Text.StringBuilder("long l = 1;\n");
        var expected = new System.Text.StringBuilder();
        long last = 1;
        foreach (string t in texts)
        {
            body.Append($"IO.WriteLn(Input.TryParseLong(\"{t}\", ref l).ToString() + \" \" + l.ToString());\n");
            bool ok = (t.Length > 0 && (t[0] is '+' or '-' ? t.Length > 1 && t[1..].All(char.IsAsciiDigit) : t.All(char.IsAsciiDigit)))
                && int.TryParse(t, out int v);
            int.TryParse(t, out v);
            if (ok) last = v;
            expected.Append($"{(ok ? "true" : "false")} {last}\n");
        }
        Assert.Equal(expected.ToString(), Run(body.ToString()));
    }

    /// <summary>
    /// FloatInput's TryParseFloat: false for what is not a number, and within a millionth of the nearest
    /// float (the IDE's float.Parse of the same text) for what is.
    /// </summary>
    [Fact]
    public void TryParseFloatIsCloseToDotNet()
    {
        string[] numbers = { "0", "1", "-1", "3.14159", "+2.5", ".5", "5.", "0.001", "1e3", "2.5E-3", "-6.02e23", "1.5e-30", "2e30",
                             "123456789012", "0.000123456789", "1e+2", "340282300000000000000000000000000000000" };
        string[] refused = { "", "-", ".", "1.2.3", "1e", "e5", "1x", "--1", "1e100", "1e-100x" };
        var body = new System.Text.StringBuilder("float f = 7.0;\n float d;\n");
        var expected = new System.Text.StringBuilder();
        foreach (string t in numbers)
        {
            string want = float.Parse(t, System.Globalization.CultureInfo.InvariantCulture).ToString("R", System.Globalization.CultureInfo.InvariantCulture);
            if (!want.Contains('.') && !want.Contains('E')) want += ".0";
            body.Append($"IO.Write(FloatInput.TryParseFloat(\"{t}\", ref f).ToString());\n");
            if (want == "0.0")
                body.Append("IO.WriteLn((f == 0.0).ToString());\n");
            else
                body.Append($"d = (f - {want}) / {want};\n if (d < 0.0) {{ d = -d; }}\n IO.WriteLn((d < 0.000001).ToString());\n");
            expected.Append("truetrue\n");
        }
        foreach (string t in refused)
        {
            body.Append($"f = 7.0;\n IO.Write(FloatInput.TryParseFloat(\"{t}\", ref f).ToString());\n IO.WriteLn((f == 7.0).ToString());\n");
            expected.Append("falsetrue\n");
        }
        Assert.Equal(expected.ToString(), Run(body.ToString()));
    }

    /// <summary>A property's set: called by =, op= (after the get) and ++.</summary>
    [Fact]
    public void PropertiesSet()
    {
        Assert.Equal("8 a.b. 82\n0\n", Run("""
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
            """, """
                uint count;
                string text;
                long big;
                uint Count { get { return count; } set { count = value; } }
                string Text { get { return text; } set { text = value + "."; } }
                long Big { get { return big; } set { big = value * 2; } }
                uint Reset { get { return 0; } set { count = 0; } }
            """));
    }

    /// <summary>A ref long and a ref float: locals, globals, and a ref handed on.</summary>
    [Fact]
    public void RefsOfLongAndFloat()
    {
        Assert.Equal("-2 200001 200003 1.5 2.5\n", Run("""
            long x = 100000;
            long y = -2;
            Swap(ref x, ref y);
            Add(ref total, y);
            Twice(ref total);
            Twice(ref y);
            float f = 3.0;
            Half(ref f);
            scale = 5.0;
            Half(ref scale);
            IO.WriteLn(x.ToString() + " " + y.ToString() + " " + total.ToString() + " " + f.ToString() + " " + scale.ToString());
            """, """
                long total;
                float scale;
                Swap(ref long a, ref long b) { long t = a; a = b; b = t; }
                Add(ref long sum, long v) { sum = sum + v; sum += 1; }
                Twice(ref long sum) { Add(ref sum, sum); }
                Half(ref float x) { x = x / 2.0; }
            """));
    }

    /// <summary>Text's members against .NET's (ordinal), each on texts at the edges.</summary>
    [Fact]
    public void StringMembersMatchDotNet()
    {
        string[] texts = { "", "a", "  hello World  ", "abcabc", "\tx y\n", "Hopper" };
        string[] patterns = { "", "a", "bc", "abcabcd", "o", "Hop" };
        var body = new System.Text.StringBuilder("uint index = 99;\n");
        var expected = new System.Text.StringBuilder();
        string B(bool b) => b ? "true" : "false";
        string Q(string t) => "\"" + t.Replace("\\", "\\\\").Replace("\t", "\\t").Replace("\n", "\\n") + "\"";
        uint index = 99;
        foreach (string t in texts)
        {
            body.Append($"IO.WriteLn(\"[\" + Text.Trim({Q(t)}) + \"|\" + Text.TrimLeft({Q(t)}) + \"|\" + Text.TrimRight({Q(t)}) + \"|\" + Text.ToUpper({Q(t)}) + \"|\" + Text.ToLower({Q(t)}) + \"|\" + Text.Replace({Q(t)}, 'a', 'z') + \"]\");\n");
            expected.Append($"[{t.Trim(' ', '\t', '\n', '\r')}|{t.TrimStart(' ', '\t', '\n', '\r')}|{t.TrimEnd(' ', '\t', '\n', '\r')}|{t.ToUpperInvariant()}|{t.ToLowerInvariant()}|{t.Replace('a', 'z')}]\n");
            foreach (string p in patterns)
            {
                body.Append($"IO.Write(B(Text.StartsWith({Q(t)}, {Q(p)})) + B(Text.EndsWith({Q(t)}, {Q(p)})) + B(Text.Contains({Q(t)}, {Q(p)})));\n");
                body.Append($"IO.Write(B(Text.IndexOf({Q(t)}, {Q(p)}, ref index)) + \" \" + index.ToString() + \" \" + Text.Replace({Q(t)}, {Q(p)}, \"<>\"));\n");
                body.Append($"IO.WriteLn(\" c=\" + Text.Compare({Q(t)}, {Q(p)}).ToString());\n");
                int at = p.Length == 0 ? 0 : t.IndexOf(p, StringComparison.Ordinal);
                if (at >= 0) index = (uint)at;
                int c = string.CompareOrdinal(t, p);
                expected.Append($"{B(t.StartsWith(p, StringComparison.Ordinal))}{B(t.EndsWith(p, StringComparison.Ordinal))}{B(t.Contains(p, StringComparison.Ordinal))}");
                expected.Append($"{B(at >= 0)} {index} {(p.Length == 0 ? t : t.Replace(p, "<>", StringComparison.Ordinal))} c={Math.Sign(c)}\n");
            }
            foreach (char p in new[] { 'a', 'o', ' ' })
            {
                body.Append($"IO.WriteLn(B(Text.EndsWith({Q(t)}, '{p}')) + B(Text.Contains({Q(t)}, '{p}')) + B(Text.IndexOf({Q(t)}, '{p}', ref index)) + \" \" + index.ToString());\n");
                int at = t.IndexOf(p);
                if (at >= 0) index = (uint)at;
                expected.Append($"{B(t.EndsWith(p))}{B(t.Contains(p))}{B(at >= 0)} {index}\n");
            }
        }
        string output = Run(body.ToString(), """
                string B(bool b)
                {
                    if (b) { return "true"; }
                    return "false";
                }
            """.Replace("\r", ""));
        // Compare's sign is what matters: the program prints the difference itself
        string signs = System.Text.RegularExpressions.Regex.Replace(output, @"c=(-?\d+)", m => "c=" + Math.Sign(int.Parse(m.Groups[1].Value)));
        Assert.Equal(expected.ToString(), signs);
    }

    /// <summary>FileText: whole files written and read back, as text and as lines; a missing file is empty, and leaves TryReadAll's ref as it was.</summary>
    [Fact]
    public void WholeFilesRoundTrip()
    {
        string text = Run("""
                    IO.WriteLn(FileText.WriteAllText("a.txt", "one\ntwo\nthree").ToString());
                    IO.WriteLn("[" + FileText.ReadAllText("a.txt") + "]");
                    <string> lines = FileText.ReadAllLines("a.txt");
                    IO.WriteLn(lines.Count.ToString() + " " + lines[0] + "," + lines[1] + "," + lines[2]);
                    lines.Append("four");
                    IO.WriteLn(FileText.WriteAllLines("b.txt", lines).ToString());
                    IO.WriteLn("[" + FileText.ReadAllText("b.txt") + "]");
                    IO.WriteLn("[" + FileText.ReadAllText("none.txt") + "] " + FileText.ReadAllLines("none.txt").Count.ToString());
                    IO.WriteLn(FileText.WriteAllText("nowhere/c.txt", "x").ToString());
                    string kept = "kept";
                    <string> held;
                    held.Append("h");
                    bool found = FileText.TryReadAllText("none.txt", ref kept);
                    bool listed = FileText.TryReadAllLines("none.txt", ref held);
                    IO.WriteLn(found.ToString() + " " + kept + " " + listed.ToString() + " " + held.Count.ToString());
                    found = FileText.TryReadAllText("a.txt", ref kept);
                    listed = FileText.TryReadAllLines("b.txt", ref held);
                    IO.WriteLn(found.ToString() + " " + kept.Length.ToString() + " " + listed.ToString() + " " + held.Count.ToString());
            """);
        Assert.Equal("true\n[one\ntwo\nthree]\n3 one,two,three\ntrue\n[one\ntwo\nthree\nfour\n]\n[] 0\nfalse\nfalse kept false 1\ntrue 13 true 4\n", text);
    }

    /// <summary>Trig against .NET's MathF: Sin and Cos over several turns, ATan2 round the circle, within 2e-6.</summary>
    [Fact]
    public void TrigIsCloseToDotNet()
    {
        var angles = new List<float>();
        for (int i = -20; i <= 20; i++) angles.Add(i * 0.37f);
        angles.AddRange(new[] { 0f, 1.5707964f, 3.1415927f, -3.1415927f, 100f, -100f });
        var points = new List<(float Y, float X)>();
        for (int i = 0; i < 24; i++) points.Add((MathF.Sin(i * 0.2618f) * 3f, MathF.Cos(i * 0.2618f) * 3f));
        points.AddRange(new[] { (0f, 0f), (1f, 0f), (-1f, 0f), (0f, -1f), (0.5f, 2f), (-2f, 0.5f) });
        var body = new System.Text.StringBuilder();
        string F(float f) => f.ToString("0.0########", System.Globalization.CultureInfo.InvariantCulture);
        foreach (float a in angles)
            body.Append($"IO.WriteLn(Trig.Sin({F(a)}).ToString(7) + \" \" + Trig.Cos({F(a)}).ToString(7));\n");
        foreach (var (y, x) in points)
            body.Append($"IO.WriteLn(Trig.ATan2({F(y)}, {F(x)}).ToString(7));\n");
        var got = Run(body.ToString()).Split('\n', StringSplitOptions.RemoveEmptyEntries)
            .SelectMany(l => l.Split(' ')).Select(t => double.Parse(t, System.Globalization.CultureInfo.InvariantCulture)).ToList();
        var want = angles.SelectMany(a => new double[] { MathF.Sin(a), MathF.Cos(a) }).Concat(points.Select(p => (double)MathF.Atan2(p.Y, p.X))).ToList();
        Assert.Equal(want.Count, got.Count);
        var bad = want.Select((w, i) => (w, g: got[i], i)).Where(t => Math.Abs(t.w - t.g) > 2e-6).Select(t => $"{t.i}: {t.g} for {t.w}").ToList();
        Assert.True(bad.Count == 0, string.Join("\n", bad));
    }

    /// <summary>Input.ReadLn: what is typed, echoed; Backspace takes a character back; Enter ends it.</summary>
    [Fact]
    public void ReadLnReadsALine()
    {
        var result = Compile("""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "/Source/System/Input"
                Hopper()
                {
                    IO.Write("> ");
                    string line = Input.ReadLn();
                    int n;
                    if (Input.TryParseInt(line, ref n))
                    {
                        IO.WriteLn("[" + line + "] " + (n + 1).ToString());
                    }
                }
            }
            """);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("prog", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        m.Mark();
        m.Type("hvm prog\r");
        m.WaitFor("> ", 100_000_000);
        m.Mark();
        m.Type("-12x\b3\r");
        string text = m.WaitFor(m.Prompt, 200_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.StartsWith("-12x\b \b3\n[-123] -122\n", text);
    }

    [Fact]
    public void FloatsComputeInVmf()
    {
        Assert.Equal("3.75 -1.25 3.125 0.8 true false 2 1.5 0.333333 0.333 3.141593 1.414214 -7 100000 inf -2.5 10 true\n", Run("""
            float warm = half * half;                     // the multiply's tables, kept in the heap
            uint before = Memory.Available;
            Work();
            IO.WriteLn((Memory.Available == before).ToString());
            """, """
                float half = 0.5;

                Work()
                {
                    float a = 1.25;
                    float b = 2.5;
                    IO.Write((a + b).ToString() + " ");
                    IO.Write((a - b).ToString() + " ");
                    IO.Write((a * b).ToString() + " ");
                    float q = 2;
                    IO.Write((q / b).ToString() + " ");
                    IO.Write((a < b).ToString() + " ");
                    IO.Write((a == b).ToString() + " ");
                    IO.Write(int(b).ToString() + " ");
                    int three = 3;
                    float f = three * half;
                    IO.Write(f.ToString() + " ");
                    float third = 1.0 / three;
                    IO.Write(third.ToString() + " ");
                    IO.Write(third.ToString(3) + " ");
                    IO.Write(Float.Pi.ToString() + " ");
                    IO.Write(Float.Sqrt(2).ToString() + " ");
                    long l = long(-7.9);
                    IO.Write(l.ToString() + " ");
                    float big = 1e5;
                    IO.Write(big.ToString() + " ");
                    float zero = 0;
                    IO.Write((1 / zero).ToString() + " ");
                    b = -b;
                    IO.Write(b.ToString() + " ");
                    <float> fs;
                    fs.Append(4);
                    fs.Append(6);
                    float sum = 0;
                    foreach (var x in fs) { sum += x; }
                    IO.Write(sum.ToString() + " ");
                }
                """));
    }

    [Fact]
    public void AFloatProgramKeepsItsArgumentsInVmf()
    {
        Assert.Equal("one two 2.5\n", Run("""
            <string> args = System.Arguments;
            float f = 2.5;
            IO.WriteLn(args[0] + " " + args[1] + " " + f.ToString());
            """, command: "prog one two"));
    }

    [Theory]
    [InlineData("long l = long(f * 1e10);", "fault 0x08 at 0x")]
    [InlineData("int i = int(f * 40000);", "fault 0x0D at 0x")]
    [InlineData("byte b = byte(f * 300);", "fault 0x08 at 0x")]
    public void AFloatThatDoesNotFitFaults(string statement, string fault)
    {
        Assert.StartsWith(fault, Run("float f = 1;\n" + statement).TrimStart());
    }
}
