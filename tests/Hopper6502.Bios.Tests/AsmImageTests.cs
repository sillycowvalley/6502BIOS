using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// asm with and without pre-built units (Docs/AsmUnits.md): a unit's image beside its source
/// (as Install /usr sends them) is used only when it still matches, and the program asm writes is
/// byte for byte the IDE's build as the board makes it (AssemblerOptions.AsTheBoard), either way.
/// </summary>
public class AsmImageTests
{
    private readonly ITestOutputHelper log;

    public AsmImageTests(ITestOutputHelper log) { this.log = log; }

    private static string Hex(byte[] bytes) => string.Join(" ", bytes.Select(b => b.ToString("X2")));

    /// <summary>The IDE's build of a program, as the board's asm makes it, on the card, reading the card's files.</summary>
    internal static byte[] BoardOnCard(BiosMachine m, string path) => BuildOnCard(m, path).Image;

    /// <summary>As <see cref="BoardOnCard"/>, the whole result: the image, the lines, the methods and the sources.</summary>
    internal static AssemblyResult BuildOnCard(BiosMachine m, string path)
    {
        var files = m.Disk.AllFiles().ToDictionary(f => f.Path.ToLowerInvariant(), f => f.Path);
        string? Read(string p)
        {
            // as asm does, a unit its path does not lead to is looked for in /usr/include's folders
            string key = p.Replace('\\', '/').ToLowerInvariant();
            string leaf = key[(key.LastIndexOf('/') + 1)..];
            string? found = files.GetValueOrDefault(key)
                ?? files.Where(f => f.Key.StartsWith("/usr/include/", StringComparison.Ordinal) && f.Key.EndsWith("/" + leaf, StringComparison.Ordinal))
                    .Select(f => f.Value).FirstOrDefault();
            // (a name over 15 characters is on the card without its .asm: biosinterface)
            if (found == null && leaf.EndsWith(".asm", StringComparison.Ordinal) && leaf.Length > 15) return Read(key[..^4]);
            return found == null ? null : Encoding.ASCII.GetString(m.Disk.Read(found[1..]));
        }
        var result = Assembler.Assemble(path, new AssemblerOptions { ReadFile = Read, AsTheBoard = true });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result;
    }

