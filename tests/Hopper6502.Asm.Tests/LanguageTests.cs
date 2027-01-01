namespace Hopper6502.Asm.Tests;

/// <summary>The statements of Hopper Assembly (Docs/Assembler.md), checked byte for byte.</summary>
public class StatementTests
{
    [Theory]
    [InlineData("if (Z) { INX }", "D0 01 E8")]
    [InlineData("if (NZ) { INX }", "F0 01 E8")]
    [InlineData("if (C) { INX }", "90 01 E8")]
    [InlineData("if (NC) { INX }", "B0 01 E8")]
    [InlineData("if (MI) { INX }", "10 01 E8")]
    [InlineData("if (PL) { INX }", "30 01 E8")]
    [InlineData("if (V) { INX }", "50 01 E8")]
    [InlineData("if (NV) { INX }", "70 01 E8")]
    [InlineData("if (BBS7, 0x12) { INX }", "7F 12 01 E8")]   // skip when bit 7 is clear
    [InlineData("if (BBR0, 0x12) { INX }", "8F 12 01 E8")]   // skip when bit 0 is set
    public void IfTestsEachCondition(string body, string bytes)
    {
        Assert.Equal(bytes, Source.AppletHex(body));
    }

    [Fact]
    public void IfElse()
    {
        // the then-branch jumps to the end, which is the method's RTS
        Assert.Equal("F0 02 E8 60 CA", Source.AppletHex("if (NZ) { INX } else { DEX }"));
        Assert.Equal("8F 12 02 E8 60 CA", Source.AppletHex("if (BBR0, 0x12) { INX } else { DEX }"));
    }

    [Fact]
    public void IfElseIfElse()
    {
        Assert.Equal("90 02 E8 60 B0 02 CA 60 C8", Source.AppletHex("if (C) { INX } else if (NC) { DEX } else { INY }"));
    }

    [Fact]
    public void ElseArmsDoNotRetest()
    {
        // the flags are tested once: code in the then-branch that changes them does not matter
        Assert.Equal("D0 04 A9 01 80 02 A9 02 EA", Source.AppletHex("if (Z) { LDA #1 } else { LDA #2 } NOP"));
    }

    [Fact]
    public void BitTestsNeedThe65C02S()
    {
        var error = Source.FirstError(Source.Applet("if (BBS0, 0x12) { INX }", "CPU_65C02"));
        Assert.Contains("needs the 65C02S", error.Text);
    }

    [Theory]
    [InlineData("if (X) { INX }")]
    [InlineData("if (EQ) { INX }")]
    public void UnknownConditionsAreErrors(string body)
    {
        Assert.Contains("condition expected", Source.FirstError(Source.Applet(body)).Text);
    }

    [Fact]
    public void LoopBreakContinue()
    {
        Assert.Equal("E8 D0 FD", Source.AppletHex("loop { INX if (Z) { break; } }"));
        // an endless loop never reaches the method's RTS, so there is none
        Assert.Equal("E8 F0 FD 88 80 FA", Source.ImageHex("loop { INX if (Z) { continue; } DEY }"));
    }

    [Fact]
    public void BreakLeavesTheInnermostLoop()
    {
        Assert.Equal("E8 D0 FD 88 D0 FA", Source.AppletHex("loop { loop { INX if (Z) { break; } } DEY if (Z) { break; } }"));
    }

    [Fact]
    public void BreakAndContinueOutsideALoopAreErrors()
    {
        Assert.Contains("must be inside a 'loop'", Source.FirstError(Source.Applet("break;")).Text);
        Assert.Contains("must be inside a 'loop'", Source.FirstError(Source.Applet("switch (A) { case 1: { continue; } }")).Text);
    }

    [Fact]
    public void Return()
    {
        Assert.Equal("EA", Source.AppletHex("NOP return;"));
        // the early return branches to the method's own RTS (an identical exit in reach)
        Assert.Equal("F0 01 E8", Source.AppletHex("if (Z) { return; } INX"));
    }

