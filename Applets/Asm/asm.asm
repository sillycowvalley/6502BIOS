program Asm
{
    // asm source [program]: assembles a Hopper Assembly BIOS applet on the board. The program
    // and the units it uses are read from the card; the program is written as 'program' (by
    // default the source's name without ".asm"), ready to run. The code is what the IDE's
    // assembler makes with only the optimisations asm makes (AssemblerOptions.AsTheBoard; Opt),
    // byte for byte.
    // Docs/Asm.md says what it takes; it runs as a 65C02S program.
    // "asm -r source": then runs the program, if it assembled (it chains "@name", a quiet line).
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

    const string msgUsage  = "usage: asm [-r] source [program]\n";
    const byte[] startMode = { 0 };

    Hopper()
    {
        TSX
        STX AZ.savedSP
        STZ AZ.run
        LDA #1
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z) { INC AZ.run }
            }
        }
        Args.Count();
        SEC
        SBC AZ.run
        CMP #2
        if (NC)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            Driver.PrintAY();
            Driver.Stop();
        }
        LDA AZ.run
        INC A
        Args.GetArg();
        LDA ZP.STRL
        STA AZ.argPathL
        LDA ZP.STRH
        STA AZ.argPathH
        STZ AZ.outPathL
        STZ AZ.outPathH
        LDA AZ.run
        INC A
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
        LDA startMode
        STA AZ.fMode                          // one pass (CcTests.AsmReadsBodiesBack: 3 in the image)
        STZ AZ.noImg                          // with pre-built units
        Driver.Build();
    }
}