    [Theory]
    [InlineData("sieve.c", false)]
    [InlineData("sieve.c", true)]
    [InlineData("mandel.c", false)]
    [InlineData("mandel.c", true)]
    [InlineData("Fibo.c", false)]
    [InlineData("Fibo.c", true)]
    [InlineData("fmandel.c", false)]
    [InlineData("fmandel.c", true)]
    [InlineData("snake.c", false)]
    [InlineData("snake.c", true)]
    [InlineData("pong.c", false)]
    [InlineData("pong.c", true)]
    [InlineData("features.c", false)]
    [InlineData("features.c", true)]
    public void CSamples(string sample, bool images)
    {
        string file = sample == "features.c"
            ? TestPaths.Repo(Path.Combine("tests", "TestData", "C", sample))
            : TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample));
        string name = Path.GetFileNameWithoutExtension(sample).ToLowerInvariant();
        var m = CcTests.Card(file, null, images);
        long start = m.Cycles;
        string text = CcTests.Compile(m, name);
        log.WriteLine(text);
        log.WriteLine($"cc and asm: {m.Cycles - start:N0} cycles");
        Assert.Contains(name + ": ", text);
        Assert.Equal(Hex(BoardOnCard(m, $"/c/{name}.asm")), Hex(m.Disk.Read("c/" + name)));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void MandOled(bool images)
    {
        var m = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "Asm", "Samples", "MandOled.asm")), null, images);
        string text = m.Command("asm mandoled.asm", 14_000_000L * 60).Replace("\r", "");
        log.WriteLine(text);
        Assert.Contains("mandoled: ", text);
        Assert.Equal(Hex(BoardOnCard(m, "/c/mandoled.asm")), Hex(m.Disk.Read("c/mandoled")));
    }

    private const string Program = "program T\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n";

    /// <summary>
    /// A card with the program in /t, the unit in /usr/include/t and its image (built from
    /// <paramref name="imageOf"/>) in /usr/lib/t, listed; or the unit and its image beside it in
    /// <paramref name="folder"/>, not listed.
    /// </summary>
    private static BiosMachine Card(string program, string unit, string imageOf, string folder = "usr/include/t")
    {
        byte[]? image = UnitImage.Build("/v/u.asm", Encoding.ASCII.GetBytes(imageOf), Array.Empty<string>(), out string? why);
        Assert.True(image != null, why);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        foreach (string f in new[] { "t", "usr", "usr/include", "usr/include/t", "usr/lib", "usr/lib/t" }) m.Disk.MakeFolder(f);
        m.Disk.Write("t/main.asm", Encoding.ASCII.GetBytes(program), false);
        m.Disk.Write(folder + "/u.asm", Encoding.ASCII.GetBytes(unit), false);
        if (UnitImage.ImagePath("/" + folder + "/u.asm") is { } imagePath)     // as Install /usr sends and lists its images
        {
            m.Disk.Write(imagePath[1..], image!, false);
            m.Disk.Write(UnitImage.IndexPath[1..], UnitImage.Index(new[] { "/" + folder + "/u.asm" }), false);
        }
        else
            m.Disk.Write(folder + "/u.u", image!, false);
        m.Boot();
        return m;
    }

    private static byte[] BoardBuild(string program, string unit)
    {
        var files = new Dictionary<string, string> { ["/v/main.asm"] = program, ["/v/u.asm"] = unit, ["/usr/include/t/u.asm"] = unit };
        var result = Assembler.Assemble("/v/main.asm", new AssemblerOptions { ReadFile = p => files.GetValueOrDefault(p), AsTheBoard = true });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result.Image;
    }

    private static byte[]? Assemble(BiosMachine m)
    {
        string text = m.Command("asm /t/main.asm /out", 4_000_000_000).Replace("\r", "");
        Assert.Contains("out: ", text);
        return m.Disk.Read("out");
    }

    private const string UsesU = "uses \"/usr/include/t/u\"\n";

    private const string Unit = "unit U\n{\nconst byte K = 7;\nFoo() { INX Bar(); }\nBar() { LDA # K }\n}\n";

    [Fact]
    public void UsesAnImageThatMatches()
    {
        // K = 131 and K = 212 have the same size and sums (+1, -2, +1 on three bytes in a row):
        // the image of the one beside the source of the other is taken, and its K shows
        string program = Program + UsesU + "Hopper()\n{\nU.Foo();\n}\n}\n";
        string built = Unit.Replace("K = 7", "K = 131"), beside = Unit.Replace("K = 7", "K = 212");
        Assert.Equal(UnitImage.Checksum(Encoding.ASCII.GetBytes(built)), UnitImage.Checksum(Encoding.ASCII.GetBytes(beside)));
        var m = Card(program, beside, built);
        Assert.Equal(Hex(BoardBuild(program, built)), Hex(Assemble(m)!));
    }

    [Fact]
    public void AStaleImageIsLeftAlone()
    {
        // the source changed after its image was built: asm reads the source
        string program = Program + UsesU + "Hopper()\n{\nU.Foo();\n}\n}\n";
        string changed = Unit.Replace("K = 7", "K = 9");
        var m = Card(program, changed, Unit);
        Assert.Equal(Hex(BoardBuild(program, changed)), Hex(Assemble(m)!));
    }

    [Fact]
    public void AnImageForOtherDefinesIsLeftAlone()
    {
        // the unit tests FAST; its image was built without it, the program defines it
        string unit = "unit U\n{\n#ifdef FAST\nFoo() { INY }\n#else\nFoo() { INX INX }\n#endif\n}\n";
        string program = Program + "#define FAST\nuses \"u\"\nHopper()\n{\nU.Foo();\n}\n}\n";
        var m = Card(program, unit, unit);
        Assert.Equal(Hex(BoardBuild(program, unit)), Hex(Assemble(m)!));
        // and without FAST, the image is right
        string without = program.Replace("#define FAST\n", "");
        var n = Card(without, unit, unit);
        Assert.Equal(Hex(BoardBuild(without, unit)), Hex(Assemble(n)!));
    }

    [Fact]
    public void OnlyImagesInUsrIncludeAreUsed()
    {
        // the unit beside the program, with an image of a source with the same size and sums but
        // not in /usr/lib/images: asm does not look for it, and reads the source
        string program = Program + "uses \"u\"\nHopper()\n{\nU.Foo();\n}\n}\n";
        string built = Unit.Replace("K = 7", "K = 131"), beside = Unit.Replace("K = 7", "K = 212");
        var m = Card(program, beside, built, "t");
        Assert.Equal(Hex(BoardBuild(program, beside)), Hex(Assemble(m)!));
    }
}