    [Fact]
    public void RepeatedExitsShareOneCopy()
    {
        // two 'CLC return' exits and the final one: the early ones branch to the last copy
        string hex = Source.AppletHex("if (Z) { CLC return; } INX if (C) { CLC return; } INY CLC");
        Assert.Equal("F0 04 E8 B0 01 C8 18", hex);
    }

    [Fact]
    public void ALongJumpBackToACallIsNotSentToATailCall()
    {
        // the loop's way back (out of a branch's reach) is to "JSR f" and on round the loop: the
        // method's last "JMP f" in reach is not the same, since f then returns to the caller
        string nops = string.Concat(Enumerable.Repeat("NOP ", 130));
        string hex = Source.ImageHex($"loop {{ f(); LDA 0x80 if (Z) {{ break; }} {nops}}} f();",
            declarations: "f() { INX INX INX INX INX }");
        Assert.StartsWith("20 ", hex);                                  // JSR f at the loop's top, 0x0B00
        Assert.Contains("EA 4C 00 0B", hex);                            // the way back: JMP 0x0B00
    }

    [Fact]
    public void NestedBlocks()
    {
        Assert.Equal("E8 C8", Source.AppletHex("{ INX { INY } }"));
    }
}

public class SwitchTests
{
    [Fact]
    public void CasesStackedCasesAndDefault()
    {
        Assert.Equal("C9 01 D0 02 E8 60 C9 02 F0 04 C9 03 D0 02 CA 60 C8",
            Source.AppletHex("switch (A) { case 1: { INX } case 2: case 3: { DEX } default: { INY } }"));
    }

    [Theory]
    [InlineData("A", "C9")]
    [InlineData("X", "E0")]
    [InlineData("Y", "C0")]
    public void SwitchComparesTheRegister(string register, string compare)
    {
        Assert.Equal($"{compare} 01 D0 01 C8", Source.AppletHex($"switch ({register}) {{ case 1: {{ INY }} }}"));
    }

    [Fact]
    public void BreakAndContinueActOnTheEnclosingLoop()
    {
        // break leaves the loop (here: the method's RTS), continue goes back to its top
        Assert.Equal("C9 01 D0 01 60 C9 02 F0 F7 E8 80 F4",
            Source.ImageHex("loop { switch (A) { case 1: { break; } case 2: { continue; } } INX }"));
    }

    [Fact]
    public void CaseValuesAreConstantExpressions()
    {
        Assert.Equal("C9 41 D0 01 E8 C9 05 D0 01 C8",
            Source.AppletHex("switch (A) { case 'A': { INX } } switch (A) { case (E.B | 4): { INY } }", declarations: "enum E { A0, B }"));
    }

