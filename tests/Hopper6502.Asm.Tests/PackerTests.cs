namespace Hopper6502.Asm.Tests;

/// <summary>What <c>SMALLCODE</c> does to a program's code: the same instructions, packed as one piece.</summary>
public class PackerTests
{
    private const string Small = "#define SMALLCODE\n";

    private static string Pack(string body, string declarations) => Source.ImageHex(body, declarations: Small + declarations);

    [Fact]
    public void CodeThatEndsTheSameWayIsKeptOnce()
    {
        const string methods = """
            const byte zp = 0x60;
            one() { LDA #1 STA zp LDX #5 JSR last STA 0x3000 STA 0x3001 }
            two() { LDA #2 STA zp LDX #6 JSR last STA 0x3000 STA 0x3001 }
            last() { INX STX 0x3002 STX 0x3003 INX STX 0x3004 }
            """;
        const string body = "one(); two(); one(); two(); last();";
        string plain = Source.ImageHex(body, declarations: methods);
        string packed = Pack(body, methods);
        Assert.Equal(2, Count(plain, "8D 00 30 8D 01 30 60"));
        Assert.Equal(1, Count(packed, "8D 00 30 8D 01 30 60"));
        Assert.True(packed.Length < plain.Length);
    }

    [Fact]
    public void LoadsBeforeTheSameJumpSkipEachOther()
    {
        // each: LDA #n; JMP report. One jump does for them all, with a BIT (2C) over each load but the last
        const string methods = """
            first() { LDA #1 report(); }
            second() { LDA #2 report(); }
            third() { LDA #3 report(); }
            report() { LDX #0 STX 0x3001 STA 0x3000 STX 0x3002 INC A STA 0x3003 }
            """;
        string packed = Pack("first(); second(); third(); first(); second(); third(); report();", methods);
        Assert.Matches("A9 0. 2C A9 0. 2C A9 0. A2 00 8E 01 30", packed);
    }

    [Fact]
    public void NoSkipWhereTheFlagsMatter()
    {
        // BIT changes Z, which report looks at
        const string methods = """
            first() { LDA #1 report(); }
            second() { LDA #2 report(); }
            third() { LDA #0 report(); }
            report() { if (Z) { INX } STA 0x3000 STX 0x3002 INC A STA 0x3003 }
            """;
        Assert.DoesNotContain("2C A9", Pack("first(); second(); third(); first(); second(); third(); report();", methods));
    }

    [Fact]
    public void ABranchTakesAnyReturn()
    {
        // the return of one() is the return of two() behind it: BEQ goes back to it
        const string methods = """
            one() { LDA 0x3000 if (Z) { return; } STA 0x3001 STA 0x3002 STA 0x3003 STA 0x3004 }
            two() { LDA 0x3010 if (Z) { return; } STA 0x3011 STA 0x3012 STA 0x3013 two(); }
            """;
        string packed = Pack("one(); two(); one(); two(); LDA #1 STA 0x3000", methods);
        Assert.DoesNotContain("60 60", packed);
        Assert.True(Count(packed, " 60") <= 2, packed);
    }

    [Fact]
    public void TheProgramStartsAtItsFirstByte()
    {
        // all of Hopper() is also the end of one(), but it cannot go there
        const string methods = """
            one() { DEX two(); STX 0x3000 STX 0x3001 }
            two() { if (Z) { one(); INX one(); } INY STY 0x3002 }
            """;
        var result = Source.Applet("two(); STX 0x3000 STX 0x3001", declarations: Small + methods);
        byte[] image = Source.Bytes(result);
        Assert.Equal(0x20, image[0]);           // JSR two
        Assert.Equal(result.Origin, result.Symbols["Test.Hopper"]);
    }

    [Fact]
    public void AProgramAlwaysBuildsToTheSameBytes()
    {
        string methods = string.Concat(Enumerable.Range(0, 40).Select(i =>
            $"m{i}() {{ LDA 0x30{i:X2} if (Z) {{ LDX #{i} m{(i * 7 + 3) % 40}(); }} else {{ STA 0x31{i:X2} m{(i * 11 + 5) % 40}(); }} }}\n"));
        string body = string.Concat(Enumerable.Range(0, 40).Select(i => $"m{i}(); m{i}(); "));
        string once = Pack(body, methods);
        Assert.Equal(once, Pack(body, methods));
        Assert.True(once.Length < Source.ImageHex(body, declarations: methods).Length);
    }

    [Fact]
    public void AMethodWrittenNooptStaysAsItIs()
    {
        const string methods = """
            one() noopt { LDA #1 STA 0x3000 RTS NOP }
            two() { LDA #1 STA 0x3000 two2(); }
            two2() { STA 0x3001 STA 0x3002 STA 0x3003 }
            """;
        Assert.Contains("A9 01 8D 00 30 60 EA", Pack("one(); two(); one(); two(); two2(); two2();", methods));
    }

    [Fact]
    public void WithoutTheSymbolNothingIsPacked()
    {
        const string methods = """
            one() { LDA #1 STX 0x3001 STX 0x3002 STX 0x3003 }
            two() { LDA #2 STX 0x3001 STX 0x3002 STX 0x3003 }
            """;
        Assert.Equal(2, Count(Source.ImageHex("one(); two(); one(); two(); NOP", declarations: methods), "8E 01 30 8E 02 30 8E 03 30 60"));
    }

    private static int Count(string text, string part)
    {
        int count = 0;
        for (int i = text.IndexOf(part, StringComparison.Ordinal); i >= 0; i = text.IndexOf(part, i + 1, StringComparison.Ordinal)) count++;
        return count;
    }
}
