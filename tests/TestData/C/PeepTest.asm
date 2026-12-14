program PeepTest
{
    // cc's peephole window (Applets/C/AsmOut.asm) on its own: writes the lines below through
    // AsmOut into "peep.out", for tests/Hopper6502.Bios.Tests/CcTests.cs (PeepholeRules) to
    // compare with what each rule should leave. A blank line ends each case (it empties the window).

    #define CPU_65C02S

    uses "../../../Applets/System/Definitions"
    uses "../../../Applets/System/File"
    uses "../../../Applets/System/Memory"
    uses "../../../Applets/C/AsmOut"

    const string outName = "peep.out";
    // The cases, in order: STA x, LDA x (the LDA goes); not when A did not set the flags; not
    // through a pointer; STZ x, LDA x (LDA #0x00); LDA v, STA a, LDA v (the second LDA goes); not
    // after a store through a pointer; a value pushed through ZP.TOP (copy propagation, dead
    // stores, LDA after LDA); no copy when the source changed; no dead store when something
    // between reads it; nothing changes after a branch, nor across a block's end; a load through
    // a pointer stays; a long line goes out as it is.
    const string cases  =
        "LDA 0x70\nSTA ZP.TOP0\nLDA ZP.TOP0\nPHA\n\n" +
        "CMP 0x71\nSTA ZP.TOP0\nLDA ZP.TOP0\n\n" +
        "LDA 0x70\nSTA [0x80], Y\nLDA [0x80], Y\n\n" +
        "STZ ZP.TOP1\nLDA ZP.TOP1\n\n" +
        "LDA #0x01\nSTA 0x70\nLDA #0x01\nSTA 0x71\n\n" +
        "LDA #0x01\nSTA [0x80]\nLDA #0x01\n\n";
    const string cases2 =
        "LDA 0x70\nSTA ZP.TOP0\nLDA 0x71\nSTA ZP.TOP1\nLDA ZP.TOP1\nPHA\nLDA ZP.TOP0\nPHA\nLDA #0x05\nSTA ZP.TOP0\nSTZ ZP.TOP1\n\n" +
        "LDA 0x70\nSTA ZP.TOP0\nINC 0x70\nLDA ZP.TOP0\n\n" +
        "LDA 0x70\nSTA ZP.TOP0\nLDA [ZP.TOP]\nSTA ZP.TOP0\n\n" +
        "BVC +2\nLDA 0x70\nLDA 0x71\n\n";
    const string cases3 =
        "LDA 0x70\nSTA ZP.TOP0\n}\nLDA ZP.TOP0\n\n" +
        "LDA [0x80]\nLDA 0x70\n\n" +
        "LDA #(sLongLabelName % 256)\nSTA ZP.TOP0\nLDA ZP.TOP0\n";

    Hopper()
    {
        LDA #(outName % 256)
        STA ZP.STRL
        LDA #(outName / 256)
        STA ZP.STRH
        AsmOut.Open();
        if (NC) { return; }
        LDA #(cases % 256)
        LDY #(cases / 256)
        AsmOut.Text();
        LDA #(cases2 % 256)
        LDY #(cases2 / 256)
        AsmOut.Text();
        LDA #(cases3 % 256)
        LDY #(cases3 / 256)
        AsmOut.Text();
        AsmOut.Close();
    }
}