    [Theory]
    [InlineData("switch (A) { default: { INX } case 1: { INY } }", "'default' must be the last case")]
    [InlineData("switch (A) { case 1: { INX } case 1: { INY } }", "duplicate 'case' value")]
    [InlineData("switch (A) { case 256: { INX } }", "is not a byte")]
    [InlineData("switch (S) { case 1: { INX } }", "register A, X or Y expected")]
    [InlineData("case 1: { INX }", "outside a 'switch'")]
    [InlineData("switch (A) { INX }", "'case' or 'default' expected")]
    public void SwitchErrors(string body, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet(body)).Text);
    }

    private const string Methods = "m0() { INX INX INX INX } m1() { INY INY INY INY } m2() { DEX DEX DEX DEX }";

    [Fact]
    public void JumpTableForManyMethodCalls()
    {
        // X or Y, more than 8 cases that each call a method, a default, nothing after the switch
        string body = "switch (X) { case 0: { m0(); } case 1: { m1(); } case 2: { m2(); } case 3: { m0(); } case 4: { m1(); }"
                    + " case 5: { m2(); } case 6: { m0(); } case 7: { m1(); } case 9: { m2(); } default: { m0(); } }";
        string image = Source.ImageHex(body, declarations: Methods);
        Assert.Equal(
            "E0 0A 90 03 4C 2A 0B " +                    // CPX #10, BCC table, JMP default
            "48 BD 16 0B 85 20 BD 20 0B 85 21 68 6C 20 00 " + // PHA, LDA lsb,X, STA 0x20, LDA msb,X, STA 0x21, PLA, JMP [0x0020]
            "2A 2F 34 2A 2F 34 2A 2F 2A 34 " +           // low bytes, index 8 is the default
            "0B 0B 0B 0B 0B 0B 0B 0B 0B 0B " +           // high bytes
            "E8 E8 E8 E8 60 C8 C8 C8 C8 60 CA CA CA CA 60", image);
    }

    [Theory]
    [InlineData("A", "", true)]          // only X or Y
    [InlineData("X", "SMALLCODE", true)] // SMALLCODE prefers the compare chain
    [InlineData("X", "", false)]
    public void JumpTableOnlyForXOrY(string register, string define, bool chain)
    {
        string body = $"switch ({register}) {{ case 0: {{ m0(); }} case 1: {{ m1(); }} case 2: {{ m2(); }} case 3: {{ m0(); }} case 4: {{ m1(); }}"
                    + " case 5: { m2(); } case 6: { m0(); } case 7: { m1(); } case 8: { m2(); } default: { m0(); } }";
        string declarations = (define.Length > 0 ? $"#define {define}\n" : "") + Methods;
        string image = Source.ImageHex(body, declarations: declarations);
        Assert.Equal(chain, !image.Contains("6C 20 00"));
    }

    [Theory]
    [InlineData("", "default: { m0(); }", "")]                               // 8 cases are not enough
    [InlineData("case 8: { m2(); } case 9: { m1(); }", "", "")]              // no default
    [InlineData("case 8: { m2(); INX } case 9: { m1(); }", "default: { m0(); }", "")] // a case that is not one call
    [InlineData("case 8: { m2(); } case 9: { m1(); }", "default: { m0(); }", "NOP")]  // code after the switch
    public void NoJumpTable(string extraCases, string fallback, string after)
    {
        string body = "switch (X) { case 0: { m0(); } case 1: { m1(); } case 2: { m2(); } case 3: { m0(); } case 4: { m1(); }"
                    + $" case 5: {{ m2(); }} case 6: {{ m0(); }} case 7: {{ m1(); }} {extraCases} {fallback} }} {after}";
        Assert.DoesNotContain("6C 20 00", Source.ImageHex(body, declarations: Methods));
    }

    [Fact]
    public void JumpTableWithReturnAfterIt()
    {
        string body = "switch (Y) { case 0: { m0(); } case 1: { m1(); } case 2: { m2(); } case 3: { m0(); } case 4: { m1(); }"
                    + " case 5: { m2(); } case 6: { m0(); } case 7: { m1(); } case 8: { m2(); } default: { m0(); } } return;";
        string image = Source.ImageHex(body, declarations: Methods);
        Assert.StartsWith("C0 09 90 03 4C", image);
        Assert.Contains("48 B9", image); // LDA abs,Y
    }
}

public class LabelTests
{
    [Fact]
    public void BackwardBranchAndJump()
    {
        Assert.Equal("E8 D0 FD 4C 00 0B", Source.AppletHex("top: INX BNE top JMP top", modifiers: "noopt"));
        Assert.Equal("E8 80 FD", Source.ImageHex("top: INX BRA top"));
    }

    [Fact]
    public void BranchToAFarLabelIsInvertedOverAJmp()
    {
        string nops = string.Concat(Enumerable.Repeat("NOP ", 200));
        string image = Source.AppletHex($"far: {nops} BNE far");
        Assert.EndsWith("F0 03 4C 00 0B", image);
        image = Source.AppletHex($"far: {nops} BBS3 0x12, far");
        Assert.EndsWith("3F 12 03 4C 00 0B", image);
    }

