using Hopper6502.Hopper.Compiler;

namespace Hopper6502.Hopper.Tests;

/// <summary>The Hopper compiler: the language's rules (Reggie-16's Hopper_Language.md), one probe each.</summary>
public class HopperCompilerTests
{
    private static readonly string Library = TestPaths.Repo("Applets/Hopper");

    private static HopperResult Compile(string source)
    {
        string path = Path.Combine(Library, "Probe.hs");
        return HopperCompiler.Compile(path, new HopperOptions
        {
            Root = Library,
            ReadFile = p => p == path ? source : File.Exists(p) ? File.ReadAllText(p) : null,
        });
    }

    private static string Program(string body, string declarations = "") => $$"""
        program Probe
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"
        {{declarations}}
            Hopper()
            {
        {{body}}
            }
        }
        """;

    private static HopperResult Compiles(string body, string declarations = "")
    {
        var result = Compile(Program(body, declarations));
        Assert.True(result.Success, string.Join("\n", result.Messages) + "\n" + result.Hasm);
        return result;
    }

    /// <summary>UNCHECKED wraps the program's own arithmetic; the library's stays checked.</summary>
    [Fact]
    public void UncheckedWrapsOnlyTheProgramsOwnUnits()
    {
        string hasm = Compile("#define UNCHECKED\n" + Program("""
            uint u = 7;
            u = u * 3 + 1;
            IO.WriteLn(u.ToString());
            """)).Hasm;
        string main = hasm[hasm.IndexOf(".MAIN")..];
        main = main[..main.IndexOf(".FUNC")];
        Assert.Contains("MULW", main);
        Assert.Contains("ADDW", main);
        Assert.DoesNotContain("ADDUI", main);
        string library = hasm[hasm.IndexOf(".FUNC")..];
        Assert.DoesNotContain("ADDW", library);                  // IO's and System's code: checked
    }

    /// <summary>MOVL (a local copied), AGETGLBJZB (a byte array's element tested) and ADDLWINCJLELI (a long sum's loop).</summary>
    [Fact]
    public void LoadsTestsAndSumsFuse()
    {
        string hasm = Compiles("""
            int a = 7;
            int c = a;
            uint i = 1;
            if (marks[i]) { c = 0; }
            long s = 0;
            int j;
            for (j = 1; j <= 100; j++) { s = s + j; }
            """, "    bool[10] marks;\n").Hasm;
        Assert.Contains("MOVL 0 1", hasm);
        Assert.Matches(@"AGETGLBJZB Probe\.marks \d+ L\d+", hasm);
        Assert.Matches(@"ADDLWINCJLELI \d+ \d+ \d+ 100 L\d+", hasm);
    }

    /// <summary>
    /// The fused forms the opcode audit found common in ordinary programs: ADDSTL (a sum stored),
    /// STLPUSHL2 (a store, then two locals pushed), STLJMPB (a loop's last store and its jump back),
    /// PUSHLCALL (a call with one local argument) and RET0 (false returned).
    /// </summary>
    [Fact]
    public void StoresCallsAndReturnsFuse()
    {
        string hasm = Compiles("""
            int a = 7;
            int b = 2;
            int c = a + b;
            int d = c * 2;
            int e = d * b;
            int g;
            if (e > 30) { g = 1; } else { g = 2; }
            bool f = Odd(a);
            """, "    bool Odd(int n) { if ((n & 1) == 1) { return true; } return false; }\n").Hasm;
        Assert.Matches(@"ADDSTL \d+", hasm);
        Assert.Matches(@"STLPUSHL2 \d+ \d+ \d+", hasm);
        Assert.Matches(@"STLJMPB \d+ L\d+", hasm);
        Assert.Matches(@"PUSHLCALL \d+ Probe\.Odd", hasm);
        Assert.Matches(@"RET0 \d+", hasm);
    }

    /// <summary>
    /// JLTULL and JLEULL (two locals compared and jumped on, unsigned), and RET0 and RETL before a
    /// label that jumps reach with their own value (the RET1 kept after the label for them).
    /// </summary>
    [Fact]
    public void LocalComparesAndSharedReturnsFuse()
    {
        string hasm = Compiles("""
            uint i = 0;
            uint n = 5;
            while (i < n) { i++; }
            while (i <= n) { i++; }
            int p = Pick(true);
            int q = Other(false, 4, 9);
            """, "    int Pick(bool b) { return b ? 7 : 0; }\n    int Other(bool b, int x, int y) { return b ? x : y; }\n").Hasm;
        Assert.Matches(@"JLTULL \d+ \d+ L\d+", hasm);
        Assert.Matches(@"JLEULL \d+ \d+ L\d+", hasm);
        Assert.Matches(@"RET0 \d+\nL\d+:\n    RET1 \d+", hasm);
        Assert.Matches(@"RETL \d+ \d+\nL\d+:\n    RET1 \d+", hasm);
    }

    private const string Marks = """
            bool[10] marks;
            bool[] other;
            Bump(ref uint n) { n++; }
        """;

