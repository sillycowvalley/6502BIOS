program Mku
{
    // mku unit: builds the pre-built image of a unit in /usr/include (Docs/AsmUnits.md) on the
    // board, in the same folder of /usr/lib, as the IDE's Install /usr does:
    // "/usr/include/system/float.asm" gives "/usr/lib/system/float.u", byte for byte the image
    // the IDE makes, and lists the unit in /usr/lib/images. asm uses it in place of the unit's
    // source while the source and the symbols its conditions look at are unchanged. A unit
    // that cannot have one is left alone, and mku says why.
    // mku: the same for every unit of at least 10,000 bytes in /usr/include's system and
    // interface folders, and of at least 5,000 in its c folder, whose image is missing or does not
    // match its source; then the list.
    // mku is asm (asm.asm) with MKU defined: the same units, and Writer, which writes the image.

    #define CPU_65C02S
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code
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
    uses "Opt"
    uses "Gen"
    uses "Driver"
    uses "Writer"

    const string msgUsage  = "usage: mku [unit]\n";

    Hopper()
    {
        LDX #0x59                           // an applet's zero page (0x59-0xDE) cleared: the last
        loop                                // program's bytes stay there
        {
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        TSX
        STX AZ.savedSP
        Args.Count();
        CMP #3
        if (C)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            Driver.PrintAY();
            return;
        }
        PHA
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
            PLA
            LDA #(Store.msgNoRoom % 256)
            LDY #(Store.msgNoRoom / 256)
            Driver.PrintAY();
            return;
        }
        LDX #0                                // the variables in fixed RAM from 0, as the
        loop                                  // zero page: Writer's (0xC000-0xC07F and
        {                                     // 0xCD80-0xCD9F), AZ's (0xD3A0-0xD3BF) and
            STZ Writer.mode, X                // Source's, Driver's and Opt's (0xDFC0-0xDFFF)
            CPX #0x40
            if (NC)
            {
                STZ Source.bgLine, X
                CPX #0x20
                if (NC)
                {
                    STZ Writer.batch, X
                    STZ AZ.drop, X
                }
            }
            INX
            CPX #0x80
            if (Z) { break; }
        }
        PLA
        CMP #1
        if (Z)
        {
            Writer.Batch();                   // no unit: every large unit in /usr/include
            return;
        }
        STZ AZ.fMode                          // one pass: every body is kept
        LDA #1                                // every unit from its source (as the IDE reads
        STA AZ.noImg                          // them: an image's units are seen)
        Driver.Build();
    }
}