    [Fact]
    public void ForwardLabels()
    {
        Assert.Equal("F0 01 E8 C8", Source.AppletHex("BEQ skip INX skip: INY"));
    }

    [Fact]
    public void FarBranchesShareAJumpInReach()
    {
        // the second far branch uses the JMP of the first instead of its own
        string nops = string.Concat(Enumerable.Repeat("NOP ", 200));
        string image = Source.AppletHex($"far: {nops} BNE far BCS far");
        Assert.EndsWith("F0 03 4C 00 0B B0 FB", image);
    }

    [Fact]
    public void LabelSymbols()
    {
        var result = Source.Applet("NOP here: INX");
        Assert.Equal(0x0B01, result.Symbols["Test.Hopper.here"]);
    }

    [Theory]
    [InlineData("BNE nowhere", "undefined label 'nowhere'")]
    [InlineData("a: NOP a: NOP", "label 'a' defined twice")]
    public void LabelErrors(string body, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet(body)).Text);
    }

    [Fact]
    public void LabelTableHoldsTheAddressOfEachMatchingLabel()
    {
        string declarations = "enum Op { Add = 0, Sub = 2 } const Op[] jumps;";
        var result = Source.Applet("LDX #Op.Sub JMP [jumps, X] Add: INX Sub: DEX", declarations: declarations);
        byte[] image = Source.Bytes(result);
        int add = result.Symbols["Test.Hopper.Add"], sub = result.Symbols["Test.Hopper.Sub"], table = result.Symbols["Test.jumps"];
        Assert.Equal(add, image[table - 0x0B00] | image[table - 0x0B00 + 1] << 8);
        Assert.Equal(sub, image[table - 0x0B00 + 2] | image[table - 0x0B00 + 3] << 8);
    }
}

public class MethodTests
{
    [Fact]
    public void CallsAndTailCalls()
    {
        // the last call becomes a JMP (tail call)
        Assert.Equal("20 07 0B E8 4C 07 0B E8 E8 E8 E8 E8 60",
            Source.ImageHex("work(); INX work();", declarations: "work() { INX INX INX INX INX }"));
    }

    [Fact]
    public void SmallMethodsAreCopiedInPlaceOfTheirCalls()
    {
        string declarations = "small() { LDA #1 } empty() { } jumper() { other(); } other() { INX INY INX INY } tiny() { STZ 0x10 }";
        // small: copied; empty: gone; jumper: called straight through; tiny as a tail call: copied with an RTS
        Assert.Equal("A9 01 20 09 0B E8 64 10 60 E8 C8 E8 C8 60",
            Source.ImageHex("small(); empty(); jumper(); INX tiny();", declarations: declarations));
    }

    [Fact]
    public void AMethodCalledOnceIsCopiedIntoItsCaller()
    {
        // its RTS becomes a jump to the end of the copy; no JSR, no RTS
        Assert.Equal("F0 02 E8 E8 C8",
            Source.AppletHex("once(); INY", declarations: "once() { if (Z) { return; } INX INX }"));
    }

    [Fact]
    public void ATailCallInsideACopyBecomesACall()
    {
        // once() ends with a tail call to other(); copied in, that becomes JSR other
        Assert.Equal("E8 20 08 0B C8 4C 08 0B CA CA CA CA 60",
            Source.ImageHex("once(); INY other();", declarations: "once() { INX other(); } other() { DEX DEX DEX DEX }"));
    }

    [Theory]
    [InlineData("once() { TSX LDA 0x0101, X }")]     // looks at the stack
    [InlineData("once() { PLA PLA INX INX }")]       // drops the return address
    [InlineData("once() { here: INX INX INX INX }")] // a label written in the source
    public void SomeMethodsCalledOnceStay(string declarations)
    {
        Assert.StartsWith("20 05 0B", Source.ImageHex("once(); INY", declarations: declarations));
    }

    [Fact]
    public void BalancedPushesAndPullsAreCopied()
    {
        Assert.Equal("DA E8 E8 FA C8", Source.AppletHex("once(); INY", declarations: "once() { PHX INX INX PLX }"));
    }