    /// <summary>
    /// A for loop's index proved inside a global byte array (constant bounds, lo >= 0, never changed in
    /// the body; the array T[N] with N past the largest index, never assigned whole): the store and the
    /// test of its element run without the bounds test (ASETGLIBU, AGETGLBJZBU).
    /// </summary>
    /// <summary>A constant array or a string of bytes: what the compiler refuses.</summary>
    [Theory]
    [InlineData("const byte[] T = { 1, 2 };", "T[0] = 3;", "a constant array's elements may not be changed")]
    [InlineData("const byte[] T = { 1, 2 };", "byte[2] u; T = u;", "a constant array cannot be assigned")]
    [InlineData("const uint[] T = { 1, 2 };", "", "a constant array's elements are byte or char")]
    [InlineData("const byte[2] T = { 1, 2 };", "", "a constant array's size is its list's")]
    [InlineData("const byte[] T = { 1, 256 };", "", "each value in the list is a byte (0 to 255)")]
    [InlineData("const uint T = { 1, 2 };", "uint x = T;", "a list of values is a constant string's or a constant array's")]
    public void AConstantListIsChecked(string declaration, string body, string message)
    {
        var result = Compile(Program(body, "    " + declaration + "\n"));
        Assert.False(result.Success, result.Hasm);
        Assert.Contains(message, string.Join("\n", result.Messages));
    }

    [Fact]
    public void AProvedIndexNeedsNoBoundsTest()
    {
        string hasm = Compiles("""
            uint count = 0;
            for (uint i = 0; i <= 9; i++)
            {
                marks[i] = true;
                if (marks[i]) { count++; }
            }
            """, Marks).Hasm;
        Assert.Contains("ASETGLIBU 1 Probe.marks", hasm);
        Assert.Contains("AGETGLBJZBU Probe.marks", hasm);
    }

    /// <summary>A local returned is one instruction, RETL: the local's slot and the frame's size.</summary>
    [Fact]
    public void ALocalReturnedIsOneInstruction()
    {
        string hasm = Compiles("IO.WriteLn(Pick(3, 4).ToString());",
            "    uint Pick(uint a, uint b) { uint c = a + b; if (c > 5) { return c; } return a; }\n").Hasm;
        Assert.Contains("RETL 0 3", hasm);       // c: local 0, the frame 1 local and 2 arguments
        Assert.Contains("RETL 2 3", hasm);       // a: past the local and b
        Assert.DoesNotContain("RET1", hasm.Split(".FUNC").First(f => f.Contains("Pick")));
    }

    /// <summary>Each case outside the rule keeps the bounds test.</summary>
    [Theory]
    [InlineData("for (uint i = 0; i <= 9; i++) { marks[i] = true; i = i + 1; }", "")]                 // the index assigned
    [InlineData("for (uint i = 0; i <= 9; i++) { marks[i] = true; Bump(ref i); }", "")]                // passed by ref
    [InlineData("for (uint i = 0; i <= 9; i++) { marks[i] = true; }", "    Swap() { marks = other; }\n")] // the array assigned whole
    [InlineData("for (uint i = 0; i <= 10; i++) { marks[i] = true; }", "")]                            // N <= the largest index
    [InlineData("uint n = 9;\n for (uint i = 0; i <= n; i++) { marks[i] = true; }", "")]                // a bound that is not constant
    public void OutsideTheRuleTheBoundsTestStays(string body, string more)
    {
        string hasm = Compiles(body, Marks + more).Hasm;
        Assert.Contains("ASETGLIB 1 Probe.marks", hasm);
        Assert.DoesNotContain("ASETGLIBU", hasm);
    }

    /// <summary>A fused jump out of reach keeps its fused form: an island JMP beside it, not PUSHL, PUSHI, compare, JNZ.</summary>
    [Fact]
    public void FarFusedJumpsKeepTheirFusion()
    {
        var body = new System.Text.StringBuilder("int total = 0;\n for (int i = 0; i <= 9; i++)\n {\n");
        for (int n = 0; n < 40; n++) body.Append("     total = total + i * ").Append(n + 3).Append(";\n");
        body.Append(" }\n IO.WriteLn(total.ToString());");
        string hasm = Compiles(body.ToString()).Hasm;
        Assert.Matches(@"INCJLELI \d+ 9 F\d+", hasm);
        Assert.Matches(@"JMPB G\d+", hasm);
        Assert.DoesNotContain("PUSHI 9", hasm);
    }

