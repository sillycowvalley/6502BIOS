namespace Hopper6502.IdeTests;

public class DefinitionFinderTests
{
    private static string? Read(string p) => TestPaths.ReadFile(p);

    [Fact]
    public void WordUnderTheCaret()
    {
        Assert.Equal("Print.String", DefinitionFinder.WordAt("        Print.String();", 12));
        Assert.Equal("ZP.STRL", DefinitionFinder.WordAt("STA ZP.STRL", 6));
        Assert.Equal("", DefinitionFinder.WordAt("   ", 1));
        Assert.Equal("System/Print", DefinitionFinder.UsesPathOn("    uses \"System/Print\""));
        Assert.Null(DefinitionFinder.UsesPathOn("    Print.String();"));
    }

    [Fact]
    public void UnitDotMethodOpensTheUnitAtTheMethod()
    {
        var files = DefinitionFinder.Closure(TestPaths.HelloPath, Read);
        Assert.Contains(files, f => f.EndsWith("Print.asm", StringComparison.OrdinalIgnoreCase));
        var found = DefinitionFinder.Find("Print.String", TestPaths.HelloPath, files, Read);
        Assert.NotNull(found);
        Assert.EndsWith("Print.asm", found!.Path, StringComparison.OrdinalIgnoreCase);
        string line = File.ReadAllLines(found.Path)[found.Line - 1];
        Assert.Matches(@"^\s*String\s*\(\s*\)", line);
        Assert.Equal(line.IndexOf("String", StringComparison.Ordinal) + 1, found.Column);
    }

    [Fact]
    public void ConstantsAndEnumMembers()
    {
        var files = DefinitionFinder.Closure(TestPaths.Bios, Read);
        var zp = DefinitionFinder.Find("ZP.ACCL", TestPaths.Bios, files, Read);
        Assert.NotNull(zp);
        Assert.Contains("ACCL", File.ReadAllLines(zp!.Path)[zp.Line - 1]);
        Assert.Contains("const", File.ReadAllLines(zp.Path)[zp.Line - 1]);

        var member = DefinitionFinder.Find("ErrorID.OverwriteWarning", TestPaths.Bios, files, Read);
        Assert.NotNull(member);
        Assert.Matches(@"^\s*OverwriteWarning\s*=", File.ReadAllLines(member!.Path)[member.Line - 1]);
    }

    [Fact]
    public void BareNamesFindTheirMethodInTheCurrentFile()
    {
        var files = DefinitionFinder.Closure(TestPaths.Bios, Read);
        var found = DefinitionFinder.Find("cmdFormat", TestPaths.Bios, files, Read);
        Assert.NotNull(found);
        Assert.Equal(TestPaths.Bios, found!.Path);
        Assert.Matches(@"^\s*cmdFormat\(\)", File.ReadAllLines(TestPaths.Bios)[found.Line - 1]);
        Assert.Null(DefinitionFinder.Find("NoSuchThingAnywhere", TestPaths.Bios, files, Read));
    }
}