    [Fact]
    public void MethodsWithStackInstructionsAreNotCopied()
    {
        Assert.Equal("20 06 0B 4C 06 0B 68 68 60", Source.ImageHex("dropReturn(); dropReturn();", declarations: "dropReturn() { PLA PLA }"));
    }

    [Fact]
    public void AMethodWhoseAddressIsUsedStays()
    {
        var result = Source.Applet("small(); LDA #(small % 256)", declarations: "small() { LDA #1 }");
        Assert.Contains(result.Methods, m => m.Name == "Test.small");
    }

    [Fact]
    public void Inline()
    {
        Assert.Equal("A9 01 85 10 A9 01 85 10",
            Source.AppletHex("set(); set();", declarations: "set() inline { LDA #1 STA 0x10 }"));
    }

    [Theory]
    [InlineData("bad() inline { return; }", "'return' is not allowed in inline methods")]
    [InlineData("bad() inline { a: NOP }", "labels are not allowed in inline methods")]
    [InlineData("bad() inline { bad(); }", "calls itself")]
    public void InlineErrors(string declarations, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet("bad();", declarations: declarations)).Text);
    }

    [Fact]
    public void NooptMethodsAreLeftAlone()
    {
        // not copied in place, and its own JSR + RTS stays
        Assert.Equal("4C 03 0B A9 01 60", Source.ImageHex("small();", declarations: "small() noopt { LDA #1 }"));
        Assert.Equal("20 04 0B 60 E8 E8 E8 E8 60", Source.ImageHex("work();", declarations: "work() { INX INX INX INX }", modifiers: "noopt"));
    }

    [Fact]
    public void UnusedMethodsAreNotEmitted()
    {
        var result = Source.Applet("NOP", declarations: "unused() { INX }");
        Assert.DoesNotContain(result.Methods, m => m.Name == "Test.unused");
        Assert.Equal("EA 60", Source.Hex(result.Image));
    }

    [Theory]
    [InlineData("work(1) { }", "methods take no arguments")]
    [InlineData("work() { } work() { }", "already declared")]
    [InlineData("byte counter;", "no variables in assembly")]
    public void DeclarationErrors(string declarations, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet("NOP", declarations: declarations)).Text);
    }

    [Theory]
    [InlineData("nothing();", "unknown method 'nothing'")]
    [InlineData("Value();", "is not a method")]
    public void CallErrors(string body, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet(body, declarations: "const byte Value = 1;")).Text);
    }
}

public class DeclarationTests
{
    [Fact]
    public void ConstantsEnumsFlagsAndExpressions()
    {
        string declarations = "const uint Ptr = 0x1234; enum E { A0, B0, C0 = 5, D0 } flags F { None = 0, P = 0x01, Q = 0x02 }";
        string body = "LDA #E.B0 LDA #E.C0 LDA #E.D0 LDA #(F.P | F.Q) LDA #(Ptr % 256) LDA #(Ptr / 256) LDA #(Ptr & 0xFF) "
                    + "LDA #(Ptr >> 8) LDA #((1 + 2) * 3 - 4) LDA #(1 << 4) LDA #(0x55 ^ 0xFF) LDA #-1 LDA #'A' LDA #0b1010";
        Assert.Equal("A9 01 A9 05 A9 06 A9 03 A9 34 A9 12 A9 34 A9 12 A9 05 A9 10 A9 AA A9 FF A9 41 A9 0A",
            Source.AppletHex(body, declarations: declarations));
    }

    [Fact]
    public void ConstantsReferToConstants()
    {
        Assert.Equal("A5 41 AD 00 07 AD 40 07",
            Source.AppletHex("LDA Next LDA Buffer LDA Hex", declarations:
                "const byte Base = 0x40; const byte Next = Base + 1; const uint Buffer = 0x0700; const uint Hex = Buffer + 64;"));
    }