    /// <summary>The optimiser's fused forms and loop rotation (Reggie-16's h2), where they apply and not where they do not.</summary>
    [Fact]
    public void TheOptimiserFusesWhatTheBenchmarksDo()
    {
        string hasm = Compiles("""
            int k = 0;
            int p = 3;
            flag[k] = false;
            while (k <= 100) { flag[k] = true; k = k + p; }
            long s = 0;
            s = s + k;
            """, "    bool[101] flag;\n").Hasm;
        Assert.Contains("ASETGLIB 0 Probe.flag", hasm);    // a bool array: the typed form
        Assert.Contains("ASETGLIB 1 Probe.flag", hasm);
        Assert.Contains("ADDLLJLELI", hasm);
        Assert.Contains("JGTLI", hasm);                                // the rotated loop's entry test
        Assert.Contains("ADDLW", hasm);
        Assert.DoesNotContain("WIDEN", hasm);
        // a continue jumps to the test: that loop keeps its entry jump and its test's label
        string kept = Compiles("""
            int k = 0;
            while (k <= 100) { k = k + 2; if (k == 50) { continue; } k = k + 1; }
            """).Hasm;
        Assert.DoesNotContain("ADDLLJLELI", kept);
        Assert.Contains("JLELI", kept);
    }

    /// <summary>Code no path reaches goes, and a jump to a jump goes to that jump's target.</summary>
    [Fact]
    public void UnreachableCodeGoesAndJumpsToJumpsAreThreaded()
    {
        string hasm = Compiles("""
            int k = 0;
            loop
            {
                k++;
                if (k == 10) { break; }
            }
            IO.WriteLn(Twice(uint(k)).ToString());
            """, "    uint Twice(uint n) { return n + n; IO.WriteLn(\"never\"); }\n").Hasm;
        string twice = hasm[hasm.IndexOf(".FUNC Probe.Twice")..];
        Assert.DoesNotContain("CALL IO.WriteLn", twice.Split(".FUNC")[1]);      // after its return: gone
    }

    private static void Refused(string body, string message, string declarations = "")
    {
        var result = Compile(Program(body, declarations));
        Assert.False(result.Success, result.Hasm);
        Assert.Contains(message, string.Join("\n", result.Messages));
    }

    [Fact]
    public void HelloWorldIsAProgramFile()
    {
        var result = Compiles("""IO.WriteLn("Hello, World!");""");
        var program = result.Program!;
        Assert.Equal(0, program.GlobalsSize);
        Assert.Equal(0, program.Flags);                        // no float: vm runs it
        Assert.Contains("Hello, World!", System.Text.Encoding.Latin1.GetString(program.Image));
        Assert.Equal((byte)OpCode.ENTER, program.Image[program.Entry]);
        Assert.Contains("IO.WriteLn.2", result.Methods.Keys);
    }

    [Fact]
    public void TheLineMapNamesEachStatement()
    {
        var result = Compiles("""
                int a = 1;
                a = a + 2;
            """);
        var lines = result.Lines.Values.Where(p => p.File.EndsWith("Probe.hs")).Select(p => p.Line).Distinct().ToList();
        Assert.Equal(new[] { 6, 8, 9 }, lines);    // Hopper(), then its two statements
    }

    [Fact]
    public void OnlyWhatTheProgramReachesIsCompiled()
    {
        var result = Compiles("IO.Write('a');");
        Assert.Equal(new[] { "MAIN" }, result.Methods.Keys);
    }

