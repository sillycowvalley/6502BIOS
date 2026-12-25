using Hopper6502.Asm;

namespace Hopper6502.IdeTests;

/// <summary>The programs for the board are built again only when something they are made from has changed (BuiltPrograms).</summary>
public class BuiltProgramsTests
{
    private const string Main = "program Main\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\nuses \"Lib\"\n    Hopper()\n    {\n        Lib.Go();\n        Lib.Go();\n    }\n}\n";
    private const string Lib = "unit Lib\n{\n    Go()\n    {\n        LDA #1\n        STA 0x60\n        STA 0x61\n        STA 0x62\n    }\n}\n";

    /// <summary>A root of its own, with a program and its unit in it, given from memory.</summary>
    private static (string Root, string Source, Dictionary<string, string> Files) Program()
    {
        string root = Path.Combine(Path.GetTempPath(), "built" + Guid.NewGuid().ToString("N"));
        string source = Path.Combine(root, "Main.asm");
        return (root, source, new() { [source] = Main, [Path.Combine(root, "Lib.asm")] = Lib });
    }

    [Fact]
    public void AProgramIsBuiltAgainWhenItsUnitChanges()
    {
        var (root, source, files) = Program();
        string? Read(string p) => files.GetValueOrDefault(Path.GetFullPath(p));
        var first = BuiltPrograms.Build(source, Read);
        Assert.True(first.Success, string.Join("\n", first.Messages));
        Assert.Same(first, BuiltPrograms.Build(source, Read));
        string lib = Path.Combine(root, "Lib.asm");
        files[lib] = Lib.Replace("\n", "\r\n");
        Assert.Same(first, BuiltPrograms.Build(source, Read));
        files[lib] = Lib.Replace("#1", "#2");
        var second = BuiltPrograms.Build(source, Read);
        Assert.NotEqual(first.Image, second.Image);
        files[lib] = "unit Lib\n{\n";
        Assert.False(BuiltPrograms.Build(source, Read).Success);
        files[lib] = Lib.Replace("#1", "#2");
        Assert.Equal(second.Image, BuiltPrograms.Build(source, Read).Image);
    }

    [Fact]
    public void SavedBuildsServeAnotherRootUntilAFileChanges()
    {
        var (root, source, files) = Program();
        byte[] saved = BuiltPrograms.Save(root, new[] { (source, (string[]?)null) }, p => files.GetValueOrDefault(Path.GetFullPath(p)))!;
        var built = BuiltPrograms.Build(source, p => files.GetValueOrDefault(Path.GetFullPath(p)));

        string other = root + "b";
        var there = files.ToDictionary(f => f.Key.Replace(root, other), f => f.Value);
        string? Read(string p) => there.GetValueOrDefault(Path.GetFullPath(p));
        BuiltPrograms.Load(saved, other);
        var loaded = BuiltPrograms.Build(Path.Combine(other, "Main.asm"), Read);
        Assert.Empty(loaded.Methods);                               // it was not built here
        Assert.True(loaded.Success && loaded.IsApplet);
        Assert.Equal(built.Image, loaded.Image);
        Assert.Equal(built.ToIntelHex(), loaded.ToIntelHex());
        there[Path.Combine(other, "Lib.asm")] = Lib.Replace("#1", "#2");
        Assert.NotEmpty(BuiltPrograms.Build(Path.Combine(other, "Main.asm"), Read).Methods);
    }

    /// <summary>The BIOS keeps what the debugger needs, and each clock's build is its own.</summary>
    [Fact]
    public void ASavedRomCanBeDebugged()
    {
        string root = Path.GetDirectoryName(Path.GetDirectoryName(TestPaths.Bios))!;
        string other = Path.Combine(Path.GetTempPath(), "built" + Guid.NewGuid().ToString("N"));
        string[] ten = AssemblerOptions.HopperSbcV2DefinesFor(10_000_000);
        byte[] saved = BuiltPrograms.Save(root, new[] { (TestPaths.Bios, (string[]?)null), (TestPaths.Bios, ten) }, HostFiles.TryReadText)!;
        BuiltPrograms.Load(saved, other);
        foreach (string[]? defines in new[] { null, ten })
        {
            var built = BuiltPrograms.Build(TestPaths.Bios, HostFiles.TryReadText, defines);
            var loaded = BuiltPrograms.Build(Path.Combine(other, "BIOS", "BIOS.asm"), p => HostFiles.TryReadText(Path.Combine(root, Path.GetRelativePath(other, p))), defines);
            Assert.Empty(loaded.Sources);                           // it was not built here
            Assert.Equal(built.Image, loaded.Image);
            string There(string path) => Path.Combine(other, Path.GetRelativePath(root, path));
            Assert.Equal(built.Files.Select(There), loaded.Files);
            Assert.Equal(built.Lines.Select(l => l with { Path = There(l.Path) }), loaded.Lines);
            Assert.Equal(built.Methods.Select(m => m with { Path = There(m.Path), CallPath = m.CallPath == null ? null : There(m.CallPath) }), loaded.Methods);
            Assert.Equal(built.Data.Select(d => d with { Path = There(d.Path) }), loaded.Data);
            Assert.Equal(built.Symbols, loaded.Symbols);
            Assert.Equal(built.Constants, loaded.Constants);
            Assert.Equal(built.ConstantTypes, loaded.ConstantTypes);
        }
    }

    /// <summary>What the IDE in the browser carries: pas's overlays too, with the programs as they are built here.</summary>
    [Fact]
    public void SavedBuildsKeepOverlays()
    {
        string root = Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(RomImage.FindApplet("Pascal/pas.asm"))!)!)!;
        string source = RomImage.FindApplet("Pascal/pas.asm")!;
        string other = Path.Combine(Path.GetTempPath(), "built" + Guid.NewGuid().ToString("N"));
        byte[] saved = BuiltPrograms.Save(root, new[] { (source, (string[]?)null) }, HostFiles.TryReadText)!;
        var built = BuiltPrograms.Build(source, HostFiles.TryReadText);
        BuiltPrograms.Load(saved, other);
        var loaded = BuiltPrograms.Build(Path.Combine(other, "Applets", "Pascal", "pas.asm"), p => HostFiles.TryReadText(Path.Combine(root, Path.GetRelativePath(other, p))));
        Assert.Empty(loaded.Methods);
        Assert.Equal(built.Image, loaded.Image);
        Assert.Equal(4, loaded.Overlays.Count);
        Assert.Equal(built.Overlays.Select(o => Convert.ToHexString(o.Image)), loaded.Overlays.Select(o => Convert.ToHexString(o.Image)));
    }
}
