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
        Assert.Equal(2, Count(packed, "2C A9 0"));
    }

    [Fact]
    public void NoSkipWhereTheFlagsMatter()
    {
        // BIT changes Z, which report keeps
        const string methods = """
            first() { LDA #1 report(); }
            second() { LDA #2 report(); }
            third() { LDA #0 report(); }
            report() { PHP STA 0x3000 PLA STA 0x3002 INC A STA 0x3003 }
            """;
        Assert.DoesNotContain("2C A9", Pack("first(); second(); third(); first(); second(); third(); report();", methods));
    }

    [Fact]
    public void ABranchTakesAnyReturn()
    {
        // the return of one() is another method's, behind it: BEQ goes back to it
        const string methods = """
            one() { LDA 0x3000 if (Z) { return; } STA 0x3001 STA 0x3002 STA 0x3003 STA 0x3004 }
            two() { LDA 0x3010 if (Z) { return; } STA 0x3011 STA 0x3012 STA 0x3013 two(); }
            """;
        string packed = Pack("one(); two(); one(); two(); LDA #1 STA 0x3000", methods);
        Assert.DoesNotContain("60 60", packed);
        Assert.Matches("AD 00 30 F0 [89A-F]. 8D 01 30", packed);
    }

    [Fact]
    public void AnAreaReservedAtTheStartStaysEmpty()
    {
        // the BIOS keeps the first bytes of its ROM for the v3 board's cards: the packed code is after them
        const string program = "program Test\n{\n#define CPU_65C02S\n#define ROM_8K\n#define SMALLCODE\nreserve 0xE000, 32\n" +
            "one() { LDA #1 STA 0x3002 LDX #5 STX 0x3000 STX 0x3001 }\ntwo() { LDA #2 STA 0x3002 LDX #5 STX 0x3000 STX 0x3001 }\n" +
            "Hopper() { one(); two(); one(); two(); }\n}\n";
        var plain = Source.Assemble(program.Replace("#define SMALLCODE\n", ""));
        var packed = Source.Assemble(program);
        byte[] image = Source.Bytes(packed);
        Assert.Equal(0xE000, packed.Origin);
        Assert.Equal(0x2000, image.Length);
        Assert.All(image[..32], b => Assert.Equal(image[0], b));
        Assert.Equal(0xE020, packed.Methods.Min(m => m.Address));
        Assert.True(plain.Success && packed.Size < plain.Size);
    }

    [Fact]
    public void AnAreaReservedInTheMiddleIsNotPackedAround()
    {
        // built as if SMALLCODE were not defined
        const string declarations = """
            reserve 0x0B10, 16
            one() { LDA #1 STA 0x3002 LDX #5 STX 0x3000 STX 0x3001 }
            two() { LDA #2 STA 0x3002 LDX #5 STX 0x3000 STX 0x3001 }
            """;
        const string body = "one(); two(); one(); two();";
        Assert.Equal(Source.ImageHex(body, declarations: declarations), Pack(body, declarations));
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

    [Fact]
    public void AStringInAnotherIsNotPlacedAgain()
    {
        const string methods = """
            const string hello = "HELLO"; const string lo = "LO"; const string same = "HELLO";
            const byte[] all = { 1, 2, 3, 4 }; const byte[] part = { 2, 3 };
            """;
        const string body = "LDX 0x3000 LDA hello, X STA 0x3001 LDA lo, X STA 0x3002 LDA same, X STA 0x3003 LDA all, X STA 0x3004 LDA part, X STA 0x3005";
        var result = Source.Applet(body, declarations: Small + methods);
        string packed = Source.Hex(Source.Bytes(result));
        Assert.Equal(1, Count(packed, "4C 4F 00"));
        Assert.Equal(result.Symbols["Test.hello"] + 3, result.Symbols["Test.lo"]);
        Assert.Equal(result.Symbols["Test.hello"], result.Symbols["Test.same"]);
        Assert.Equal(2, Count(packed, "02 03"));               // a table is
    }

    [Fact]
    public void AStringThatIsWrittenIsItsOwn()
    {
        var result = Source.Applet("LDX 0x3000 LDA hello, X STA 0x3001 STA lo, X LDA lo + 1 STA 0x3002",
            declarations: Small + "const string hello = \"HELLO\"; const string lo = \"LO\";");
        Assert.Equal(2, Count(Source.Hex(Source.Bytes(result)), "4C 4F 00"));
    }

    [Fact]
    public void ManyStringsStandBeforeTheCode()
    {
        // each LDA #low; LDY #high; JSR show: the strings are on one page, and LDY #0x0B is there once
        string methods = string.Concat(Enumerable.Range(0, 8).Select(i => $"const string s{i} = \"STRING {i}\";\n"))
            + "show() { STA 0x60 STY 0x61 STA 0x3000 STY 0x3001 }\n";
        string body = string.Concat(Enumerable.Range(0, 8).Select(i => $"LDA #(s{i} % 256) LDY #(s{i} / 256) show();\n")) + "STX 0x3002";
        var result = Source.Applet(body, declarations: Small + methods);
        string packed = Source.Hex(Source.Bytes(result));
        Assert.StartsWith("4C", packed);
        Assert.Equal(result.Origin + 3, result.Symbols["Test.s0"]);
        Assert.Equal(result.Symbols["Test.Hopper"], result.Memory[result.Origin + 1] | result.Memory[result.Origin + 2] << 8);
        Assert.Equal(1, Count(packed, "A0 0B"));
    }

    [Fact]
    public void TheBiosIsCalledFromOnePlace()
    {
        const string methods = """
            one() { LDX #0x12 JMP [0x0022] }
            two() { LDX #0x14 JMP [0x0022] }
            three() { LDX #0x16 JMP [0x0022] }
            """;
        Assert.Equal(1, Count(Pack("one(); two(); three(); one(); two(); three(); STA 0x3000", methods), "6C 22 00"));
    }

    [Fact]
    public void AMethodCalledOnceGoesToItsCall()
    {
        // it pulls more often than it pushes, but has the stack level at each return
        const string once = "once() { PHA LDA 0x3000 if (Z) { PLA STA 0x3001 return; } STA 0x3002 PLA STA 0x3003 }";
        Assert.DoesNotContain("20 ", Pack("LDA 0x3004 once(); STA 0x3005", once));
        // this one takes the address it was to go back to
        const string takes = "once() { PHA LDA 0x3000 if (Z) { PLA STA 0x3001 return; } PLA PLA PLA }";
        Assert.Contains(" 20 ", Pack("LDA 0x3004 once(); STA 0x3005", takes));
    }

    [Fact]
    public void ARunWithALoopOfItsOwnIsKeptOnce()
    {
        string methods = string.Concat(Enumerable.Range(1, 3).Select(i =>
            $"m{i}() {{ LDY 0x300{i} LDX #7 loop {{ LDA 0x3010, X STA 0x60, X DEX if (MI) {{ break; }} }} INC 0x70 STY 0x302{i} }}\n"));
        Assert.Equal(1, Count(Pack("m1(); m2(); m3(); m1(); m2(); m3();", methods), "CA 10"));
    }

    [Fact]
    public void AFastUnitCallsNothingItsSourceDoesNot()
    {
        string methods = string.Concat(Enumerable.Range(1, 3).Select(i =>
            $"m{i}() {{ LDA 0x300{i} STA 0x60 INC 0x3010 INC 0x3011 INC 0x3012 LDA 0x3010 ORA 0x3011 ORA 0x3012 STA 0x302{i} }}\n"));
        const string body = "m1(); m2(); m3(); m1(); m2(); m3();";
        Assert.Equal(1, Count(Pack(body, methods), "EE 10 30 EE 11 30 EE 12 30"));
        Assert.Equal(1, Count(Pack(body, "#define FAST_Other\n" + methods), "EE 10 30 EE 11 30 EE 12 30"));
        Assert.Equal(3, Count(Pack(body, "#define FAST_Test\n" + methods), "EE 10 30 EE 11 30 EE 12 30"));
    }

    [Fact]
    public void ARunMayHaveOneLoadThatDiffers()
    {
        // the load is made first, in X, which is free: the method has STX for STA
        const string work = "work() { INC 0x60 LDA 0x60 STA 0x3010 }\n";
        string methods = work + string.Concat(Enumerable.Range(1, 3).Select(i => $"m{i}() {{ work(); LDA #{i + 4} STA 0x61 work(); STA 0x302{i} LDX #0 }}\n"));
        string packed = Pack("m1(); m2(); m3(); m1(); m2(); m3();", methods);
        Assert.Equal(1, Count(packed, "86 61"));
        Assert.Equal(0, Count(packed, "85 61"));
        // but not where the work before it uses X
        methods = methods.Replace("LDA 0x60", "STX 0x3011 INX LDA 0x60").Replace(" LDX #0", "");
        Assert.Equal(0, Count(Pack("m1(); m2(); m3(); m1(); m2(); m3();", methods), "86 61"));
    }

    [Theory]
    [InlineData("LDA 0x60 AND #4 if (Z) { LDX #1 STX 0x3000 } LDA #0", "AF 60")]            // BBS2
    [InlineData("LDA 0x60 AND #4 if (NZ) { STA 0x3000 } LDA #0", null)]                     // (A is used)
    [InlineData("BIT 0x60 if (PL) { LDA #1 STA 0x3000 } LDA #0 CLV", "FF 60")]               // BBS7
    [InlineData("BIT 0x60 if (PL) { if (V) { LDA #1 STA 0x3000 } } LDA #0", null)]           // (V is used)
    [InlineData("LDA 0x60 ORA #0x10 STA 0x60 LDA #0", "C7 60")]                              // SMB4
    [InlineData("LDA 0x60 ORA #0x10 STA 0x60 STA 0x3000", null)]
    [InlineData("LDA 0xE3 ORA #0x10 STA 0xE3 LDA #0", null)]                                  // (hardware)
    [InlineData("LDX 0x3000 CPX #1 if (Z) { LDX #5 STX 0x3001 } LDX #0 CLC", "CA D0")]       // DEX
    [InlineData("LDX 0x3000 CPX #1 if (C) { LDX #5 STX 0x3001 } LDX #0 CLC", null)]          // (the carry is used)
    [InlineData("CLC LDA 0x60 ADC 0x61 STA 0x60 LDA 0x62 ADC #0 STA 0x62 LDA #0 CLC CLV", "90 02 E6 62")]
    [InlineData("CLC LDA 0x60 ADC 0x61 STA 0x60 LDA 0x62 ADC #0 STA 0x62 LDA #0 ROL A", null)]
    public void AShorterInstructionWhereNothingUsesTheDifference(string body, string? shorter)
    {
        string packed = Pack(body + " STA 0x3005", "");
        if (shorter != null) Assert.Contains(shorter, packed);
        else foreach (string form in new[] { "2F 60", "AF 60", "7F 60", "FF 60", "C7 60", "C7 E3", "CA D0", "E6 62" }) Assert.DoesNotContain(form, packed);
    }

    [Fact]
    public void AnExportingProgramsMethodsGiveBackAllTheyDid()
    {
        // nothing here uses the Y that Next gives back, but an overlay built by itself may
        var result = Source.Assemble("program Main exports\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n#define SMALLCODE\nuses \"Lib\"\n"
            + "Hopper() { LDA 0x60 Lib.Next(); STA 0x60 LDA 0x61 Lib.Next(); STA 0x61 LDY 0x60 }\n}\n", ("Lib", "unit Lib\n{\nNext() { CLC ADC #1 LDY #0 }\n}\n"));
        Assert.Contains("A0 00 60", Source.Hex(Source.Bytes(result)));
    }

    private static int Count(string text, string part)
    {
        int count = 0;
        for (int i = text.IndexOf(part, StringComparison.Ordinal); i >= 0; i = text.IndexOf(part, i + 1, StringComparison.Ordinal)) count++;
        return count;
    }
}