    [Fact]
    public void StringsAndArraysAreDataAfterTheCode()
    {
        string declarations = "const string s = \"AB\\n\"; const byte[] t = { 1, 2, 0x10 }; const uint[] w = { 0x1234, s }; const string unused = \"X\";";
        Assert.Equal("AD 0A 0B AD 0E 0B AD 11 0B 60 41 42 0A 00 01 02 10 34 12 0A 0B",
            Source.ImageHex("LDA s LDA t LDA w", declarations: declarations));
    }

    [Fact]
    public void LabelsInsideAnArrayNameTheirElements()
    {
        // t at 0x0B07: one at 0x0B08, two at 0x0B0A; the array may hold its own labels' addresses
        string declarations = "const byte[] t = { 1, one: 2, 3, two: three: one % 256, two / 256 };";
        Assert.Equal("AD 08 0B AD 0A 0B 60 01 02 03 08 0B",
            Source.ImageHex("LDA one LDA three", declarations: declarations));
        Assert.Equal("AD 06 0B 60 34 12 78 56",
            Source.ImageHex("LDA second", declarations: "const uint[] w = { 0x1234, second: 0x5678 };"));
        Assert.Contains("'t' is already declared", Source.FirstError(Source.Applet("LDA t", declarations: "const byte[] t = { t: 1 };")).Text);
    }

    [Fact]
    public void StringsJoinWithPlus()
    {
        Assert.EndsWith("41 42 00", Source.ImageHex("LDA s", declarations: "const string s = \"A\" + \"B\";"));
    }

    [Fact]
    public void DataAddressBytes()
    {
        Assert.Equal("A9 05 A9 0B 60 41 00", Source.ImageHex("LDA #(s % 256) LDA #(s / 256)", declarations: "const string s = \"A\";"));
    }

    [Fact]
    public void Reserve()
    {
        // code skips a reserved range (here: the first bytes after the applet origin)
        var result = Source.Applet("NOP", declarations: "reserve 0x0B00, 16");
        Assert.Equal(0x0B10, result.Methods.Single().Address);
    }

    [Fact]
    public void SimpleParenthesesAreRejected()
    {
        Assert.Contains("simple (nn) considered dangerous", Source.FirstError(Source.Applet("LDA (1)")).Text);
        Assert.Contains("simple (nn) considered dangerous", Source.FirstError(Source.Applet("LDA #(1)")).Text);
        Assert.Equal("A5 03", Source.AppletHex("LDA (1 + 2)"));
    }

    [Theory]
    [InlineData("const byte A1 = A1;", "LDA #A1", "refers to itself")]
    [InlineData("enum E { X0, X0 }", "NOP", "appears twice")]
    [InlineData("", "LDA #(1 / 0)", "division by zero")]
    [InlineData("", "LDA #Missing", "unknown name 'Missing'")]
    public void ConstantErrors(string declarations, string body, string message)
    {
        Assert.Contains(message, Source.FirstError(Source.Applet(body, declarations: declarations)).Text);
    }
}

public class ConditionalAssemblyTests
{
    [Theory]
    [InlineData("#ifdef A\nINX\n#endif", "E8")]
    [InlineData("#ifdef B\nINX\n#endif", "")]
    [InlineData("#ifndef B\nINX\n#endif", "E8")]
    [InlineData("#ifdef B\nINX\n#else\nDEX\n#endif", "CA")]
    [InlineData("#if defined(A) && !defined(B)\nINX\n#endif", "E8")]
    [InlineData("#if defined(B) || defined(A)\nINX\n#endif", "E8")]
    [InlineData("#if defined(B) || (defined(A) && defined(B))\nINX\n#else\nDEX\n#endif", "CA")]
    [InlineData("#if !(defined(A) && defined(B))\nINX\n#endif", "E8")]
    [InlineData("#ifdef A\n#ifdef B\nINX\n#else\nINY\n#endif\n#endif", "C8")]
    [InlineData("#ifdef B\n#ifdef A\nINX\n#else\nINY\n#endif\n#else\nDEY\n#endif", "88")]
    public void DirectivesInsideMethods(string body, string bytes)
    {
        string image = Source.AppletHex(body, declarations: "#define A");
        Assert.Equal(bytes, image);
    }

