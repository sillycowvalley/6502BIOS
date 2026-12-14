program Mku
{
    // mku unit: builds the pre-built image of a unit (Docs/AsmUnits.md) on the board, beside
    // it, as the IDE's Install /usr does: "float.asm" gives "float.u", byte for byte the image
    // the IDE makes. asm uses it in place of the unit's source while the source and the
    // symbols its conditions look at are unchanged. A unit that cannot have one is left alone,
    // and mku says why.
    // mku is asm (asm.asm) with MKU defined: the same units, and Writer, which writes the image.

    #define CPU_65C02S
    #define MKU

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Long"

    uses "AZ"
    uses "Names"
    uses "Store"
    uses "OpTable"
    uses "Source"
    uses "Decls"
    uses "Expr"
    uses "Gen"
    uses "Driver"
    uses "Writer"

    const string msgUsage  = "usage: mku unit\n";

    Hopper()
    {
        TSX
        STX AZ.savedSP
        STZ AZ.run
        Args.Count();
        CMP #2
        if (NZ)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            Driver.PrintAY();
            return;
        }
        LDA #1
        Args.GetArg();
        LDA ZP.STRL
        STA AZ.argPathL
        LDA ZP.STRH
        STA AZ.argPathH
        STZ AZ.outPathL
        STZ AZ.outPathH
        Store.Initialize();
        if (NC)
        {
            LDA #(Store.msgNoRoom % 256)
            LDY #(Store.msgNoRoom / 256)
            Driver.PrintAY();
            return;
        }
        STZ AZ.fMode                          // one pass: every body is kept
        STZ AZ.noImg                          // the units it reads may be pre-built
        Driver.Build();
    }
}
