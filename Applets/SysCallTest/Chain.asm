program Chain
{
    // chain [-w | -l | -q] words ...: a test of the Chain call (tests/Hopper6502.Bios.Tests/ChainTests.cs).
    // Chains "replaced" first, cancels it with an empty line, then chains the words joined by
    // spaces (no words: an empty line, which cancels nothing). With -w it then waits for Ctrl+C before it returns; with -l
    // it then chains a line of 64 characters, one too many; with -q the line is quiet ("@ words");
    // with -k it is kept by a break ("! words") and chain waits for Ctrl+C as with -w.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Memory"
    uses "../System/Serial"

    const string replaced = "replaced";
    const string tooLong  = "mkdir aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";   // 64 characters

    const byte first = 0x59;            // the first word to join
    const byte count = 0x5A;            // the number of arguments
    const byte option = 0x5B;           // 'w', 'l' or 'q' with -w, -l or -q, else 0

    Hopper()
    {
        LDA #(replaced % 256)
        STA ZP.STRL
        LDA #(replaced / 256)
        STA ZP.STRH
        Args.Chain();
        LDA #((replaced + 8) % 256)      // its null: an empty line cancels "replaced"
        STA ZP.STRL
        LDA #((replaced + 8) / 256)
        STA ZP.STRH
        Args.Chain();

        LDA #64
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();              // cleared: an empty line until a word is added
        if (NC) { return; }

        Args.Count();
        STA count
        STZ option
        LDA #1
        STA first
        CMP count
        if (NC)                         // a first argument
        {
            Args.GetArg();
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                STA option
                INC first
            }
        }

        LDY #0                          // where the next character goes in the line
        LDA option
        CMP #'q'
        if (Z)
        {
            LDA #'@'                    // quiet: "@ words" (the shell skips the space too)
            STA [ZP.IDX]
            INY
        }
        CMP #'k'
        if (Z)
        {
            LDA #'!'                    // kept by a break: "! words"
            STA [ZP.IDX]
            INY
        }
        loop
        {
            LDA first
            CMP count
            if (C) { break; }
            CPY #0
            if (NZ)
            {
                LDA #' '
                STA [ZP.IDX], Y
                INY
            }
            LDA first
            Args.GetArg();
            PHY
            loop
            {
                LDA [ZP.STR]
                if (Z) { break; }
                PLY
                STA [ZP.IDX], Y
                INY
                PHY
                INC ZP.STRL
                if (Z) { INC ZP.STRH }
            }
            PLY
            INC first
        }

        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        Args.Chain();

        LDA option
        CMP #'l'
        if (Z)
        {
            LDA #(tooLong % 256)
            STA ZP.STRL
            LDA #(tooLong / 256)
            STA ZP.STRH
            Args.Chain();
            return;
        }
        CMP #'k'
        if (Z) { LDA #'w' }
        CMP #'w'
        if (Z)
        {
            loop
            {
                Serial.IsBreak();
                if (C) { break; }
            }
        }
    }
}