    [Fact]
    public void DefinesFromTheProgramReachUnits()
    {
        var result = Source.Assemble(
            "program P\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n#define FAST\nuses \"Lib\"\nHopper() { Lib.Go(); NOP }\n}",
            ("Lib", "unit Lib\n{\n#ifdef FAST\nGo() { INX INX INX INX }\n#else\nGo() { DEX DEX DEX DEX }\n#endif\n}"));
        Assert.Equal("E8 E8 E8 E8 EA 60", Source.Hex(Source.Bytes(result))); // Go is called once: copied in
    }

    [Fact]
    public void BoardSymbolsArePredefined()
    {
        Assert.Equal("E8", Source.AppletHex("#if defined(CPU_14MHZ) && defined(W65C22_VIA) && defined(UART_16C550) && !defined(ZEROPAGE_IO)\nINX\n#endif"));
        Assert.Equal(new[] { "CPU_14MHZ", "W65C22_VIA", "UART_16C550" }, AssemblerOptions.HopperSbcV2Defines);
        Assert.Equal(new[] { "CPU_8MHZ", "W65C22_VIA", "UART_16C550" }, AssemblerOptions.HopperSbcV2DefinesFor(8_000_000));
        Assert.Equal(new[] { "CPU_10MHZ", "W65C22_VIA", "UART_16C550" }, AssemblerOptions.HopperSbcV2DefinesFor(10_000_000));
        Assert.Equal(new[] { "CPU_16MHZ", "W65C22_VIA", "UART_16C550" }, AssemblerOptions.HopperSbcV2DefinesFor(16_000_000));
        Assert.Equal(AssemblerOptions.HopperSbcV2Defines, AssemblerOptions.HopperSbcV2DefinesFor(14_745_600));
    }

    [Fact]
    public void ErrorDirective()
    {
        var error = Source.FirstError(Source.Applet("#ifdef A\n#error \"A is not supported\"\n#endif\nNOP", declarations: "#define A"));
        Assert.Equal("A is not supported", error.Text);
        Assert.Equal(9, error.Line);
    }

    [Theory]
    [InlineData("#ifdef A\nNOP", "#endif expected")]
    [InlineData("#endif\nNOP", "#endif without #if")]
    [InlineData("#else\nNOP", "#else without #if")]
    [InlineData("#if defined(A\nNOP\n#endif", "bad #if expression")]
    public void DirectiveErrors(string body, string message)
    {
        Assert.Contains(Source.Errors(Source.Applet(body)), e => e.Text.Contains(message));
    }

    [Fact]
    public void ReleaseDropsTheEmulatorTraceHook()
    {
        string declarations = "uses \"ZP\"";
        string zp = "unit ZP { const byte EmulatorPCL = 0x08; }";
        string program(string release) => "program P\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n" + release + declarations + "\nHopper() { BIT ZP.EmulatorPCL NOP }\n}";
        Assert.Equal("24 08 EA 60", Source.Hex(Source.Bytes(Source.Assemble(program(""), ("ZP", zp)))));
        Assert.Equal("EA 60", Source.Hex(Source.Bytes(Source.Assemble(program("#define RELEASE\n"), ("ZP", zp)))));
    }
}

public class ProgramTests
{
    private static AssemblyResult Rom(string defines, string methods) =>
        Source.Assemble("program P\n{\n#define CPU_65C02S\n" + defines + "\n" + methods + "\n}");

    [Theory]
    [InlineData("", 0x8000)]
    [InlineData("#define ROM_1K", 0xFC00)]
    [InlineData("#define ROM_4K", 0xF000)]
    [InlineData("#define ROM_8K", 0xE000)]
    [InlineData("#define ROM_16K", 0xC000)]
    [InlineData("#define ROM_48K", 0x4000)]
    [InlineData("#define HOPPER_BIOS_APPLET", 0x0B00)]
    public void Origins(string defines, int origin)
    {
        var result = Rom(defines, "Hopper() { NOP }");
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal(origin, result.Origin);
    }

