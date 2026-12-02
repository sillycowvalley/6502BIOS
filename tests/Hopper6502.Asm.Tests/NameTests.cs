namespace Hopper6502.Asm.Tests;

/// <summary>Units, name lookup, file lookup and where errors are reported.</summary>
public class NameTests
{
    private static AssemblyResult TwoUnits(string body, string a, string b) =>
        Source.Assemble(
            "program P\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\nuses \"A\"\nuses \"B\"\nHopper()\n{\n" + body + "\n}\n}",
            ("A", "unit A\n{\n" + a + "\n}"), ("B", "unit B\n{\n" + b + "\n}"));

    [Fact]
    public void QualifiedAndUnqualifiedNames()
    {
        var result = TwoUnits("LDA #A.One LDA #Two LDA #B.Color.Red LDA #Color.Red", "const byte One = 1;", "const byte Two = 2; enum Color { Red = 3 }");
        Assert.Equal("A9 01 A9 02 A9 03 A9 03 60", Source.Hex(Source.Bytes(result)));
    }

    [Fact]
    public void AUnitsOwnNameComesFirst()
    {
        // inside A, 'Size' is A.Size even though B has one too
        var result = TwoUnits("A.Get();", "const byte Size = 1; Get() { LDA #Size LDX #Size LDY #Size }", "const byte Size = 2;");
        Assert.Equal("4C 03 0B A9 01 A2 01 A0 01 60", Source.Hex(Source.Bytes(result)));
    }

    [Fact]
    public void AmbiguousNamesAreErrors()
    {
        var error = Source.FirstError(TwoUnits("LDA #Size", "const byte Size = 1;", "const byte Size = 2;"));
        Assert.Contains("'Size' is ambiguous", error.Text);
        Assert.Contains("A.Size", error.Text);
        Assert.Contains("B.Size", error.Text);
    }

    [Fact]
    public void TheSameValueInTwoUnitsIsNotAmbiguous()
    {
        var result = TwoUnits("LDA #Size", "const byte Size = 2;", "const byte Size = 1 + 1;");
        Assert.Equal("A9 02 60", Source.Hex(Source.Bytes(result)));
    }

    [Fact]
    public void AmbiguousMethodsAreErrors()
    {
        var error = Source.FirstError(TwoUnits("Go();", "Go() { INX }", "Go() { INY }"));
        Assert.Equal("'Go' is ambiguous (A.Go(), B.Go()): qualify it with its unit", error.Text);
        string image = Source.Hex(Source.Bytes(TwoUnits("A.Go(); B.Go();", "Go() { INX INX INX INX }", "Go() { INY INY INY INY }")));
        Assert.StartsWith("20 06 0B 4C 0B 0B", image);
    }

    [Fact]
    public void UnitDeclaredTwice()
    {
        var result = Source.Assemble("program P\n{\nuses \"A\"\nuses \"B\"\nHopper() { NOP }\n}", ("A", "unit A { }"), ("B", "unit A { }"));
        Assert.Contains("declared twice", Source.FirstError(result).Text);
    }

    [Fact]
    public void ErrorsPointAtTheFileLineAndColumn()
    {
        var result = Source.Assemble(
            "program P\n{\nuses \"Lib\"\nHopper() { Lib.Go(); }\n}",
            ("Lib", "unit Lib\n{\n    Go()\n    {\n        LDA #Missing\n    }\n}"));
        var error = Source.FirstError(result);
        Assert.Equal(Source.PathOf("Lib.asm"), error.Path);
        Assert.Equal(5, error.Line);
        Assert.Equal(14, error.Column);
        Assert.Equal("Lib.asm(5,14): error: unknown name 'Missing'", error.ToString());
    }

    [Fact]
    public void ErrorsInSeveralMethodsAreAllReported()
    {
        var result = Source.Applet("one(); two();", declarations: "one() { LDA #Nope1 } two() { LDA #Nope2 }");
        var errors = Source.Errors(result);
        Assert.Contains(errors, e => e.Text.Contains("Nope1"));
        Assert.Contains(errors, e => e.Text.Contains("Nope2"));
    }

    [Fact]
    public void MissingUnit()
    {
        var error = Source.FirstError(Source.Assemble("program P\n{\nuses \"Nowhere\"\nHopper() { NOP }\n}"));
        Assert.Contains("unit not found: \"Nowhere\"", error.Text);
        Assert.Equal(3, error.Line);
    }

    [Fact]
    public void UsesPathsIgnoreLetterCase()
    {
        // the sources were written on Windows: uses "system/print" finds System/Print.asm
        string folder = Path.Combine(Path.GetTempPath(), "Hopper6502.Asm.Tests.Case." + Guid.NewGuid().ToString("N"));
        try
        {
            Directory.CreateDirectory(Path.Combine(folder, "System"));
            File.WriteAllText(Path.Combine(folder, "System", "Print.asm"), "unit Print { Go() { INX INX INX INX } }");
            File.WriteAllText(Path.Combine(folder, "Main.asm"),
                "program P\n{\n#define HOPPER_BIOS_APPLET\nuses \"system/PRINT\"\nHopper() { Print.Go(); NOP }\n}");
            var result = Assembler.Assemble(Path.Combine(folder, "Main.asm"));
            Assert.True(result.Success, string.Join("\n", result.Messages));
            Assert.Contains(result.Files, f => f.EndsWith("Print.asm"));
        }
        finally
        {
            Directory.Delete(folder, true);
        }
    }

    [Fact]
    public void AUnitUsedTwiceIsReadOnce()
    {
        var result = Source.Assemble(
            "program P\n{\n#define HOPPER_BIOS_APPLET\nuses \"A\"\nuses \"B\"\nHopper() { NOP }\n}",
            ("A", "unit A\n{\nuses \"B\"\n}"), ("B", "unit B { }"));
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal(3, result.Files.Count);
    }
}