    [Theory]
    [InlineData("long s = 0;", "PUSHI0\n    PUSHI0\n    STLL 0")]
    [InlineData("int a = 5;\n int b = a + 1;", "PADDI 0 1")]
    [InlineData("uint a = 5;\n uint b = a + 300;", "PUSHI 300\n    ADDU")]
    [InlineData("int a = 5;\n long b = a;", "WIDEN")]
    [InlineData("uint a = 5;\n int b = -1;\n bool c = a > b;", "WIDENU")]
    [InlineData("byte a = 5;\n uint b = a * 2;", "MULU")]
    [InlineData("char c = char(65);", "PUSHIB 65\n    STL 0")]
    [InlineData("int a = 5;\n if (a < 3) { a = 1; }", "JGELI 0 3 L1")]
    [InlineData("uint a = 5;\n if (a == 0) { a = 1; }", "JNELI 0 0 L1")]
    [InlineData("int a = 5;\n int b = 6;\n a = a + b;", "ADDLL 0 1")]
    [InlineData("uint a = 5;\n uint b = 6;\n a += b;", "ADDULL 0 1")]
    [InlineData("int a = 5;\n int b = 6;\n int c = a * b;", "MULLL 0 1")]
    [InlineData("int a = 5;\n int b = 6;\n int c = a / b;", "DIVLL 0 1")]
    [InlineData("float a = 1.5;\n float b = a * a;", "PUSHLL 0\n    FMULL 0")]
    [InlineData("float a = 1.5;\n float b = 2.0;\n float c = a + b - a;", "PUSHLL 0\n    FADDL 2\n    FSUBL 0")]
    [InlineData("int a = 500;\n int c = a / 7;", "PUSHL 0\n    DIVIB 7")]
    [InlineData("int t = 0;\n for (int i = 1; i <= 10; i++) { t = t + i; }", "JGTLI 1 10 L4\nL1:")]
    [InlineData("int t = 0;\n for (int i = 1; i <= 10; i++) { t = t + i; }", "INCJLELI 1 10 L1\nL4:")]
    [InlineData("uint a = 5;\n uint b = a - 2;", "PSUBUI 0 2")]
    [InlineData("int a = 5;\n int b = (a * 2) - 2;", "SUBI 2")]
    [InlineData("int[4] a;\n int i = 1;\n a[i] = 7;\n int b = a[i];", "PUSHIB 7\n    ASETLL 0 1")]
    [InlineData("byte[4] a;\n uint i = 1;\n a[i] = 7;\n byte b = a[i];", "PUSHIB 7\n    ASETLLB 0 1\n    AGETLLB 0 1")]
    [InlineData("int i = 1;\n while (i <= 10) { i++; }", "JLELI 0 10 L1")]
    [InlineData("long l = 1;\n l = l + l;", "PUSHLL 0\n    PUSHLL 0\n    ADDL")]
    [InlineData("string a = \"x\";\n bool b = a < \"y\";", "SCMP\n    PUSHI0\n    LT")]
    [InlineData("string a = \"x\";\n bool b = a >= \"y\";", "SCMP\n    PUSHI0\n    GE")]
    [InlineData("long l = 1;\n l = l & 3;", "PUSHLL 0\n    PUSHI0\n    PUSHIB 3\n    ANDL")]
    [InlineData("long l = 1;\n l |= 3;", "ORL")]
    [InlineData("long l = 1;\n l = l ^ l;", "XORL")]
    [InlineData("long l = 1;\n l = ~l;", "PUSHLL 0\n    COML")]
    [InlineData("long l = 1;\n int n = 2;\n l = l << n;", "PUSHLL 0\n    PUSHL 2\n    SHLL")]
    [InlineData("long l = 1;\n l = l >> 31;", "PUSHLL 0\n    PUSHIB 31\n    SHRL")]
    [InlineData("long l = long(0xFF) << 24;", "PUSHI 65280\n    PUSHI0\n    STLL 0")]
    [InlineData("long l = 1;\n Bump(ref l);", "PUSHLA 0\n    CALL Probe.Bump")]
    public void LiteralsTakeTheirTypeFromContext(string body, string code)
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles(body, "    Bump(ref long n) { n = n + 1; }").Hasm, "    ;[^\n]*", "");
        Assert.Contains(code, vasm);
    }

    /// <summary>A property's set is a method of its own, after its get, taking value; an assignment calls it.</summary>
    [Fact]
    public void APropertySetIsCalledByAnAssignment()
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles("Count = 5;\n Count += 2;\n Count++;", """
                uint count;
                uint Count { get { return count; } set { count = value; } }
            """).Hasm, "    ;[^\n]*", "");
        Assert.Contains("PUSHIB 5\n    CALL Probe.Count.2", vasm);
        Assert.Contains("CALL Probe.Count\n    PUSHIB 2\n    ADDU\n    CALL Probe.Count.2", vasm);
        Assert.Contains("Probe.Count.2\n", vasm);
        Refused("Twice = 1;", "the property has no set", "    uint Twice { get { return 2; } }");
        Refused("uint n = 1;", "a property's 'get' expected", "    uint X { set { } }");
        Refused("string s = \"a\";\n s.Length = 1;", "this cannot be assigned");
    }

    /// <summary>A ref long or float is one slot, the variable's place; PUSHRLL and STRLL go through it.</summary>
    [Fact]
    public void ARefOfTwoSlotsTakesOne()
    {
        string vasm = Compiles("long l = 1;\n float f = 1.0;\n Scale(ref l, 3, ref f);",
            "    Scale(ref long n, int by, ref float f) { n = n * by; f = f * 2.0; }").Hasm;
        Assert.Contains("PUSHRLL 2", vasm);         // n: past by (slot 1) and f (slot 0)
        Assert.Contains("STRLL 2", vasm);
        Assert.Contains("PUSHRLL 0", vasm);
        Assert.Contains("RET 3", vasm);             // three arguments, a slot each
        Refused("string s;\n Take(ref s + \"x\");", "a ref argument is a variable", "    Take(ref string s) { }");
    }

    /// <summary>A ref list's change goes through the reference in place (no copy out); a ref string is read and stored through it.</summary>
    [Fact]
    public void ARefOfAnObjectGoesThroughTheReference()
    {
        string hasm = Compiles("<uint> l;\n string s;\n Add(ref l, ref s);",
            "    Add(ref <uint> l, ref string s) { l.Append(1); s = s + \"x\"; }").Hasm;
        string add = hasm[hasm.IndexOf(".FUNC Probe.Add")..];
        Assert.Matches(@"PUSHL 2\s+;[^\n]*\n\s+PUSHI1\s+LAPP", add);      // l's reference (past the hidden local and s), then LAPP
        Assert.Contains("PUSHLR", add);                                // s read: the stack one more holder
        Assert.Contains("DROPR", add);                                 // s stored: the old one let go
    }

    [Theory]
    [InlineData("int i = 40000;", "a uint does not convert to int")]
    [InlineData("uint u = -1;", "a int does not convert to uint")]
    [InlineData("byte b = 300;", "a uint does not convert to byte")]
    [InlineData("int i = 1;\n uint u = 2;\n i = u;", "a uint does not convert to int")]
    [InlineData("long l = 1;\n int i = l;", "a long does not convert to int")]
    [InlineData("char c = 65;", "does not convert to char")]
    [InlineData("bool b = 1;", "does not convert to bool")]
    [InlineData("byte b = byte(300);", "300 does not fit a byte")]
    [InlineData("int i = 1;\n if (i) { i = 2; }", "a int does not convert to bool")]
    [InlineData("int i = 1 << 2 + 3;", "a shift's operand may not be an unparenthesised + or -")]
    [InlineData("break;", "break outside a loop")]
    [InlineData("int i = 1;\n int i = 2;", "repeats the name")]
    [InlineData("nothing = 1;", "'nothing' is not known here")]
    [InlineData("Twice(1);", "use it, or discard it")]
    [InlineData("int i = Show();", "a method has no value")]
    [InlineData("long l = long(1) << 32;", "a shift's count is 0 to 31")]
    [InlineData("long l = 1;\n l = l << l;", "'<<' is not defined on long and long")]
    [InlineData("int i = 5 / 0;", "a division by zero")]
    [InlineData("IO.Write(5);", "no 'IO.Write' takes (byte)")]
    [InlineData("int x = 1;\n switch (x) { case 1: { x = 2; } case 1: { x = 3; } }", "a constant appears in a second case")]
    public void MistakesAreRefused(string body, string message)
    {
        Refused(body, message, """
                uint Twice(uint n) { return n * 2; }
                Show() { IO.Write("s"); }
            """);
    }

    [Fact]
    public void AFunctionMustReturnOnEveryPath()
    {
        Refused("_ = Sign(1);", "can reach its end without returning a value", """
                int Sign(int v)
                {
                    if (v < 0)
                    {
                        return -1;
                    }
                }
            """);
        Compiles("_ = Sign(1);", """
                int Sign(int v)
                {
                    if (v < 0)
                    {
                        return -1;
                    }
                    else
                    {
                        return 1;
                    }
                }
            """);
    }

    [Fact]
    public void ConstantsFoldAndKeepTheirType()
    {
        var result = Compiles("int i = size * 2;\n byte b = small;", """
                const int size = 8190;
                const byte small = size / 1000;
            """);
        Assert.Contains("PUSHI 16380", result.Hasm);
        Assert.Contains("PUSHIB 8", result.Hasm);
        Refused("int i = 0;", "the constant 'a' depends on itself", "const int a = b;\n const int b = a;\n int g = a;");
    }

    [Fact]
    public void AnOverloadIsChosenByItsArguments()
    {
        var result = Compiles("IO.Write('a');\n IO.Write(\"b\");");
        Assert.Contains("SYS 0", result.Hasm);
        Assert.Contains("SYS 1", result.Hasm);
    }

    private const string Colours = """
            enum Colour { Red, Green = 5, Blue }
            enum Other { One }
            flags Style { Bold = 1, Italic = 2, Under = 4 }
        """;

    [Theory]
    [InlineData("uint b = uint(Colour.Blue);", "PUSHIB 6")]
    [InlineData("Style s = Style.Bold | Style.Under;", "PUSHIB 5")]
    [InlineData("Colour c = Colour(5);", "PUSHIB 5")]
    [InlineData("uint u = 2;\n Colour c = Colour(u);", "MOVL 0 1")]
    [InlineData("int i = 2;\n Colour c = Colour(i);", "CHK15")]
    [InlineData("Colour c = Colour.Red;\n byte b = byte(c);", "CNVB")]
    [InlineData("Colour[3] cs;\n cs[1] = Colour.Blue;", "ANEW 2")]
    public void EnumsAndFlags(string body, string code)
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles(body, Colours).Hasm, "    ;[^\n]*", "");
        Assert.Contains(code, vasm);
    }

    [Theory]
    [InlineData("Colour c = 1;", "does not convert to Probe.Colour")]
    [InlineData("bool b = Colour.Red == Other.One;", "'==' is not defined")]
    [InlineData("bool b = Colour.Red < Colour.Blue;", "'<' is not defined")]
    [InlineData("Colour c = Colour.Red | Colour.Blue;", "'|' is not defined")]
    [InlineData("uint u = Colour.Red;", "does not convert to uint")]
    [InlineData("Colour c = Colour.Purple;", "has no member 'Purple'")]
    public void EnumMistakesAreRefused(string body, string message)
    {
        Refused(body, message, Colours);
    }

    private const string Records = """
            record Point { int x; int y; }
            record Named { string name; Point at; long size; }
            record Loop { Loop next; }
            int X(Point p) { p.x = 1; return p.x; }
        """;

    [Theory]
    [InlineData("Point p;", "RNEW Desc.Probe.Point")]
    [InlineData("Named n;", "CALL New.Probe.Named")]
    [InlineData("Point p;\n p.y = 5;", "RSETL 0 1")]
    [InlineData("Point p;\n int y = p.y;", "PUSHLR 0\n    RGET 1")]
    [InlineData("Named n;\n n.at.x = 2;", "RSETL 1 0")]
    public void RecordsCompile(string body, string code)
    {
        var result = Compiles(body, Records.Replace("int X(Point p) { p.x = 1; return p.x; }", "").Replace("record Loop { Loop next; }", ""));
        string vasm = System.Text.RegularExpressions.Regex.Replace(result.Hasm, "    ;[^\n]*", "");
        Assert.Contains(code, vasm);
    }

    [Theory]
    [InlineData("Loop l;", "contains itself")]
    [InlineData("Point p;\n p.z = 1;", "has no member 'z'")]
    [InlineData("Point p;\n _ = X(p);", "a value parameter's record may not be changed")]
    [InlineData("Point p;\n Point q;\n bool b = p == q;", "'==' is not defined")]
    public void RecordMistakesAreRefused(string body, string message)
    {
        Refused(body, message, Records);
    }

    [Theory]
    [InlineData("<int> l;", "LNEW 1\n    STLR 0")]
    [InlineData("<string> l;\n l.Append(\"x\");", "PUSHLA 0\n    PUSHC Str.1\n    LAPP 3")]
    [InlineData("<long> l;\n long v = l[0];", "LGET 2")]
    [InlineData("<int> l;\n l[1] = 5;", "PUSHLA 0\n    PUSHI1\n    PUSHIB 5\n    LSET 1")]
    [InlineData("<int> l;\n uint n = l.Count;", "ACNT")]
    [InlineData("< <int> > l;", "LNEW 3")]
    public void ListsCompile(string body, string code)
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles(body).Hasm, "    ;[^\n]*", "");
        Assert.Contains(code, vasm);
    }

    [Theory]
    [InlineData("<int> l;\n l.Append();", "Append takes 1 argument")]
    [InlineData("<int> l;\n Change(l);", "a value parameter's list may not be changed")]
    [InlineData("<int[3]> a;", "a list's elements are not arrays")]
    [InlineData("<int> l;\n l.Append(\"x\");", "does not convert to int")]
    public void ListMistakesAreRefused(string body, string message)
    {
        Refused(body, message, "    Change(<int> l) { l.Append(1); }\n");
    }

    [Theory]
    [InlineData("<long,int> d;", "a dictionary's keys are string, bool, byte, char, uint, int")]
    [InlineData("<string,int[3]> d;", "a dictionary's values are not arrays")]
    [InlineData("<string,int> d;\n Change(d);", "a value parameter's dictionary may not be changed")]
    [InlineData("<string,int> d;\n d.Contains(\"a\");", "Contains answers a bool")]
    [InlineData("<string,int> d;\n d.Count();", "no method 'Count'")]
    [InlineData("<string,int> d;\n d.Set(\"a\");", "Set takes 2 arguments")]
    [InlineData("<string,int> d;\n d[1] = 2;", "does not convert to string")]
    [InlineData("<string,int> d;\n foreach (var p in d) { IO.WriteLn(p.name); }", "a pair has 'key' and 'value'")]
    [InlineData("<string,int> d;\n foreach (var p in d) { p = p; }", "a pair is read as its key and its value")]
    [InlineData("<string,int> d;\n foreach (var p in d) { <string,int> e = p; }", "a pair does not convert to <string,int>")]
    public void DictionaryMistakesAreRefused(string body, string message)
    {
        Refused(body, message, "    Change(<string,int> d) { d[\"a\"] = 1; }\n");
    }

    [Theory]
    [InlineData("variant v;", "the variant 'v' needs a value")]
    [InlineData("variant v = 1;\n variant w = 2;\n bool b = v == w;", "'==' is not defined")]
    [InlineData("type t = type(26);", "does not cast to type")]
    [InlineData("uint u = 3;\n type t = type(u);", "a uint does not cast to type")]
    [InlineData("type t = int;\n int i = int(t);", "a type does not cast to int")]
    [InlineData("type t = int;\n bool b = t < uint;", "'<' is not defined")]
    public void VariantAndTypeMistakesAreRefused(string body, string message)
    {
        Refused(body, message);
    }

    /// <summary>
    /// A value boxed carries its type number and its exact type's id; unboxing names the id it wants;
    /// typeof of a plain variable is a constant, of a variant TYPEV.
    /// </summary>
    [Fact]
    public void VariantsCompileToTheirInstructions()
    {
        string hasm = Compiles("""
            int i = -1;
            variant v = i;
            int j = v;
            type a = typeof(i);
            type b = typeof(v);
            <uint> l;
            variant w = l;
            """).Hasm;
        Assert.Contains("BOX 2 2", hasm);
        Assert.Contains("UNBOX 2", hasm);
        Assert.Contains("TYPEV", hasm);
        Assert.Contains("BOX 25 256", hasm);           // a list: 0x19, the first id of its own
    }

    /// <summary>A dictionary's instructions carry its kinds: the values' in the low four bits, the keys' in the high.</summary>
    [Fact]
    public void DictionariesCompileToTheirInstructions()
    {
        string hasm = Compiles("""
            <string,long> d;
            d["a"] = 1;
            long v = d["a"];
            bool b = d.Contains("a");
            d.Remove("a");
            <uint,<int> > n;
            uint c = n.Count;
            """).Hasm;
        Assert.Contains("DNEW 50", hasm);       // 0x32: string keys, long values
        Assert.Contains("DSET 50", hasm);
        Assert.Contains("DGET 50", hasm);
        Assert.Contains("DHAS 50", hasm);
        Assert.Contains("DREM 50", hasm);
        Assert.Contains("DNEW 19", hasm);       // 0x13: word keys, object values
    }

    private const string Delegates = """
            delegate int Operation(int a, int b);
            delegate Notify(string s);
            int Add(int a, int b) { return a + b; }
        """;

    [Theory]
    [InlineData("Operation op = Add;", "PUSHA Probe.Add\n    STL 0")]
    [InlineData("Operation op = Add;\n int r = op(1, 2);", "PUSHL 0\n    CALLI")]
    [InlineData("Operation[2] ops;", "ANEW 2")]
    public void DelegatesCompile(string body, string code)
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles(body, Delegates).Hasm, "    ;[^\n]*", "");
        Assert.Contains(code, vasm);
    }

    [Theory]
    [InlineData("int x = 1;\n x();", "a int cannot be called")]
    [InlineData("Notify n = IO.Write;", "a runtime service cannot become a delegate")]
    [InlineData("Operation op = Add;\n _ = op(1);", "takes 2 arguments")]
    [InlineData("Operation op = Add;\n op(1, 2);", "use it, or discard it")]
    public void DelegateMistakesAreRefused(string body, string message)
    {
        Refused(body, message, Delegates);
    }

    [Theory]
    [InlineData("foreach (var x in 5) { }", "foreach does not take a byte")]
    [InlineData("int[3] a;\n foreach (x in a) { }", "foreach takes 'var' and a name")]
    [InlineData("int[3] a;\n foreach (var x in a) { string s = x; }", "a int does not convert to string")]
    public void ForeachMistakesAreRefused(string body, string message)
    {
        Refused(body, message);
    }

    [Fact]
    public void ForeachHoldsTheCollection()
    {
        string vasm = System.Text.RegularExpressions.Regex.Replace(Compiles("<int> l;\n foreach (var x in l) { }").Hasm, "    ;[^\n]*", "");
        Assert.Contains("PUSHLR 0\n    STLR 1", vasm);          // the list held as the loop starts
        Assert.Contains("LGET 1", vasm);
        Assert.Contains("RELL 1", vasm);                        // and let go after it
    }

    [Theory]
    [InlineData("file f = 1;", "a byte does not convert to file")]
    [InlineData("directory d = \"/\";", "a string does not convert to directory")]
    [InlineData("string s = File.Open(\"a\");", "a file does not convert to string")]
    public void FileMistakesAreRefused(string body, string message)
    {
        Refused(body, message, "    uses \"/Source/System/File\"\n    uses \"/Source/System/Directory\"\n");
    }

    [Fact]
    public void FloatsCompile()
    {
        var result = Compiles("""
            float a = 1.5;
            int i = 3;
            float b = a * i + 2 - 1e-3 / a;
            bool less = b < a;
            long l = long(-b);
            a += i;
            <float> floats;
            floats.Append(a);
            """);
        Assert.Equal(1, result.Program!.Flags);                // the float part: hvm hands it to hvmf
        string vasm = System.Text.RegularExpressions.Regex.Replace(result.Hasm, "    ;[^\n]*", "");
        Assert.Contains("PUSHI 0x3FC0\n    PUSHI0", vasm.Replace("16320", "0x3FC0"));
        foreach (string op in new[] { "FMUL", "FADD", "FSUB", "FDIV", "FLT", "FNEG", "FTOL", "WIDEN\n    FFROML" })
            Assert.Contains(op, vasm);
    }

    [Theory]
    [InlineData("float f = 1.5;\n int i = f;", "a float does not convert to int")]
    [InlineData("float f = 1.5;\n float g = f % 2;", "'%' is not defined on float and float")]
    [InlineData("float f = 1.5;\n float g = f & 1;", "'&' is not defined on float and float")]
    [InlineData("float[3] fs;", "an array's elements are bool, byte, char, uint, int or type, not float")]
    [InlineData("int i = 1;\n i += 1.5;", "'+=' is not defined on int and float")]
    [InlineData("float f = 1e39;", "a float literal past 3.4E+38")]
    [InlineData("string s = string(1.5);", "nothing casts to string")]
    public void FloatMistakesAreRefused(string body, string message)
    {
        Refused(body, message);
    }

    [Fact]
    public void FloatConstantsFold()
    {
        string vasm = Compiles("float f = -(1.5 * 2);\n int i = int(2.9);").Hasm;
        Assert.DoesNotContain("FMUL", vasm);
        Assert.DoesNotContain("FNEG", vasm);
        Assert.DoesNotContain("FTOL", vasm);
        Assert.Equal(0, Compiles("int i = int(2.9);").Program!.Flags);
    }

    [Fact]
    public void ADirectoryIsItsPath()
    {
        // a directory converts to and from its path with no code: Open holds the path it is given
        string vasm = Compiles("directory d = Directory.Open(\"/\");", "    uses \"/Source/System/Directory\"\n").Hasm;
        Assert.Contains("SYS 35", vasm);                        // Directory.Exists
        Assert.DoesNotContain("Directory.held", vasm);
    }

    [Fact]
    public void AMissingUnitIsNamed()
    {
        var result = Compile("program P\n{\n    uses \"/Source/System/Nothing\"\n    Hopper() { }\n}\n");
        Assert.Contains("uses \"/Source/System/Nothing\": no such file", string.Join("\n", result.Messages));
    }

    [Fact]
    public void EveryLibraryMemberCompiles()
    {
        // each library unit, its every method reached from one program
        var calls = new List<string>
        {
            "IO.WriteLn(true.ToString());", "char c = IO.Read();", "bool a = IO.IsAvailable;", "bool k = IO.IsBreak();",
            "string s = 'x'.ToString();", "bool d = 'x'.IsDigit();", "bool l = 'x'.IsLetterOrDigit();",
            "bool h = 'x'.IsHexDigit();", "bool w = 'x'.IsWhitespace();", "char u = 'x'.ToUpper();", "char o = 'X'.ToLower();",
            "string i = (-1).ToString();", "long il = (-1).ToLong();", "int ia = Int.Abs(-1);", "int im = Int.Min(1, 2);", "int ix = Int.Max(1, 2);",
            "string n = uint(5).ToString();", "long nl = uint(5).ToLong();", "uint nm = UInt.Min(1, 2);", "uint nx = UInt.Max(1, 2);",
            "string g = long(5).ToString();", "long ga = Long.Abs(-5);", "long gm = Long.Min(1, 2);", "long gx = Long.Max(1, 2);",
            "string b = byte(5).ToString();", "char bh = byte(5).ToHex();",
            "bool e = \"\".IsEmpty;", "bool sw = \"ab\".StartsWith('a');", "string ss = \"ab\".Substring(1);", "string s2 = \"ab\".Substring(0, 1);",
            "long t = Time.Millis;", "long ts = Time.Seconds;", "Time.Delay(1);",
            "MCU.PinMode(0, 1);", "MCU.DigitalWrite(0, true);", "bool p = MCU.DigitalRead(0);",
            "uint m = Memory.Available;", "Memory.WriteByte(0x1000, 1);", "byte mb = Memory.ReadByte(0x1000);",
            "Memory.WriteWord(0x1000, 1);", "uint mw = Memory.ReadWord(0x1000);",
            "Diagnostics.Die(1);",
            "<string> args = System.Arguments;", "string cd = System.CurrentDirectory;", "Runtime.Chain(\"ls\");",
            "bool fe = File.Exists(\"a\");", "File.Delete(\"a\");", "long fs = File.GetSize(\"a\");", "bool fr = File.Rename(\"a\", \"b\");",
            "file f = File.Create(\"a\");", "f.Append(byte(1));", "f.Append(\"x\");", "f.Append('x');", "f.Flush();",
            "f = File.Open(\"a\");", "bool fv = f.IsValid();", "byte fb = f.Read();", "string fl = f.ReadLine();",
            "bool de = Directory.Exists(\"d\");", "Directory.Create(\"d\");", "Directory.Delete(\"d\");",
            "directory dd = Directory.Open(\"d\");", "bool dv = dd.IsValid();", "uint dc = dd.GetDirectoryCount();",
            "uint df = dd.GetFileCount();", "string dn = dd.GetDirectory(0);", "string dg = dd.GetFile(0);",
            "string pn = Path.GetFileName(\"a\");", "string pd = Path.GetDirectoryName(\"a\");",
            "string pc = Path.Combine(\"a\", \"b\");", "string pe = Path.GetExtension(\"a\");",
            "string ft = 1.5.ToString();", "string f2 = 1.5.ToString(2);", "float fa = Float.Abs(-1.5);", "float fm = Float.Min(1, 2.5);",
            "float fx = Float.Max(1, 2.5);", "float fq = Float.Sqrt(2);", "float fra = Float.Radians(90);", "float fd = Float.Degrees(Float.Pi);",
        };
        var result = Compile($$"""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uses "/Source/System/Time"
                uses "/Source/System/MCU"
                uses "/Source/System/Memory"
                uses "/Source/System/File"
                uses "/Source/System/Directory"
                uses "/Source/System/Path"
                uses "/Source/System/Runtime"
                Hopper()
                {
                    {{string.Join("\n", calls)}}
                }
            }
            """);
        Assert.True(result.Success, string.Join("\n", result.Messages));
    }
}