    [Fact]
    public void RomProgramHasResetCodeStopAndVectors()
    {
        var result = Rom("#define ROM_8K", "Hopper() { NOP } IRQ() { INX } NMI() { INY }");
        byte[] m = result.Memory;
        Assert.Equal("D8 A2 FF 9A EA DB", Source.Hex(m[0xE000..0xE006])); // CLD, LDX #0xFF, TXS, body, STP
        int irq = result.Symbols["P.IRQ"], nmi = result.Symbols["P.NMI"];
        Assert.Equal("E8 40", Source.Hex(m[irq..(irq + 2)]));              // handlers end with RTI
        Assert.Equal("C8 40", Source.Hex(m[nmi..(nmi + 2)]));
        Assert.Equal(nmi, m[0xFFFA] | m[0xFFFB] << 8);
        Assert.Equal(0xE000, m[0xFFFC] | m[0xFFFD] << 8);
        Assert.Equal(irq, m[0xFFFE] | m[0xFFFF] << 8);
        Assert.True(result.HasVectors);
    }

    [Fact]
    public void ReturnInAnInterruptHandlerIsRti()
    {
        var result = Rom("", "Hopper() { NOP } IRQ() { if (Z) { return; } INX }");
        int irq = result.Symbols["P.IRQ"];
        Assert.Equal("F0 01 E8 40", Source.Hex(result.Memory[irq..(irq + 4)]));   // the early return goes to the final RTI
    }

    [Fact]
    public void HopperBiosSeedsTheDispatchVector()
    {
        var result = Source.Assemble("program P\n{\n#define CPU_65C02S\n#define HOPPER_BIOS\nuses \"SysCalls\"\nHopper() { NOP }\n}",
            ("SysCalls", "unit SysCalls { SystemCallDispatcher() { INX INX INX INX } }"));
        int d = Source.Bytes(result).Length > 0 ? result.Symbols["SysCalls.SystemCallDispatcher"] : 0;
        Assert.Equal($"D8 A2 FF 9A A9 {d & 0xFF:X2} 85 22 A9 {d >> 8:X2} 85 23 EA DB", Source.Hex(result.Memory[0x8000..0x800E]));
    }

    [Fact]
    public void AppletHasNoResetCodeAndNoVectors()
    {
        var result = Source.Applet("NOP");
        Assert.True(result.IsApplet);
        Assert.False(result.HasVectors);
        Assert.Equal("EA 60", Source.Hex(result.Image));
    }

    [Fact]
    public void NmosProgramEndsWithBrk()
    {
        var result = Rom("", "Hopper() { NOP }");
        Assert.Equal("D8 A2 FF 9A EA DB", Source.Hex(result.Memory[0x8000..0x8006]));
        result = Source.Assemble("program P\n{\nHopper() { NOP }\n}");
        Assert.Equal("D8 A2 FF 9A EA 00", Source.Hex(result.Memory[0x8000..0x8006]));
    }

    [Fact]
    public void ProgramErrors()
    {
        Assert.Contains("A program needs a Hopper() method", Source.FirstError(Source.Assemble("program P\n{\nMain() { NOP }\n}")).Text);
        Assert.Contains("the first file must be a 'program'", Source.FirstError(Source.Assemble("unit U\n{\n}")).Text);
        Assert.Contains("'program' or 'unit' expected", Source.FirstError(Source.Assemble("method P\n{\n}")).Text);
    }

    [Fact]
    public void TooBigForTheRom()
    {
        string nops = string.Concat(Enumerable.Repeat("NOP ", 1100));
        Assert.Contains("does not fit", Source.FirstError(Rom("#define ROM_1K", $"Hopper() {{ {nops} }}")).Text);
    }
}
