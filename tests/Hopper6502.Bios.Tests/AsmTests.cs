using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The board's own assembler (Applets/Asm, /bin/asm) on the emulated v2 board: it assembles
/// programs from the card, and each program it writes must be byte for byte what the IDE's
/// assembler makes with only the optimisations asm makes (AssemblerOptions.AsTheBoard).
/// </summary>
public class AsmTests
{
    private readonly ITestOutputHelper log;

    public AsmTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>A board with /bin/asm and the repository's sources under /h (Applets/System, Interface, Benchmarks).</summary>
    private static BiosMachine Board(params (string path, string text)[] extra) => Board(false, extra);

    /// <summary>
    /// As <see cref="Board(ValueTuple{string, string}[])"/>, but with <paramref name="images"/> the
    /// units are only in /usr/include, each with its pre-built image, as Install /usr leaves them
    /// (asm finds them there for a uses path that leads nowhere, and looks for images only there).
    /// </summary>
    private static BiosMachine Board(bool images, params (string path, string text)[] extra)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.MakeFolder("h");
        m.Disk.MakeFolder("h/Applets");
        if (images) CcTests.UsrInclude(m.Disk, true);
        else
        {
            Tree(m.Disk, "Applets/System", "h/Applets/System");
            Tree(m.Disk, "Interface", "h/Interface");
        }
        Tree(m.Disk, "Applets/Commands", "h/Applets/Commands");
        Tree(m.Disk, "Benchmarks", "h/Benchmarks");
        m.Disk.MakeFolder("h/t");
        foreach (var (path, text) in extra)       // in /h/t, or from the root for a path that starts with '/'
            m.Disk.Write(path.StartsWith('/') ? path[1..] : "h/t/" + path, Encoding.ASCII.GetBytes(text.Replace("\r\n", "\n")), false);
        m.Boot();
        return m;
    }

    /// <summary>Copies a repository folder's .asm files onto the card (a name over 15 characters loses its ".asm").</summary>
    private static void Tree(CfDisk disk, string repoFolder, string diskFolder)
    {
        disk.MakeFolder(diskFolder);
        foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.asm").OrderBy(f => f, StringComparer.Ordinal))
        {
            string name = Path.GetFileName(file);
            if (name.Length > 15) name = Path.GetFileNameWithoutExtension(file);
            if (name.Length > 15) continue;
            disk.Write(diskFolder + "/" + name, File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
        }
    }

    /// <summary>Runs asm on the board and returns what it printed and the program it wrote (null if none).</summary>
    private (string text, byte[]? program) Assemble(BiosMachine m, string source, string output = "out")
    {
        long start = m.Cycles;
        string text = m.Command($"asm {source} /{output}", 4_000_000_000).Replace("\r", "");
        log.WriteLine(text);
        log.WriteLine($"asm {source}: {m.Cycles - start:N0} cycles ({(m.Cycles - start) / (double)HopperSbcV2.FastClockHz:F2} s at 14.7456 MHz)");
        var file = m.Disk.AllFiles().FirstOrDefault(f => f.Path == "/" + output);
        return (text, file == null ? null : m.Disk.Read(output));
    }

    private static string Hex(byte[] bytes) => string.Join(" ", bytes.Select(b => b.ToString("X2")));

    /// <summary>The IDE's build of a program, as the board's asm makes it, held in memory.</summary>
    private static byte[] BoardOf(string program)
    {
        string path = Path.Combine(Path.GetTempPath(), "AsmTests", "Main.asm");
        var result = Assembler.Assemble(path, new AssemblerOptions
        {
            ReadFile = p => p == path ? program : null,
            AsTheBoard = true,
        });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result.Image;
    }

    private const string Head = "program T\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n";

    [Theory]
    [InlineData("LDA #1")]
    [InlineData("LDA #1 STA 0x60 LDX 0x61 INX\nSTX 0x1234")]
    [InlineData("if (Z) { INX } else { DEX }")]
    [InlineData("loop { DEX if (Z) { break; } INY }")]
    [InlineData("if (C) { INX } else if (NC) { DEX } else { INY }")]
    [InlineData("if (BBS7, 0x12) { INX } LDA [0x60], Y STA [0x62] JMP [0x0300] LDA 0x60, X")]
    [InlineData("ASL A LSR ROL 0x60 INC A DEC")]
    [InlineData("BNE -5 BEQ +3 BBR0 0x12, +2")]
    public void SmallPrograms(string body)
    {
        string program = Head + "Hopper()\n{\n" + body + "\n}\n}\n";
        var m = Board(("small.asm", program));
        var (text, output) = Assemble(m, "/h/t/small.asm");
        Assert.True(output != null, text);
        Assert.Equal(Hex(BoardOf(program)), Hex(output!));
    }

    [Fact]
    public void ConstantsStringsMethodsAndData()
    {
        string program = Head +
            "const byte zp = 0x60;\nconst uint buffer = 0x0700 + 16 * 2;\nconst string msg = \"hi\" + \"!\\n\";\n" +
            "const byte[] table = { 1, 2, zp, 'A', \"xy\" };\nconst uint[] words = { buffer, msg, 0x1234 };\n" +
            "enum Colour { Red, Green = 5, Blue }\nflags Bits { One = 0x01, Two = 0x02 }\n" +
            "Hopper()\n{\nLDA #(msg % 256) STA zp LDA #(msg / 256) STA zp+1\nLDA table, X LDY words+2, X\n" +
            "LDA # Colour.Blue ORA #(Bits.One | Bits.Two) STA buffer\nhelper(); other(); helper();\n}\n" +
            "other() { LDA #(1 << 4) LDX # (0x100 >> 4) - 1 }\nhelper() { two(); }\ntwo() inline { INX INX }\n}\n";
        var m = Board(("data.asm", program));
        var (text, output) = Assemble(m, "/h/t/data.asm");
        Assert.True(output != null, text);
        Assert.Equal(Hex(BoardOf(program)), Hex(output!));
    }

    [Fact]
    public void ConstantArithmetic()
    {
        // the operators on signed 32-bit values (each result's four bytes), as the IDE works them out
        var pairs = new (long a, long b)[]
        {
            (7, 3), (-7, 3), (7, -3), (-7, -3), (0, 5), (5, 1), (-1, 1), (255, 255), (256, 255),
            (123456789, 1000), (-123456789, 1000), (65535, 32767), (0x12345678, 0x9ABC),
            (-2147483647, 65536), (2147483647, -2), (1000000, -77), (40000, 40000), (-1, -1),
        };
        var sb = new StringBuilder(Head + "const byte[] t = {\n");
        foreach (var (a, b) in pairs)
            foreach (string op in new[] { "+", "-", "*", "/", "%", "&&", "||", "<", ">", "<=", ">=", "==", "!=", "&", "|", "^" })
                for (int shift = 0; shift < 32; shift += 8)
                    sb.Append($"(({a}) {op} ({b}) >> {shift}) & 0xFF,\n");
        foreach (var (a, _) in pairs)
            sb.Append($"(~({a}) >> 8) & 0xFF, !({a}), -({a}) & 0xFF,\n");
        sb.Append("0 };\nHopper()\n{\nLDA t\n}\n}\n");
        string program = sb.ToString();
        var m = Board(("arith.asm", program));
        var (text, output) = Assemble(m, "/h/t/arith.asm");
        Assert.True(output != null, text);
        Assert.Equal(Hex(BoardOf(program)), Hex(output!));
    }

    [Fact]
    public void LongBranchesGrow()
    {
        string filler = string.Concat(Enumerable.Repeat("STA 0x1234\n", 50));   // 150 bytes
        string program = Head + "Hopper()\n{\nloop\n{\nif (Z) { " + filler + " }\nDEX\nif (Z) { break; }\n" + filler + "}\n}\n}\n";
        var m = Board(("long.asm", program));
        var (text, output) = Assemble(m, "/h/t/long.asm");
        Assert.True(output != null, text);
        Assert.Equal(Hex(BoardOf(program)), Hex(output!));
    }

    [Fact]
    public void SwitchesAndLabels()
    {
        string program = Head +
            "Hopper()\n{\nswitch (A)\n{\ncase 1:\ncase 2: { INX }\ncase 'x': { DEX }\ndefault: { INY }\n}\n" +
            "switch (X) { case 0: { a(); } case 1: { a(); } }\n" +
            "again:\nDEX\nBNE again\nBRA done\nJMP again\ndone:\nNOP\n}\na() { INX }\n}\n";
        var m = Board(("sw.asm", program));
        var (text, output) = Assemble(m, "/h/t/sw.asm");
        Assert.True(output != null, text);
        Assert.Equal(Hex(BoardOf(program)), Hex(output!));
    }

    [Fact]
    public void AMissingUnitSaysWhereItLooked()
    {
        string program = Head + "uses \"../Lib/Missing\"\nHopper()\n{\n}\n}\n";
        var m = Board(("miss.asm", program));
        var (text, output) = Assemble(m, "/h/t/miss.asm");
        Assert.Null(output);
        Assert.Equal("file not found: /h/Lib/Missing.asm or /usr/include/lib/missing.asm\n", text);
    }

    [Fact]
    public void FindsUnitsInUsrInclude()
    {
        // the card as the IDE's Install /usr leaves it: lower-case names, the units in /usr/include
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/src", "usr/src/asm", "usr/include", "usr/include/system", "usr/include/interface" })
            m.Disk.MakeFolder(folder);
        void Lower(string repoFolder, string diskFolder)
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.asm"))
            {
                string name = Path.GetFileName(file).ToLowerInvariant();
                if (name.Length > 15) name = name[..^4];
                if (name.Length > 15) continue;
                m.Disk.Write(diskFolder + "/" + name, File.ReadAllBytes(file), false);
            }
        }
        Lower("Applets/System", "usr/include/system");
        Lower("Interface", "usr/include/interface");
        Lower("Benchmarks", "usr/src/asm");
        m.Boot();
        m.Command("cd /usr/src/asm");
        var (text, _) = Assemble(m, "sieve.asm", "sieve");
        Assert.Contains("290 bytes", text);
        Assert.Equal(Hex(Builds.Board("Benchmarks/Sieve.asm").Image), Hex(m.Disk.Read("sieve")));
        Assert.Contains("1899 primes", m.Command("/sieve", 20_000_000_000));
    }

    [Theory]
    [InlineData("cat", false)]
    [InlineData("cat", true)]
    [InlineData("cp", false)]
    [InlineData("cp", true)]
    [InlineData("df", false)]
    [InlineData("df", true)]
    [InlineData("diskerr", false)]
    [InlineData("diskerr", true)]
    [InlineData("xd", false)]
    [InlineData("xd", true)]
    [InlineData("ls", false)]
    [InlineData("ls", true)]
    [InlineData("mkdir", false)]
    [InlineData("mkdir", true)]
    [InlineData("mv", false)]
    [InlineData("mv", true)]
    [InlineData("pwd", false)]
    [InlineData("pwd", true)]
    [InlineData("rm", false)]
    [InlineData("rm", true)]
    [InlineData("rmdir", false)]
    [InlineData("rmdir", true)]
    [InlineData("time", false)]
    [InlineData("time", true)]
    public void Commands(string name, bool images)
    {
        var m = Board(images);
        var (text, output) = Assemble(m, $"/h/Applets/Commands/{name}.asm", "prog");
        Assert.True(output != null, text);
        Assert.Equal(Hex(Builds.Board($"Applets/Commands/{name}.asm").Image), Hex(output!));
    }

    [Fact]
    public void UsesAUnit()
    {
        string program = Head + "uses \"u\"\nHopper()\n{\nU.Foo(); LDA # U.K\n}\n}\n";
        string unit = "unit U\n{\nconst byte K = 7;\nFoo() { INX }\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
    }

    [Fact]
    public void KeepsOnlyWhatIsReached()
    {
        // a unit far bigger than the arena, of which the program uses a little: one pass runs out
        // of memory, so asm reads twice, keeping only the bodies of the methods Hopper() reaches
        var unit = new StringBuilder("unit U\n{\nconst uint[] Table = { Viaarray, 7 };\nconst uint ViaConst = Viaconst;\n" +
            "enum E { A = 1, B }\nUsed() { LDA # E.B Deeper(); }\nDeeper() { Inlined(); LDA #(Viaaddress % 256) }\n" +
            "Inlined() inline { INX }\nViaaddress() { INY }\nViaarray() { DEY }\nViaconst() { DEX }\n");
        for (int i = 0; i < 70; i++)
        {
            unit.Append($"Unused{i}()\n{{\n");
            for (int j = 0; j < 50; j++) unit.Append("    LDA 0x1234 STA 0x1235 // filler\n");
            unit.Append(i % 2 == 0 ? "    Used();\n}\n" : "}\n");
        }
        unit.Append("}\n");
        string program = Head + "uses \"u\"\nHopper()\n{\nU.Used(); LDA U.Table LDX #(U.ViaConst / 256)\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        Assert.Equal(2, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: pass 2, not the one pass
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit.ToString() };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
    }

    /// <summary>
    /// A program bigger than the arena whose every method is reached: one pass and two run out of
    /// memory, so asm keeps no method's body and reads each back from its file when it assembles
    /// it (big mode, AZ.fMode 3), and makes the program in temporary pieces (/.asma ...) that it
    /// then joins. The program is the IDE's, byte for byte, and the pieces are gone.
    /// </summary>
    [Fact]
    public void ReadsBodiesBack()
    {
        var unit = new StringBuilder("unit U\n{\nconst uint[] Table = { First, 7 };\nconst string Hello = \"hi\";\n" +
            "Inlined() inline { INX }\nFirst() { Inlined(); LDA #(Hello % 256) Second0(); }\n");
        for (int i = 0; i < 70; i++)
        {
            unit.Append($"Second{i}()\n{{\n    loop\n    {{\n");
            for (int j = 0; j < 50; j++) unit.Append(j % 10 == 0 ? $"    L{j}:\n    if (Z) {{ BRA L{j} }}\n" : "    LDA 0x1234 STA 0x1235 // filler\n");
            unit.Append(i < 69 ? $"    Second{i + 1}();\n    break;\n    }}\n}}\n" : "    break;\n    }\n}\n");
        }
        unit.Append("}\n");
        string program = Head + "uses \"u\"\nHopper()\n{\nU.First(); LDA U.Table\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        Assert.Equal(3, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: big
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit.ToString() };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/.asm", StringComparison.Ordinal));

        // a card with room for the pieces but not for the program as well: "cannot write", and
        // the pieces are deleted all the same
        var full = Board(("main.asm", program), ("u.asm", unit.ToString()));
        full.Disk.Write("filler", new byte[(int)full.Disk.FreeBytes - output!.Length * 3 / 2], false);
        long free = full.Disk.FreeBytes;
        var (failed, none) = Assemble(full, "/h/t/main.asm");
        Assert.Null(none);
        Assert.Contains("cannot write", failed);
        Assert.DoesNotContain(full.Disk.AllFiles(), f => f.Path.StartsWith("/.asm", StringComparison.Ordinal));
        Assert.Equal(free, full.Disk.FreeBytes);
    }

    /// <summary>
    /// Big mode with a label of its own on every few lines, as pas writes them: the name entries a
    /// line inside a body makes are given back after it, and those a body makes when it is read
    /// back are given back with the method, so the labels take no room (kept, their 1,000 entries
    /// of 28 bytes would not fit beside the rest). The program is the IDE's.
    /// </summary>
    [Fact]
    public void GivesBackTheNamesInBodies()
    {
        var unit = new StringBuilder("unit U\n{\nFirst() { Second0(); }\n");
        for (int i = 0; i < 100; i++)
        {
            unit.Append($"Second{i}()\n{{\n");
            for (int j = 0; j < 10; j++)
                unit.Append($"LabelWithALongName{i:D2}{j:D2}:\n    LDA 0x1234 if (Z) {{ BRA LabelWithALongName{i:D2}{j:D2} }}\n");
            unit.Append(i < 99 ? $"    Second{i + 1}();\n}}\n" : "}\n");
        }
        unit.Append("}\n");
        string program = Head + "uses \"u\"\nHopper()\n{\nU.First();\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        Assert.Equal(3, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: big
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit.ToString() };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/.asm", StringComparison.Ordinal));
    }

    /// <summary>
    /// In big mode a const string's value is not kept: its text is read back from its file when
    /// the string's size is worked out (Decls) and when it is placed (Gen). The program is the
    /// IDE's, byte for byte, for strings on one line and on several, with escapes, beside an
    /// array of strings (kept as it is).
    /// </summary>
    [Fact]
    public void ReadsConstStringsBack()
    {
        var unit = new StringBuilder("unit U\n{\n    const string greeting = \"hello\\x00world\\n\";\n");
        unit.Append("    const string table = \"lod       \\x00ldo \" +\n        \"  \\x00str\" +\n        \"\";\n");
        unit.Append("    const byte[] mixed = { 1, \"ab\", 2 };\n");
        unit.Append("First() { LDA #(greeting % 256) LDA #(table % 256) LDA mixed Second0(); }\n");
        for (int i = 0; i < 100; i++)
        {
            unit.Append($"Second{i}()\n{{\n");
            for (int j = 0; j < 10; j++)
                unit.Append($"LabelWithALongName{i:D2}{j:D2}:\n    LDA 0x1234 if (Z) {{ BRA LabelWithALongName{i:D2}{j:D2} }}\n");
            unit.Append(i < 99 ? $"    Second{i + 1}();\n}}\n" : "}\n");
            if (i % 10 == 0) unit.Append($"    const string s{i} = \"string number {i}\" + \"!\";\n");
        }
        unit.Append("Last() { LDA #(s10 % 256) LDA #(s90 / 256) }\n}\n");
        string program = Head + "uses \"u\"\n    const string mine = \"in the program\";\nHopper()\n{\nU.First();\nU.Last();\nLDA #(mine % 256)\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        Assert.Equal(3, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: big
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit.ToString() };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
    }

    /// <summary>
    /// In big mode the used data are listed apart from the methods (after the token store), so a
    /// program may use 255 methods and its data besides: here 200 methods and 120 strings, past
    /// the 256 of one pass and two. The program is the IDE's, byte for byte.
    /// </summary>
    [Fact]
    public void BigModeListsDataApart()
    {
        var unit = new StringBuilder("unit U\n{\n");
        for (int i = 0; i < 200; i++)
        {
            unit.Append($"    const string s{i} = \"string {i}\";\n");
            if (i < 120 && i % 2 == 0) unit.Append($"    const byte[] a{i} = {{ {i}, \"x\" }};\n");
            unit.Append($"M{i}()\n{{\n");
            for (int j = 0; j < 12; j++) unit.Append($"    LDA 0x1234 // a body long enough that the program is big {j}\n");
            if (i < 120) unit.Append(i % 2 == 0 ? $"    LDA #(s{i} % 256) LDA a{i}\n" : $"    LDA #(s{i} / 256)\n");
            unit.Append(i < 199 ? $"    M{i + 1}();\n}}\n" : "}\n");
        }
        unit.Append("}\n");
        string program = Head + "uses \"u\"\nHopper()\n{\nU.M0();\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.True(output != null, text);
        Assert.Equal(3, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: big
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit.ToString() };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        Assert.Equal(Hex(plain.Image), Hex(output!));
    }

    /// <summary>
    /// A program may be larger than 32 KB (the BIOS loads a file of any size that fits below the
    /// top of RAM): here about 40 KB of strings past 0x8000, and methods using them, assembled in
    /// one pass (it goes big itself) and in big mode, and 50 KB (13 pieces in big mode), each the
    /// IDE's program byte for byte. One that would reach 0xE000 is "the program is too big".
    /// </summary>
    [Theory]
    [InlineData(40, false)]
    [InlineData(40, true)]
    [InlineData(50, true)]
    [InlineData(56, false)]
    public void ProgramsPast32K(int strings, bool startBig)
    {
        var sb = new StringBuilder(Head);
        for (int i = 0; i < strings; i++)
        {
            sb.Append($"    const string t{i} = ");
            sb.Append(string.Join(" +\n        ", Enumerable.Range(0, 5).Select(r => "\"" + new string((char)('a' + (i + r) % 26), 200) + "\"")));
            sb.Append(";\n");
        }
        sb.Append("    const string far = \"past 0x8000\";\n");
        for (int i = 0; i < strings; i++)
            sb.Append($"M{i}()\n{{\n    LDA #(t{i} % 256)\n    LDA #(t{i} / 256)\n    LDX #(far % 256) LDY #(far / 256)\n    if (Z) {{ BRA done{i} }}\n    NOP\ndone{i}:\n    M{(i + 1) % strings}();\n}}\n");
        sb.Append("Hopper()\n{\n    M0();\n}\n}\n");
        string program = sb.ToString();
        var m = Board(("main.asm", program));
        if (startBig)
        {
            var asm = Builds.Applet("Asm/asm.asm");
            byte[] image = (byte[])asm.Image.Clone();
            image[asm.Symbols["Asm.startMode"] - asm.Origin] = 3;
            m.Disk.Write("bin/asm", image, true);
        }
        var (text, output) = Assemble(m, "/h/t/main.asm");
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program };
        var plain = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(plain.Success, string.Join("\n", plain.Messages));
        if (0x0B00 + plain.Image.Length >= 0xE000)
        {
            Assert.Null(output);
            Assert.Contains("the program is too big", text);
            return;
        }
        Assert.True(output != null, text);
        Assert.True(output!.Length > 32767, $"{output.Length} bytes");
        Assert.Equal(Hex(plain.Image), Hex(output));
    }

    /// <summary>
    /// In big mode a body read back must fit on its own: one that does not is "out of memory"
    /// (once: asm does not start again), and no piece is left.
    /// </summary>
    [Fact]
    public void ABodyTooBigToReadBack()
    {
        var unit = new StringBuilder("unit U\n{\nFirst()\n{\n");
        for (int j = 0; j < 3000; j++) unit.Append("    LDA 0x1234 STA 0x1235 // a long body, read back whole\n");
        unit.Append("}\n}\n");
        string program = Head + "uses \"u\"\nHopper()\n{\nU.First();\n}\n}\n";
        var m = Board(("main.asm", program), ("u.asm", unit.ToString()));
        var (text, output) = Assemble(m, "/h/t/main.asm");
        Assert.Null(output);
        Assert.Contains("u.asm:3: out of memory", text);
        Assert.Equal(3, m.Sbc.PeekRam(0xD9));                  // AZ.fMode: big
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.StartsWith("/.asm", StringComparison.Ordinal));
    }

    [Theory]
    [InlineData("Sieve", false)]
    [InlineData("Sieve", true)]
    [InlineData("Fibo", false)]
    [InlineData("Fibo", true)]
    [InlineData("NRL", false)]
    [InlineData("NRL", true)]
    [InlineData("Crunch", false)]
    [InlineData("Crunch", true)]
    [InlineData("Mandelbrot", false)]
    [InlineData("Mandelbrot", true)]
    public void Benchmarks(string name, bool images)
    {
        var m = Board(images);
        var (text, output) = Assemble(m, $"/h/Benchmarks/{name}.asm", "prog");
        Assert.True(output != null, text);
        var plain = Builds.Board($"Benchmarks/{name}.asm");
        Assert.Equal(Hex(plain.Image), Hex(output!));
        // and it runs
        string run = m.Command("/prog", 20_000_000_000);
        Assert.Contains(name switch
        {
            "Sieve" => "1899 primes",
            "Fibo" => "Fibo (16) = 987",
            "NRL" => "500500",
            "Crunch" => "Finished.",
            _ => PlainBuildTests.MandelbrotRow,
        }, run);
    }

    [Theory]
    [InlineData("Hopper()\n{\nLDA #1\n}\n}\n", "")]
    [InlineData("Hopper()\n{\nLDA # Nope.Thing\n}\n}\n", "/h/t/err.asm:6: unknown name: Nope.Thing\n")]
    [InlineData("Hopper()\n{\nLDA #1 )\n}\n}\n", "/h/t/err.asm:6: syntax error\n")]
    [InlineData("Hopper()\n{\nbreak;\n}\n}\n", "/h/t/err.asm:7: break or continue outside a loop\n")]
    [InlineData("Hopper()\n{\nSTA #1\n}\n}\n", "/h/t/err.asm:7: no such addressing mode\n")]
    [InlineData("const byte k = 1;\nHopper()\n{\nk();\n}\n}\n", "/h/t/err.asm:7: not a method: k\n")]
    [InlineData("#if FOO &&\n#endif\nHopper()\n{\n}\n}\n", "/h/t/err.asm:5: bad #if\n")]
    public void ReportsErrors(string rest, string expected)
    {
        var m = Board(("err.asm", Head + rest));
        var (text, output) = Assemble(m, "/h/t/err.asm");
        if (expected.Length == 0) { Assert.NotNull(output); return; }
        Assert.Null(output);
        Assert.Equal(expected, text);
    }

    /// <summary>
    /// With /.turbo.err there (turbo makes it, empty, before it compiles), asm's error line also
    /// goes to that file, for turbo: System/ErrorFile, in asm's lean mode (ERRORFILE_LEAN).
    /// </summary>
    [Theory]
    [InlineData("Hopper()\n{\nLDA # Nope.Thing\n}\n}\n", "/h/t/err.asm:6: unknown name: Nope.Thing\n")]
    [InlineData("Hopper()\n{\nSTA #1\n}\n}\n", "/h/t/err.asm:7: no such addressing mode\n")]
    [InlineData("uses \"Nowhere\"\nHopper()\n{\n}\n}\n", "file not found: /h/t/Nowhere.asm or /usr/include/t/nowhere.asm\n")]
    public void ErrorLineForTurbo(string rest, string expected)
    {
        var m = Board(("err.asm", Head + rest), ("/.turbo.err", ""));
        var (text, output) = Assemble(m, "/h/t/err.asm");
        Assert.Null(output);
        Assert.Equal(expected, text);
        Assert.Equal(expected.TrimEnd('\n'), Encoding.ASCII.GetString(m.Disk.Read(".turbo.err")));
    }

    /// <summary>
    /// The arena asm leaves free (in one pass) after building a C sample (cc, then asm on its .asm with the C
    /// runtime and the System units): the bytes between the token store's end and the names and
    /// declarations (AZ.tokW, AZ.symTop), read from zero page once asm is back at the prompt.
    /// Docs/Asm.md, "Memory", has the figures; it fails if one shrinks by more than 10%.
    /// </summary>
    [Theory]
    [InlineData("hello.c", false, 29_550)]
    [InlineData("hello.c", true, 29_310)]
    [InlineData("sieve.c", false, 27_033)]
    [InlineData("sieve.c", true, 26_793)]
    [InlineData("snake.c", false, 6_496)]
    [InlineData("snake.c", true, 9_791)]
    [InlineData("fmandel.c", false, 648)]
    [InlineData("fmandel.c", true, 5_177)]
    public void ArenaLeft(string sample, bool images, int recorded)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var m = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)), null, images);
        Assert.Contains(name + ": ", CcTests.Compile(m, name));
        int tokW = m.Sbc.PeekRam(0x62) | m.Sbc.PeekRam(0x63) << 8;
        int symTop = m.Sbc.PeekRam(0x64) | m.Sbc.PeekRam(0x65) << 8;
        int code = Builds.Applet("Asm/asm.asm").End;
        int free = symTop - tokW;
        log.WriteLine($"asm's code ends at 0x{code:X4}; {name}.asm leaves {free:N0} bytes free (recorded {recorded:N0}){(images ? ", pre-built units" : "")}: " +
            $"tokens to 0x{tokW:X4}, names and declarations 0x{symTop:X4}-0xCFFF");
        Assert.True(symTop > tokW && symTop <= 0xD000, $"tokW 0x{tokW:X4}, symTop 0x{symTop:X4}");
        Assert.True(free >= recorded * 9 / 10, $"{free} bytes free, recorded {recorded}");
    }
}
