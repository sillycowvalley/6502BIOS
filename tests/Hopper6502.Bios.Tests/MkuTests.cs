using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// mku shares asm's units (Applets/Asm); what only mku needs is between <c>#ifdef MKU</c> and its
/// <c>#else</c> or <c>#endif</c>, so asm is the same program with or without it.
/// </summary>
public class MkuTests
{
    private readonly ITestOutputHelper log;

    public MkuTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>A source without its <c>#ifdef MKU</c> parts (each <c>#else</c> part kept).</summary>
    internal static string WithoutMku(string text)
    {
        var kept = new StringBuilder();
        int state = 0;                                  // 0 outside, 1 in MKU's part, 2 in its #else
        foreach (string line in text.Replace("\r", "").Split('\n'))
        {
            string t = line.Trim();
            if (state == 0 && t == "#ifdef MKU") { state = 1; continue; }
            if (state != 0 && t == "#else") { state = 2; continue; }
            if (state != 0 && t == "#endif") { state = 0; continue; }
            if (state != 1) kept.Append(line).Append('\n');
        }
        Assert.Equal(0, state);
        return kept.ToString();
    }

    [Fact]
    public void AsmIsTheSameWithoutMkusParts()
    {
        string folder = TestPaths.Repo(Path.Combine("Applets", "Asm"));
        int blocks = 0;
        string? Read(string p)
        {
            if (!File.Exists(p)) return null;
            string text = File.ReadAllText(p);
            if (Path.GetFullPath(p).StartsWith(folder, StringComparison.Ordinal) && text.Contains("#ifdef MKU"))
            {
                blocks++;
                return WithoutMku(text);
            }
            return text;
        }
        var without = Assembler.Assemble(Path.Combine(folder, "asm.asm"), new AssemblerOptions { ReadFile = Read });
        Assert.True(without.Success, string.Join("\n", without.Messages));
        var asm = Builds.Applet("Asm/asm.asm");
        log.WriteLine($"asm: {asm.End - asm.Origin:N0} bytes, ends at 0x{asm.End - 1:X4}; {blocks} files with MKU parts");
        Assert.True(blocks > 0);
        Assert.Equal(asm.Memory[asm.Origin..asm.End], without.Memory[without.Origin..without.End]);
    }

