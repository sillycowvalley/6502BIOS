namespace Hopper6502.Asm.Tests;

/// <summary>
/// Every 65C02 instruction in every addressing mode, checked against Data/Encodings.txt
/// (made with an independent assembler, see the file's header).
/// </summary>
public class EncodingTests
{
    /// <summary>One line of Encodings.txt.</summary>
    public sealed record Encoding(string Cpu, string Source, string Bytes, int Line)
    {
        public bool IsValid => Bytes != "error";
    }

    public static List<Encoding> Load()
    {
        string path = Path.Combine(TestPaths.Root, "tests", "Hopper6502.Asm.Tests", "Data", "Encodings.txt");
        var list = new List<Encoding>();
        string[] lines = File.ReadAllLines(path);
        for (int i = 0; i < lines.Length; i++)
        {
            string line = lines[i];
            if (line.Length == 0 || line.StartsWith('#')) continue;
            string[] parts = line.Split('|');
            list.Add(new Encoding(parts[0].Trim(), parts[1].Trim(), parts[2].Trim(), i + 1));
        }
        return list;
    }

    private static string? Define(string cpu) => cpu switch
    {
        "6502" => null,
        "65C02" => "CPU_65C02",
        _ => "CPU_65C02S",
    };

    private static string Lower(string cpu) => cpu == "65C02S" ? "65C02" : "6502";

    [Fact]
    public void TableCoversEveryMnemonic()
    {
        var table = Load();
        var named = table.Where(e => e.IsValid).Select(e => e.Source.Split(' ')[0]).ToHashSet();
        Assert.Equal(98, named.Count);
        Assert.Subset(named, Opcodes.AllMnemonics.ToHashSet());
        Assert.Subset(Opcodes.AllMnemonics.ToHashSet(), named);
    }

    [Fact]
    public void EveryInstructionEncodesLikeTheReference()
    {
        var failures = new List<string>();
        foreach (var e in Load().Where(e => e.IsValid))
        {
            var result = Source.Applet(e.Source, "CPU_65C02S", modifiers: "noopt");
            if (!result.Success)
            {
                failures.Add($"line {e.Line}: {e.Source}: {string.Join("; ", result.Messages)}");
                continue;
            }
            string actual = Source.Hex(result.Image[..^1]);
            if (actual != e.Bytes) failures.Add($"line {e.Line}: {e.Source}: expected {e.Bytes}, got {actual}");
        }
        Assert.True(failures.Count == 0, string.Join("\n", failures));
    }

    [Fact]
    public void CombinationsThatDoNotExistAreErrors()
    {
        var failures = new List<string>();
        foreach (var e in Load().Where(e => !e.IsValid))
        {
            var result = Source.Applet(e.Source, "CPU_65C02S", modifiers: "noopt");
            if (result.Success) failures.Add($"line {e.Line}: {e.Source}: assembled to {Source.Hex(result.Image[..^1])}");
        }
        Assert.True(failures.Count == 0, string.Join("\n", failures));
    }

    [Fact]
    public void EachInstructionNeedsItsCpu()
    {
        var failures = new List<string>();
        foreach (var e in Load().Where(e => e.IsValid))
        {
            var own = Source.Applet(e.Source, Define(e.Cpu), modifiers: "noopt");
            if (!own.Success || Source.Hex(own.Image[..^1]) != e.Bytes)
                failures.Add($"line {e.Line}: {e.Source} should assemble for the {e.Cpu}");
            if (e.Cpu == "6502") continue;
            var lower = Source.Applet(e.Source, Define(Lower(e.Cpu)), modifiers: "noopt");
            if (lower.Success)
                failures.Add($"line {e.Line}: {e.Source} should be rejected for the {Lower(e.Cpu)}, got {Source.Hex(lower.Image[..^1])}");
        }
        Assert.True(failures.Count == 0, string.Join("\n", failures));
    }

    [Fact]
    public void CpuErrorNamesTheMissingDefine()
    {
        var errors = Source.Errors(Source.Applet("PHX", null));
        Assert.Contains("PHX is not available on the 6502", errors[0].Text);
        errors = Source.Errors(Source.Applet("SMB3 0x12", "CPU_65C02"));
        Assert.Contains("65C02", errors[0].Text);
    }

    [Fact]
    public void CpuDefinesChooseTheInstructionSet()
    {
        Assert.Equal(CpuKind.Nmos6502, Source.Applet("NOP", null).Cpu);
        Assert.Equal(CpuKind.Cmos65C02, Source.Applet("NOP", "CPU_65C02").Cpu);
        Assert.Equal(CpuKind.Wdc65C02S, Source.Applet("NOP", "CPU_65C02S").Cpu);
        // as in Hopper's 65asm, CPU_65C02 wins when both are defined
        Assert.Equal(CpuKind.Cmos65C02, Source.Applet("NOP", "CPU_65C02S", "#define CPU_65C02").Cpu);
    }

    [Theory]
    [InlineData("LDA Low", "A5 80")]               // a byte constant below 0x100: zero page
    [InlineData("LDA High", "AD 00 02")]           // above: absolute
    [InlineData("LDA Low16", "A5 80")]             // a uint constant below 0x100 is still zero page
    [InlineData("LDA Low, X", "B5 80")]
    [InlineData("LDA Low, Y", "B9 80 00")]         // LDA has no zp,Y: absolute,Y
    [InlineData("LDX Low, Y", "B6 80")]
    [InlineData("STX Low, Y", "96 80")]
    [InlineData("LDA High, X", "BD 00 02")]
    [InlineData("STZ Low", "64 80")]
    [InlineData("STZ High", "9C 00 02")]
    [InlineData("JMP Low", "4C 80 00")]            // JMP has only absolute
    [InlineData("LDA Low + 0x7F", "A5 FF")]
    [InlineData("LDA Low + 0x80", "AD 00 01")]
    [InlineData("LDA Data", "AD 04 0B")]           // data addresses are absolute (applets load at 0x0B00)
    [InlineData("LDA Data, X", "BD 04 0B")]
    public void ZeroPageOrAbsolute(string line, string bytes)
    {
        const string declarations = "const byte Low = 0x80; const uint High = 0x0200; const uint Low16 = 0x0080; const byte[] Data = { 1, 2 };";
        byte[] image = Source.Bytes(Source.Applet(line, declarations: declarations, modifiers: "noopt"));
        Assert.Equal(bytes, Source.Hex(image[..((bytes.Length + 1) / 3)]));
    }

    [Theory]
    [InlineData("STX High, Y", "needs a zero page address")]
    [InlineData("LDA [High], Y", "is not a zero page address")]
    [InlineData("LDA [Data]", "zero page address must be a constant")]
    [InlineData("LDA #0x100", "not a byte")]
    [InlineData("LDA 0x10000", "out of range")]
    public void AddressErrors(string line, string message)
    {
        const string declarations = "const uint High = 0x0200; const byte[] Data = { 1, 2 };";
        var errors = Source.Errors(Source.Applet(line, declarations: declarations));
        Assert.Contains(message, errors[0].Text);
    }
}
