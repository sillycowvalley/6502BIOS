namespace Hopper6502.IdeTests;

public class AsmClassifierTests
{
    private static List<(string Text, AsmKind Kind)> Classify(string line)
    {
        bool block = false;
        return AsmClassifier.ClassifyLine(line, ref block).Select(s => (line.Substring(s.Start, s.Length), s.Kind)).ToList();
    }

    [Fact]
    public void InstructionWithOperandAndComment()
    {
        var spans = Classify("    LDA #0x20 // the space");
        Assert.Equal(new[] { ("LDA", AsmKind.Mnemonic), ("0x20", AsmKind.Number), ("// the space", AsmKind.Comment) }, spans);
    }

    [Fact]
    public void NumbersInEveryBase()
    {
        var spans = Classify("CMP #0b00101010 LDX #42 LDY #0xFF");
        Assert.Contains(("0b00101010", AsmKind.Number), spans);
        Assert.Contains(("42", AsmKind.Number), spans);
        Assert.Contains(("0xFF", AsmKind.Number), spans);
    }

    [Fact]
    public void KeywordsConditionsAndRegisters()
    {
        Assert.Equal(new[] { ("if", AsmKind.Keyword), ("NZ", AsmKind.Condition), ("break", AsmKind.Keyword) },
            Classify("if (NZ) { break; }"));
        Assert.Equal(new[] { ("LDA", AsmKind.Mnemonic), ("X", AsmKind.Register) }, Classify("LDA LineBuffer, X"));
        Assert.Equal(new[] { ("switch", AsmKind.Keyword), ("A", AsmKind.Register) }, Classify("switch (A)"));
        Assert.Equal(new[] { ("ASL", AsmKind.Mnemonic), ("A", AsmKind.Register) }, Classify("ASL A"));
    }

    [Fact]
    public void DeclarationsAndTypes()
    {
        var spans = Classify("const byte[] BitMasks = { 0b00000001 };");
        Assert.Equal(("const", AsmKind.Keyword), spans[0]);
        Assert.Equal(("byte", AsmKind.Type), spans[1]);
        Assert.DoesNotContain(spans, s => s.Text == "BitMasks");
        Assert.Equal(new[] { ("uses", AsmKind.Keyword), ("\"System/Print\"", AsmKind.String) }, Classify("uses \"System/Print\""));
        Assert.Equal(new[] { ("program", AsmKind.Keyword) }, Classify("program Blink"));
    }

    [Fact]
    public void DottedNamesArePlainText()
    {
        Assert.Equal(new[] { ("STA", AsmKind.Mnemonic) }, Classify("STA ZP.TOP0"));
        Assert.Empty(Classify("Print.Char();"));
    }

    [Fact]
    public void StringsAndCharactersWithEscapes()
    {
        var spans = Classify("const string Greeting = \"HELLO \\\"X\\\"\\n\"; LDA #'\\n'");
        Assert.Contains(("\"HELLO \\\"X\\\"\\n\"", AsmKind.String), spans);
        Assert.Contains(("'\\n'", AsmKind.String), spans);
    }

    [Fact]
    public void Directives()
    {
        Assert.Equal(new[] { ("#define", AsmKind.Directive) }, Classify("#define CPU_65C02S"));
        Assert.Equal(new[] { ("#if", AsmKind.Directive), ("defined", AsmKind.Directive), ("defined", AsmKind.Directive) },
            Classify("#if defined(A1) && !defined(B2)"));
        Assert.Equal(new[] { ("#endif", AsmKind.Directive) }, Classify("#endif"));
    }

    [Fact]
    public void RockwellBitInstructionsAreMnemonics()
    {
        Assert.Equal(new[] { ("BBS7", AsmKind.Mnemonic), ("3", AsmKind.Number) }, Classify("BBS7 ZP.FLAGS, +3"));
        Assert.Contains(("SMB0", AsmKind.Mnemonic), Classify("SMB0 ZP.FLAGS"));
    }

    [Fact]
    public void BlockCommentsRunOverLines()
    {
        var lines = new[] { "LDA #1 /* start", "still comment LDA", "end */ STA 0x10", "INX" };
        var starts = AsmClassifier.BlockCommentStarts(lines);
        Assert.Equal(new[] { false, true, true, false }, starts);

        bool block = true;
        var middle = AsmClassifier.ClassifyLine(lines[1], ref block);
        Assert.True(block);
        Assert.Equal(new AsmSpan(0, lines[1].Length, AsmKind.Comment), Assert.Single(middle));

        var end = AsmClassifier.ClassifyLine(lines[2], ref block);
        Assert.False(block);
        Assert.Equal(AsmKind.Comment, end[0].Kind);
        Assert.Equal(AsmKind.Mnemonic, end[1].Kind);
    }

    [Fact]
    public void CommentMarkersInsideStringsAreText()
    {
        Assert.Equal(new[] { false, false }, AsmClassifier.BlockCommentStarts(new[] { "const string s = \"/* not\";", "LDA #1" }));
    }
}