    /// <summary>
    /// A board with asm and mku in /bin and /usr/include as Install /usr leaves it, with the
    /// IDE's images if <paramref name="images"/>.
    /// </summary>
    internal static BiosMachine Card(bool images)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, images);
        m.Boot();
        return m;
    }

    private static string Hex(byte[] bytes) => string.Join(" ", bytes.Select(b => b.ToString("X2")));

    /// <summary>The IDE's image of a unit in the repository (as Install /usr builds it).</summary>
    internal static byte[] IdeImage(string repoPath)
    {
        string file = TestPaths.Repo(repoPath);
        byte[] source = File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray();
        byte[]? image = UnitImage.Build(file, source, UnitImage.ContextFor(file), out string? why);
        Assert.True(image != null, why);
        return image!;
    }

    [Theory]
    [InlineData("Applets/System/Float.asm", "usr/include/system/float", false, 18_421_783)]
    [InlineData("Applets/System/Float.asm", "usr/include/system/float", true, 18_361_709)]
    [InlineData("Applets/System/Long.asm", "usr/include/system/long", false, 11_861_051)]
    [InlineData("Applets/System/screen.asm", "usr/include/system/screen", false, 15_461_450)]
    [InlineData("Interface/ZeroPage.asm", "usr/include/interface/zeropage", false, 9_580_912)]
    [InlineData("Applets/C/Runtime/CMath.asm", "usr/include/c/cmath", false, 6_040_547)]
    [InlineData("Applets/C/Runtime/COled.asm", "usr/include/c/coled", false, 8_520_837)]
    public void MakesTheIdesImage(string repoPath, string boardPath, bool images, long recorded)
    {
        byte[] expected = IdeImage(repoPath);
        var m = Card(images);
        long start = m.Cycles;
        string text = m.Command("mku /" + boardPath + ".asm", 14_000_000L * 60).Replace("\r", "");
        log.WriteLine($"{text.Trim()} ({m.Cycles - start:N0} cycles{(images ? ", the units it uses pre-built" : "")})");
        Assert.Equal(Hex(expected), Hex(m.Disk.Read(boardPath + ".u")));
        Assert.True(m.Cycles - start <= recorded * 11 / 10, $"{m.Cycles - start:N0} cycles, recorded {recorded:N0}");
    }

    // ---- units of its own: every kind of declaration and relocation, and each refusal ----

    private const string Far = "unit V\n{\n    Far()\n    {\n        NOP\n    }\n    Inl() inline\n    {\n        INX\n        Far();\n    }\n}\n";
    private const string Other = "unit W\n{\n    Nothing()\n    {\n        NOP\n    }\n}\n";

    private static readonly string Nops = string.Concat(Enumerable.Repeat("        NOP\n", 130));

    private static readonly string Everything =
        "unit U\n{\n    uses \"v\"\n\n" +
        "#ifdef CPU_65C02S\n    const byte Mode = 3;\n#else\n    const byte Mode = 4;\n#endif\n" +
        "#ifndef NOTDEFINED\n    const uint Spot = ZP.ACCL + 2;\n#endif\n" +
        "#if defined(CPU_8MHZ) || !defined(UART_16C550)\n    const byte Other = 1;\n#endif\n" +
        "    enum Colour { Red, Green = 5, Blue }\n    flags Bits { One = 1, Two = 2 }\n" +
        "    const string hello = \"Hello\" + \", world\\n\";\n" +
        "    const byte[] bytes = { 1, Mode, \"ab\", 0 };\n" +
        "    const uint[] calls = { First, Second + 1, V.Far };\n" +
        "    const byte[] halves = { First % 256, (Second + 3) / 256, (hello - 1) / 256 };\n" +
        "    uses \"w\"\n" +
        "    First()\n    {\n        LDA # Colour.Blue\n        LDX # Bits.Two\n        LDA #(hello % 256)\n        LDY #(hello / 256)\n" +
        "        LDA hello + 2\n        LDA calls, X\n        STA Spot\n        Second();\n        V.Far();\n        Short();\n        V.Inl();\n" +
        "        if (Z) { NOP }\n        loop { DEX if (Z) { break; } }\n        JMP done\n    done:\n" +
        "        LDA #((Second + 5) % 256)\n        LDY #((Second + 5) / 256)\n        LDA bytes\n        JMP [calls]\n    }\n" +
        "    Second()\n    {\n        BBR0 ZP.ACCL, skip\n    skip:\n        if (BBS1, ZP.ACCL) { INX }\n" +
        "        switch (A)\n        {\n            case 1: { INX }\n            case 2: { INY }\n            default: { NOP }\n        }\n" +
        "        if (Z)\n        {\n" + Nops + "        }\n        loop\n        {\n" + Nops + "            DEY\n            if (Z) { break; }\n        }\n    }\n" +
        "    Short() inline\n    {\n        INX\n        INY\n    }\n" +
        "    Wide() noopt\n    {\n        LDA # Mode\n        V.Far();\n        Short();\n    }\n}\n";

    /// <summary>The IDE's image of /t/u.asm (with V in /t/v.asm and W in /t/w.asm), or null and why.</summary>
    private static byte[]? IdeImage(string unit, string v, out string? why)
    {
        var files = new Dictionary<string, string> { ["/t/v.asm"] = v, ["/t/w.asm"] = Other };
        return UnitImage.Build("/t/u.asm", Encoding.ASCII.GetBytes(unit), new[] { TestPaths.Repo("Applets/System/Definitions.asm") }, out why,
            p => files.TryGetValue(p.Replace('\\', '/'), out string? text) ? text : File.Exists(p) ? File.ReadAllText(p) : null);
    }

    /// <summary>mku on /t/u.asm (V and W beside it). Returns what it printed and the image, or null.</summary>
    private (string Text, byte[]? Image) Mku(string unit, string v = Far)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, false, "t");
        m.Disk.Write("t/u.asm", Encoding.ASCII.GetBytes(unit), false);
        m.Disk.Write("t/v.asm", Encoding.ASCII.GetBytes(v), false);
        m.Disk.Write("t/w.asm", Encoding.ASCII.GetBytes(Other), false);
        m.Boot();
        string text = m.Command("mku /t/u.asm", 14_000_000L * 60).Replace("\r", "");
        log.WriteLine(text.Trim());
        bool made = m.Disk.AllFiles().Any(f => f.Path == "/t/u.u");
        return (text, made ? m.Disk.Read("t/u.u") : null);
    }

    [Fact]
    public void MakesTheIdesImageOfEveryKind()
    {
        byte[]? expected = IdeImage(Everything, Far, out string? why);
        Assert.True(expected != null, why);
        var (_, image) = Mku(Everything);
        Assert.NotNull(image);
        Assert.Equal(Hex(expected!), Hex(image!));
    }

    [Theory]
    [InlineData("#define", "    Foo()\n    {\n    }\n#define FAST\n")]
    [InlineData("unqualified", "    Foo()\n    {\n        Far();\n    }\n")]
    [InlineData("address constant", "    const uint P = Foo;\n    Foo()\n    {\n    }\n")]
    [InlineData("operand", "    Foo()\n    {\n        LDA (Foo * 2)\n    }\n")]
    [InlineData("long branch inline", "    Foo() inline\n    {\n        if (Z)\n        {\nNOPS        }\n    }\n")]
    [InlineData("return inline", "    Foo() inline\n    {\n        return;\n    }\n")]
    [InlineData("EmulatorPCL", "    Foo()\n    {\n        BIT ZP.EmulatorPCL\n    }\n")]
    [InlineData("zero page address", "    Foo()\n    {\n        BBR0 (Foo % 256), done\n    done:\n    }\n")]
    [InlineData("jump table", "    Foo()\n    {\n        switch (X)\n        {\nCASES            default: { Bar(); }\n        }\n    }\n    Bar()\n    {\n    }\n")]
    public void RefusesWhatTheIdeRefuses(string what, string members)
    {
        string cases = string.Concat(Enumerable.Range(1, 9).Select(i => $"            case {i}: {{ Bar(); }}\n"));
        string unit = "unit U\n{\n    uses \"v\"\n" + members.Replace("NOPS", Nops).Replace("CASES", cases) + "}\n";
        Assert.True(IdeImage(unit, Far, out string? why) == null, what + ": the IDE builds it");
        log.WriteLine($"{what}: the IDE refuses: {why}");
        var (text, image) = Mku(unit);
        Assert.Null(image);
        Assert.Contains("u", text);
    }

    [Theory]
    [InlineData("program", "program U\n{\n    Hopper()\n    {\n    }\n}\n")]
    [InlineData("looks at what a unit it uses defines", "unit U\n{\n    uses \"v\"\n#ifdef FAST\n    Foo()\n    {\n    }\n#endif\n}\n")]
    public void RefusesAUnitTheIdeRefuses(string what, string unit)
    {
        string v = Far.Replace("unit V\n{\n", "unit V\n{\n#define FAST\n");
        Assert.True(IdeImage(unit, v, out string? why) == null, what + ": the IDE builds it");
        log.WriteLine($"{what}: the IDE refuses: {why}");
        var (text, image) = Mku(unit, v);
        Assert.Null(image);
        Assert.Contains("no image", text);
    }

    [Fact]
    public void ACardThatFillsUpKeepsTheOldImage()
    {
        // the old image stays as it was when the new one does not fit (the BIOS abandons the save)
        var m = new BiosMachine(boot: false, cardSectors: 8192);         // 4 MB
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, false);
        byte[] old = Encoding.ASCII.GetBytes("an old image");
        m.Disk.Write("usr/include/system/float.u", old, false);
        m.Disk.Write("filler", new byte[m.Disk.FreeBytes - 3 * 512], false);   // room for 3 sectors: float.u needs 9
        m.Boot();
        string text = m.Command("mku /usr/include/system/float.asm", 14_000_000L * 60).Replace("\r", "");
        log.WriteLine(text.Trim());
        Assert.Contains("cannot write /usr/include/system/float.u", text);
        Assert.Equal(old, m.Disk.Read("usr/include/system/float.u"));
        m.Disk.Check();
    }

    [Theory]
    [InlineData("fmandel.c")]
    [InlineData("snake.c")]
    public void AsmBuildsTheSameWithImagesMkuMade(string sample)
    {
        // the C runtime's and System's images made on the board by mku, listed as Install /usr
        // lists them: the program is the IDE's plain build, as with the IDE's images
        string name = Path.GetFileNameWithoutExtension(sample);
        var units = new[] { "usr/include/system/float", "usr/include/system/long", "usr/include/system/screen", "usr/include/interface/zeropage", "usr/include/c/cmath", "usr/include/c/coled" };
        var made = Card(false);
        foreach (string unit in units)
            Assert.Contains(unit + ".u: ", made.Command("mku /" + unit + ".asm", 14_000_000L * 60).Replace("\r", ""));
        var m = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)), null, disk =>
        {
            disk.Write(UnitImage.IndexPath[1..], UnitImage.Index(units.Select(u => "/" + u + ".u")), false);
            foreach (string unit in units) disk.Write(unit + ".u", made.Disk.Read(unit + ".u"), false);
        });
        long start = m.Cycles;
        Assert.Contains(name + ": ", CcTests.Compile(m, name));
        log.WriteLine($"cc and asm {name}.c, with mku's images: {m.Cycles - start:N0} cycles");
        Assert.Equal(Hex(AsmImageTests.PlainOnCard(m, $"/c/{name}.asm")), Hex(m.Disk.Read("c/" + name)));
    }

    // ---- mku with no unit: every large unit in /usr/include, and /usr/include/images ----

    /// <summary>The images on a card and its list, by path.</summary>
    private static Dictionary<string, string> Images(BiosMachine m) =>
        m.Disk.AllFiles().Where(f => f.Path.EndsWith(".u", StringComparison.Ordinal) || f.Path == UnitImage.IndexPath)
            .ToDictionary(f => f.Path, f => Hex(m.Disk.Read(f.Path[1..])));

    private (string Text, long Cycles) Run(BiosMachine m, string command)
    {
        long start = m.Cycles;
        string text = m.Command(command, 14_000_000L * 120).Replace("\r", "");
        log.WriteLine($"{command}: {m.Cycles - start:N0} cycles\n{text.Trim()}");
        return (text, m.Cycles - start);
    }

    [Fact]
    public void MakesWhatInstallUsrMakes()
    {
        // from sources alone, mku makes the images and the list that Install /usr sends
        var m = Card(false);
        var (text, cycles) = Run(m, "mku");
        Assert.Equal(Images(Card(true)), Images(m));
        Assert.True(cycles <= 67_866_518L * 11 / 10, $"{cycles:N0} cycles");
        // then every image is up to date: nothing is built again
        var (again, checkedCycles) = Run(m, "mku");
        Assert.Equal(6, again.Split('\n').Count(l => l.EndsWith(": up to date", StringComparison.Ordinal)));
        Assert.True(checkedCycles <= 12_221_275L * 11 / 10, $"{checkedCycles:N0} cycles");
        Assert.Equal(Images(Card(true)), Images(m));
    }

    [Fact]
    public void RebuildsOnlyAnImageThatNoLongerMatches()
    {
        // long.u is the image of another long.asm (as if the source changed after Install /usr):
        // mku builds it again, and only it
        string file = TestPaths.Repo("Applets/System/Long.asm");
        string other = File.ReadAllText(file).Replace("\r", "") + "// another long.asm\n";
        byte[]? stale = UnitImage.Build(file, Encoding.ASCII.GetBytes(other), UnitImage.ContextFor(file), out string? why);
        Assert.True(stale != null, why);
        var installed = Card(true);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, false);
        foreach (var (path, _) in Images(installed))
            m.Disk.Write(path[1..], path.EndsWith("/long.u", StringComparison.Ordinal) ? stale! : installed.Disk.Read(path[1..]), false);
        m.Boot();
        var (text, _) = Run(m, "mku");
        Assert.Contains("/usr/include/system/long.u: ", text);
        Assert.Equal(5, text.Split('\n').Count(l => l.EndsWith(": up to date", StringComparison.Ordinal)));
        Assert.Equal(Images(installed), Images(m));
    }

    [Fact]
    public void OneUnitsImageIsListed()
    {
        var m = Card(false);
        Run(m, "mku /usr/include/system/float.asm");
        Assert.Equal(UnitImage.Index(new[] { "/usr/include/system/float.u" }), m.Disk.Read(UnitImage.IndexPath[1..]));
        Run(m, "mku /usr/include/c/cmath.asm");
        Run(m, "mku /usr/include/system/float.asm");            // listed once
        Assert.Equal(UnitImage.Index(new[] { "/usr/include/system/float.u", "/usr/include/c/cmath.u" }), m.Disk.Read(UnitImage.IndexPath[1..]));
    }

    // ---- format 2: what an image depends on ----

    private const string UsesLong = "program P\n{\n#define CPU_65C02S\nuses \"/usr/include/system/definitions\"\nuses \"/usr/include/system/long\"\nHopper()\n{\nLong.Add();\nLong.Mul();\n}\n}\n";
    private const string UsesCMath = "program P\n{\n#define CPU_65C02S\nuses \"/usr/include/c/czp\"\nuses \"/usr/include/c/cmath\"\nHopper()\n{\nCMath.Mul16();\nCMath.Div32();\n}\n}\n";

    [Theory]
    [InlineData("/usr/include/interface/zeropage.asm", "const byte NEXT0                = 0x16;", "const byte NEXT0                = 0x66;", UsesLong, "long")]
    [InlineData("/usr/include/c/czp.asm", "const byte TOP0         = 0x12;", "const byte TOP0         = 0x62;", UsesCMath, "cmath")]
    public void AnImageWhoseUnitsChangedIsNotTrusted(string changed, string from, string to, string program, string unit)
    {
        // a unit the image took values from changed on the card after Install /usr: asm reads the
        // unit's source (the program is the IDE's plain build of the sources as they are now), and
        // mku makes the image again
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, true, (path, source) =>
        {
            if (path != changed) return source;
            string text = Encoding.ASCII.GetString(source);
            Assert.Contains(from, text);
            return Encoding.ASCII.GetBytes(text.Replace(from, to));
        }, "t");
        m.Disk.Write("t/p.asm", Encoding.ASCII.GetBytes(program), false);
        m.Boot();
        Assert.Contains("p: ", Run(m, "asm /t/p.asm").Text);
        Assert.Equal(Hex(AsmImageTests.PlainOnCard(m, "/t/p.asm")), Hex(m.Disk.Read("t/p")));
        var (text, _) = Run(m, "mku");
        Assert.Contains($"/{unit}.u: ", text);
        Assert.DoesNotContain($"/{unit}.u: up to date", text);
        // with the new image, the same program
        Assert.Contains("q: ", Run(m, "asm /t/p.asm /t/q").Text);
        Assert.Equal(Hex(m.Disk.Read("t/p")), Hex(m.Disk.Read("t/q")));
    }

    [Fact]
    public void AnOldImageIsLeftAlone()
    {
        // an image of format 1 (as Install /usr made them before): asm reads the source, and mku
        // makes the image again
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.Write("bin/mku", Builds.Applet("Asm/mku.asm").Image, true);
        CcTests.UsrInclude(m.Disk, false, "t");
        byte[] old = IdeImage("Applets/System/Long.asm");
        old[2] = 1;
        m.Disk.Write("usr/include/system/long.u", old, false);
        m.Disk.Write(UnitImage.IndexPath[1..], UnitImage.Index(new[] { "/usr/include/system/long.u" }), false);
        m.Disk.Write("t/p.asm", Encoding.ASCII.GetBytes(UsesLong), false);
        m.Boot();
        Assert.Contains("p: ", Run(m, "asm /t/p.asm").Text);
        Assert.Equal(Hex(AsmImageTests.PlainOnCard(m, "/t/p.asm")), Hex(m.Disk.Read("t/p")));
        var (text, _) = Run(m, "mku");
        Assert.Contains("/usr/include/system/long.u: 2", text);
        Assert.Equal(Hex(IdeImage("Applets/System/Long.asm")), Hex(m.Disk.Read("usr/include/system/long.u")));
    }
}
