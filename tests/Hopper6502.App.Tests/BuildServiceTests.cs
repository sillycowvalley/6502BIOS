namespace Hopper6502.IdeTests;

public class BuildServiceTests
{
    [Fact]
    public void FindsTheFirstWordPastComments()
    {
        Assert.True(BuildService.IsProgram("// header\n/* block\n comment */\nprogram Blink\n{\n}"));
        Assert.False(BuildService.IsProgram("unit Print\n{\n}"));
        Assert.Equal("Print", BuildService.DeclaredName("// x\nunit Print {"));
        Assert.Equal("IdeHello", BuildService.DeclaredName(TestPaths.HelloSource));
    }

    [Fact]
    public void ChoosesTheProgramToBuild()
    {
        var texts = new Dictionary<string, string>
        {
            ["/p/Main.asm"] = "program Main {}",
            ["/p/Unit.asm"] = "unit Unit {}",
            ["/p/Other.asm"] = "program Other {}",
        };
        string? Text(string p) => texts.TryGetValue(p, out var t) ? t : null;
        var open = texts.Keys.ToList();
        Assert.Equal("/p/Other.asm", BuildService.ChooseProgram("/p/Other.asm", Text, null, "/p/Main.asm", open));
        Assert.Equal("/p/Main.asm", BuildService.ChooseProgram("/p/Unit.asm", Text, "/p/Main.asm", "/p/Other.asm", open));
        Assert.Equal("/p/Other.asm", BuildService.ChooseProgram("/p/Unit.asm", Text, null, "/p/Other.asm", open));
        Assert.Equal("/p/Main.asm", BuildService.ChooseProgram("/p/Unit.asm", Text, null, null, open));
        Assert.Null(BuildService.ChooseProgram("/p/Unit.asm", Text, null, null, new[] { "/p/Unit.asm" }));
    }

    [Fact]
    public void BuildsTheEditorsTextNotTheDisks()
    {
        var result = BuildService.Build(TestPaths.HelloPath, TestPaths.ReadFile);
        Assert.True(result.Success);
        Assert.True(result.IsApplet);

        // an unsaved edit with a mistake: the message points at the file, line and column
        string broken = TestPaths.HelloSource.Replace("STA ZP.STRL", "STA ZP.NOSUCH");
        var failed = BuildService.Build(TestPaths.HelloPath, p => p == TestPaths.HelloPath ? broken : TestPaths.ReadFile(p));
        Assert.False(failed.Success);
        var error = failed.Messages.First(m => !m.IsWarning);
        Assert.Equal(TestPaths.HelloPath, error.Path);
        Assert.Equal(15, error.Line);
        Assert.True(error.Column > 1);
    }

    [Fact]
    public void WritesHexAndBinBesideTheProgram()
    {
        string folder = TestPaths.TempFolder();
        string program = Path.Combine(folder, "Tiny.asm");
        File.WriteAllText(program, "program Tiny\n{\n    #define ROM_8K\n    Hopper()\n    {\n        LDA #1\n    }\n}\n");
        var result = BuildService.Build(program, p => File.Exists(p) ? File.ReadAllText(p) : null);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        var written = BuildService.WriteOutputs(result, program, hex: true, bin: true, lst: true);
        Assert.Equal(new[] { Path.Combine(folder, "Tiny.hex"), Path.Combine(folder, "Tiny.bin"), Path.Combine(folder, "Tiny.lst") }, written);
        Assert.Contains("Tiny.Hopper()", File.ReadAllText(Path.Combine(folder, "Tiny.lst")));
        Assert.Equal(result.ToIntelHex(), File.ReadAllText(Path.Combine(folder, "Tiny.hex")));
        Assert.Equal(result.Image, File.ReadAllBytes(Path.Combine(folder, "Tiny.bin")));
        Assert.Contains("ROM program", BuildService.Summary(result, program));
    }

    [Fact]
    public void AReadOnlyProgramsHexGoesToTheUsersFolder()
    {
        // the browser: a built-in program (Benchmarks/...) is read only; its .hex goes in /Projects
        string builtIn = TestPaths.TempFolder(), mine = TestPaths.TempFolder();
        string program = Path.Combine(builtIn, "Tiny.asm");
        File.WriteAllText(program, "program Tiny\n{\n    #define ROM_8K\n    Hopper()\n    {\n        LDA #1\n    }\n}\n");
        var result = BuildService.Build(program, p => File.Exists(p) ? File.ReadAllText(p) : null);
        var before = HostFiles.Current;
        HostFiles.Current = new ReadOnlyFolderStore(builtIn, mine);
        try
        {
            var written = BuildService.WriteOutputs(result, program, hex: true, bin: false);
            Assert.Equal(new[] { Path.Combine(mine, "Tiny.hex") }, written);
            Assert.False(File.Exists(Path.Combine(builtIn, "Tiny.hex")));
        }
        finally
        {
            HostFiles.Current = before;
        }
    }

    /// <summary>The disk, with one folder read only and another for the outputs of what is in it.</summary>
    private sealed class ReadOnlyFolderStore(string readOnly, string outputs) : IFileStore
    {
        private readonly LocalFileStore disk = new();
        public bool FileExists(string path) => disk.FileExists(path);
        public bool FolderExists(string path) => disk.FolderExists(path);
        public IEnumerable<string> Entries(string folder) => disk.Entries(folder);
        public string ReadText(string path) => disk.ReadText(path);
        public void WriteText(string path, string text) => disk.WriteText(path, text);
        public byte[] ReadBytes(string path) => disk.ReadBytes(path);
        public byte[] ReadBytes(string path, int count) => disk.ReadBytes(path, count);
        public void WriteBytes(string path, byte[] bytes) => disk.WriteBytes(path, bytes);
        public void Delete(string path) => disk.Delete(path);
        public void CreateFolder(string path) => disk.CreateFolder(path);
        public DateTime LastWriteUtc(string path) => disk.LastWriteUtc(path);
        public long Length(string path) => disk.Length(path);
        public bool IsReadOnly(string path) => Path.GetDirectoryName(Path.GetFullPath(path)) == Path.GetFullPath(readOnly);
        public IDisposable? Watch(string path, Action changed) => null;
        public string AppFolder => disk.AppFolder;
        public string SettingsFolder => disk.SettingsFolder;
        public string? ReadOnlyOutputFolder => outputs;
    }

    [Fact]
    public void ListingLinesStartWithTheirAddress()
    {
        Assert.Equal((ushort)0x0B00, BuildService.ListingAddress("0B00  A9 18                    14  LDA #(greeting % 256)"));
        Assert.Null(BuildService.ListingAddress("; IdeHello.Hopper()   IdeHello.asm(12)   19 bytes"));
        Assert.Null(BuildService.ListingAddress(""));
        Assert.Null(BuildService.ListingAddress("WXYZ  nonsense"));
    }

    [Fact]
    public void ResolvesUsesIgnoringCase()
    {
        string from = TestPaths.Bios;
        string? found = BuildService.ResolveUses(from, "../interface/ZEROPAGE");
        Assert.NotNull(found);
        Assert.True(File.Exists(found));
        Assert.Contains("../Interface/ZeroPage", BuildService.UsesOf(File.ReadAllText(from)));
    }
}
