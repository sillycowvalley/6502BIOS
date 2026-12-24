program Ver
{
    // ver: prints the BIOS's version ("BIOS 1.13"). The BIOS has no call for it: ver finds the
    // banner's "system ready " in the BIOS (0xE020-0xFFFF: the v3 board's cards are below it) and
    // prints what follows it, to the line end.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Print"

    const string marker   = "system ready ";
    const string msgBios  = "BIOS ";
    const string msgNone  = "ver: no BIOS version found\n";

    const byte ptrL = 0x60;
    const byte ptrH = 0x61;

    Hopper()
    {
        LDA #0x20
        STA ptrL
        LDA #0xE0
        STA ptrH
        loop
        {
            LDY #0
            loop
            {
                LDA marker, Y
                if (Z) { found(); return; }    // all of it matched
                CMP [ptrL], Y
                if (NZ) { break; }
                INY
            }
            INC ptrL
            if (Z)
            {
                INC ptrH
                if (Z) { break; }               // past 0xFFFF
            }
        }
        LDA #(msgNone % 256)
        STA ZP.STRL
        LDA #(msgNone / 256)
        STA ZP.STRH
        Print.String();
    }

    // Y: the marker's length; [ptr], Y: the version
    found()
    {
        PHY
        LDA #(msgBios % 256)
        STA ZP.STRL
        LDA #(msgBios / 256)
        STA ZP.STRH
        Print.String();
        PLY
        loop
        {
            LDA [ptrL], Y
            if (Z) { break; }
            CMP #0x0A
            if (Z) { break; }
            PHY
            Print.Char();
            PLY
            INY
        }
        Print.NewLine();
    }
}
