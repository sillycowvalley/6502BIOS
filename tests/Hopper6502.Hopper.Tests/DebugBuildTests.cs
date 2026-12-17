using Hopper6502.Hopper.Compiler;

namespace Hopper6502.Hopper.Tests;

/// <summary>Debug builds (HopperOptions.Debug): a LINE before each source line's code, for hvmd, and the .hsym.</summary>
public class DebugBuildTests
{
    private static readonly string Library = TestPaths.Repo("Applets/Hopper");

    private const string Source = """
        program Probe
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"

            uint g = 7;

            uint Twice(uint n)
            {
                uint t = n + n;
                return t;
            }

            Hopper()
            {
                uint a = Twice(g);
                IO.WriteLn(a.ToString());
            }
        }
        """;

    private static HopperResult Compile(bool debug)
    {
        string path = Path.Combine(Library, "Probe.hs");
        var result = HopperCompiler.Compile(path, new HopperOptions
        {
            Root = Library,
            ReadFile = p => p == path ? Source : File.Exists(p) ? File.ReadAllText(p) : null,
            Debug = debug,
        });
        Assert.True(result.Success, string.Join("\n", result.Messages) + "\n" + result.Hasm);
        return result;
    }

    [Fact]
    public void APlainBuildHasNoLines()
    {
        var plain = Compile(debug: false);
        Assert.DoesNotContain("LINE", plain.Hasm);
        Assert.Equal(0, plain.Program!.Flags & 2);
        Assert.Equal("", plain.Symbols);
    }

    [Fact]
    public void ADebugBuildStartsEachLineWithLine()
    {
        var debug = Compile(debug: true);
        var symbols = HopperSymbols.Parse(debug.Symbols);
        Assert.Equal(2, debug.Program!.Flags & 2);
        Assert.Equal(0, debug.Program.Flags & 1);                      // LINE is not float: hvmd runs it either way
        Assert.EndsWith("Probe.hs", symbols.Files[0]);
        // Hopper()'s statements and Twice's, each a LINE; not the methods' own lines (ENTER), nor g's initialiser
        var lines = symbols.Lines.Values.Select(w => symbols.Place(w)!.Value).Where(p => p.File.EndsWith("Probe.hs")).Select(p => p.Line).ToList();
        Assert.Equal(new[] { 10, 11, 16, 17 }, lines.Order());
        // each LINE is in the image where the .hsym says, with its operand
        foreach (var (offset, word) in symbols.Lines)
        {
            Assert.Equal((byte)OpCode.EXT, debug.Program.Image[offset]);
            Assert.Equal((byte)((ushort)OpCode.LINE & 0xFF), debug.Program.Image[offset + 1]);
            Assert.Equal(word, debug.Program.Image[offset + 2] | debug.Program.Image[offset + 3] << 8);
        }
        Assert.Equal("Probe.Twice", symbols.MethodAt(symbols.Lines.First(l => l.Value == symbols.Word(symbols.Files[0], 10)).Key));
        Assert.Equal("Hopper", symbols.MethodAt(symbols.Lines.First(l => l.Value == symbols.Word(symbols.Files[0], 16)).Key));
        // n is Twice's parameter (live all through it), t its local from line 10 up to the brace on 12
        Assert.Contains(symbols.Variables, v => v.Method == "Probe.Twice" && v.Name == "n" && v.From == 0 && v.Type == "uint");
        Assert.Contains(symbols.Variables, v => v.Method == "Probe.Twice" && v.Name == "t" && v.From == 10 && v.To == 12);
        Assert.Equal(new[] { "n" }, symbols.LiveAt("Probe.Twice", 9).Select(v => v.Name));
        Assert.Equal(new[] { "n", "t" }, symbols.LiveAt("Probe.Twice", 11).Select(v => v.Name));
        Assert.Contains(symbols.Globals, g => g.Name.EndsWith("g") && g.Type == "uint" && g.Offset == 0);
    }

    [Fact]
    public void ADebugBuildRunsTheSameCodeWithLinesBetween()
    {
        string Without(string hasm) => string.Join("\n", hasm.Split('\n')
            .Where(l => !l.TrimStart().StartsWith("LINE", StringComparison.Ordinal))
            .Select(l => l.Split(';')[0].TrimEnd()));
        Assert.Equal(Without(Compile(debug: false).Hasm), Without(Compile(debug: true).Hasm));
    }
}
