namespace Hopper6502.Asm.Tests;

/// <summary>Banked units (<c>unit Name bank</c>): code and data at 0xC000-0xDFFF, the rest at the ROM origin.</summary>
public class BankTests
{
    private const string Program =
        "program P\n{\n#define CPU_65C02S\n#define ROM_8K\nuses \"Disk\"\n" +
        "Hopper()\n{\n LDX #0\n enter();\n}\n" +
        "enter()\n{\n JMP [Disk.Entries, X]\n}\n}\n";

    private const string Disk =
        "unit Disk bank\n{\n const uint[] Entries = { Disk.Work };\n" +
        " const string Name = \"DISK\";\n" +
        " Work()\n {\n LDA #(Name % 256)\n }\n}\n";

    [Fact]
    public void BankedCodeAndDataGoToTheWindow()
    {
        var result = Source.Assemble(Program, ("Disk", Disk));
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal(0xC000, result.Origin);
        Assert.Equal(0xE000, result.FixedOrigin);
        Assert.InRange(result.Symbols["Disk.Work"], 0xC000, 0xDFFF);
        Assert.InRange(result.Symbols["Disk.Entries"], 0xC000, 0xDFFF);
        Assert.InRange(result.Symbols["Disk.Name"], 0xC000, 0xDFFF);
        Assert.Equal(0xE000, result.Symbols["P.Hopper"]);
        Assert.True(result.BankEnd > 0xC000);
        Assert.Equal(0x4000, result.Image.Length);
        string hex = result.ToIntelHex();
        Assert.StartsWith(":", hex);
        Assert.DoesNotContain(":10D000", hex);       // the gap between the bank and 0xE000 is not sent
    }

    [Fact]
    public void FixedCodeMayNotCallBankedCode()
    {
        string program = Program.Replace(" LDX #0\n enter();", " Disk.Work();");
        var result = Source.Assemble(program, ("Disk", Disk));
        Assert.False(result.Success);
        Assert.Contains("banked", Source.FirstError(result).Text);
    }

    [Fact]
    public void BankedCodeMayCallFixedCode()
    {
        string disk = Disk.Replace("LDA #(Name % 256)", "LDA #(Name % 256)\n Helper.Fixed();").Replace("unit Disk bank\n{", "unit Disk bank\n{\nuses \"Helper\"");
        var result = Source.Assemble(Program, ("Disk", disk), ("Helper", "unit Helper\n{\n Fixed()\n {\n NOP\n }\n}\n"));
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.True(result.Symbols["Helper.Fixed"] >= 0xE000);
    }

    [Fact]
    public void AProgramCannotBeBanked()
    {
        var result = Source.Assemble("program P bank\n{\nHopper()\n{\n}\n}\n");
        Assert.Contains("only a unit can be banked", Source.FirstError(result).Text);
    }
}
