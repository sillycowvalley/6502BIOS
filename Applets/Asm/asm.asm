program Asm
{
    // asm source [program]: assembles a Hopper Assembly BIOS applet on the board. The program
    // and the units it uses are read from the card; the program is written as 'program' (by
    // default the source's name without ".asm"), ready to run. The code is what the IDE's
    // assembler makes with only the optimisations asm makes (AssemblerOptions.AsTheBoard; Opt),
    // byte for byte.
    // Docs/Asm.md says what it takes; it runs as a 65C02S program.
    // "asm -r source": then runs the program, if it assembled (it chains "@name", a quiet line).
    // "asm -d source": deletes the source once the program is saved (cc2 and pas chain it, so
    // that a build leaves no .asm; after an error the source stays).
    // A failure leaves LastError not 0: the exit status (Docs/Shell.md).

    #define CPU_65C02S
    #define ERRORFILE_LEAN                    // asm stops after its error line (System/ErrorFile)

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
    uses "Exports"

    const string msgUsage  = "usage: asm [-d] [-r] source [program]\n";
    const byte[] startMode = { 0 };

    Hopper()
    {
        LDX #0x59                             // an applet's zero page (0x59-0xDE) cleared: the
        loop                                  // last program's bytes stay there
        {
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        TSX
        STX AZ.savedSP
        STZ AZ.drop
        LDX #1                                // the options first: -r, -d, or both as -rd
        loop
        {
            PHX
            TXA
            Args.GetArg();
            PLX                             // (the BIOS's ArgGet does not keep X)
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'-'
            if (NZ) { break; }
            LDY #1
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                CMP #'r'
                if (Z) { STA AZ.run }
                CMP #'d'
                if (Z) { STA AZ.drop }
                INY
            }
            INX
        }
        STX AZ.t0                             // the source's argument
        Args.Count();
        CLC
        SBC AZ.t0                             // the count less 1 is below it: no source
        if (NC)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            Driver.PrintAY();
            Driver.Stop();
        }
        LDA AZ.t0
        Args.GetArg();
        LDA ZP.STRL
        STA AZ.argPathL
        LDA ZP.STRH
        STA AZ.argPathH
        STZ AZ.outPathL
        STZ AZ.outPathH
        LDA AZ.t0
        INC A
        Args.GetArg();
        if (C)
        {
            LDA ZP.STRL
            STA AZ.outPathL
            LDA ZP.STRH
            STA AZ.outPathH
        }
        Store.Initialize();
        if (NC)
        {
            LDA #(Store.msgNoRoom % 256)
            LDY #(Store.msgNoRoom / 256)
            Driver.PrintAY();
            Driver.Stop();
        }
        LDX #0x3F                             // Source's, Driver's and Opt's variables in fixed
        loop                                  // RAM (0xDFC0-0xDFFF) from 0, as the zero page
        {
            STZ Source.bgLine, X
            DEX
            if (MI) { break; }
        }
        LDA startMode
        STA AZ.fMode                          // one pass (CcTests.AsmReadsBodiesBack: 3 in the image)
        STZ AZ.noImg                          // with pre-built units
        Driver.Build();
    }
}
