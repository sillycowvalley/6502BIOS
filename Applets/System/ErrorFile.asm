unit ErrorFile
{
    // turbo's error file (Applets/Turbo/turbo.asm, Docs/Man/man1/turbo.1). A compiler (cc, cc2, asm)
    // calls Start() where it begins to print an error. When /.turbo.err exists (turbo makes it,
    // empty, before it compiles) the line printed from there to its end is also written to that
    // file, so that turbo can show it and open the editor on its line. Without the file nothing
    // changes.
    //
    // How: Start() points ZP.BIOSDISPATCH at capture(), which copies what each print call prints
    // and passes the call on. At the end of the line ('\n' or PrintNewLine) the dispatcher is put
    // back and the line saved. Stop() does that if a program stops in the middle of a line.
    // The line is kept in HexBuffer, which a compiler does not use while it reports an error.
    //
    // ERRORFILE_LEAN (asm): the program stops once its error line is printed and keeps nothing
    // in ZP 0x10-0x1F across Start(), so the zero page registers are not kept; and its error
    // lines are only PrintChar, PrintString, PrintNewLine and LongPrint, so only those are kept.

    uses "File"

    const string efPath = "/.turbo.err";
    const uint   efLine = Address.HexBuffer;
    const byte   efMax  = 79;                       // the longest line kept

    // 0-1: the BIOS's dispatcher while capturing (high byte 0: not capturing),
    // 2: the line's length (bit 7 set once it has ended), 3-4: a number being printed
    const byte[] efVars = { 0, 0, 0, 0, 0 };

    // Starts capturing (when the file exists and not capturing already). Keeps A, X, Y, the
    // flags and the zero page registers.
    Start()
    {
        PHP
        PHA
        PHX
        PHY
        LDA efVars+1
        if (Z)
        {
#ifndef ERRORFILE_LEAN
            pushRegisters();
#endif
            LDA #(efPath % 256)
            STA ZP.STRL
            LDA #(efPath / 256)
            STA ZP.STRH
            LDA # FileType.Any
            File.Exists();
            if (C)
            {
                STZ efVars+2
                LDA ZP.BIOSDISPATCHL
                STA efVars
                LDA ZP.BIOSDISPATCHH
                STA efVars+1
                LDA #(capture % 256)
                STA ZP.BIOSDISPATCHL
                LDA #(capture / 256)
                STA ZP.BIOSDISPATCHH
            }
#ifndef ERRORFILE_LEAN
            pullRegisters();
#endif
        }
        PLY
        PLX
        PLA
        PLP
    }

    // Saves what has been captured if a line is still being captured. Keeps A, X, Y, the flags.
    Stop()
    {
        PHP
        PHA
        PHX
        PHY
        LDA efVars+1
        if (NZ) { finish(); }
        PLY
        PLX
        PLA
        PLP
    }

    // The dispatcher while capturing: X = the call. Copies what it prints, then passes it on.
    capture()
    {
        PHA
        PHX
        PHY
        record();
        PLY
        PLX
        PLA
        forward();
        BIT efVars+2
        if (MI)                         // the line has ended
        {
            PHP
            PHA
            PHX
            PHY
            finish();
            PLY
            PLX
            PLA
            PLP
        }
    }

    forward()
    {
        JMP [efVars]
    }

    // A, X (the call), Y as the print call has them: what it prints is kept.
    record()
    {
        CPX # SysCall.PrintChar
        if (Z) { add(); return; }
        CPX # SysCall.PrintString
        if (Z)
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                add();
                INY
            }
            return;
        }
#ifndef ERRORFILE_LEAN
        CPX # SysCall.PrintHex
        if (Z)
        {
            PHA
            LSR LSR LSR LSR
            addDigit();
            PLA
            AND #0x0F
            addDigit();
            return;
        }
#endif
        CPX # SysCall.PrintNewLine
        if (Z)
        {
            LDA #'\n'
            add();
            return;
        }
        CPX # SysCall.LongPrint
        if (Z)
        {
            addNumber();
            return;
        }
#ifndef ERRORFILE_LEAN
        CPX # SysCall.PrintSpace
        if (Z) { LDY #1 }
        else
        {
            CPX # SysCall.PrintSpaces
            if (NZ) { return; }
        }
        loop
        {
            CPY #0
            if (Z) { break; }
            LDA #' '
            add();
            DEY
        }
#endif
    }

#ifndef ERRORFILE_LEAN
    // A = 0-15: its hex digit.
    addDigit()
    {
        CMP #10
        if (C) { ADC #('A' - 10 - 1) }
        else   { ADC #'0' }
        add();
    }
#endif

    // ZP.TOP (up to 65535) in decimal.
    addNumber()
    {
        LDA ZP.TOP0
        STA efVars+3
        LDA ZP.TOP1
        STA efVars+4
        LDA #0                          // the digits, pushed lowest first, after a 0
        PHA
        loop
        {
            LDY #16                     // efVars+3/4 /= 10, A = the remainder
            LDA #0
            loop
            {
                ASL efVars+3
                ROL efVars+4
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC efVars+3
                }
                DEY
                if (Z) { break; }
            }
            ORA #'0'
            PHA
            LDA efVars+3
            ORA efVars+4
            if (Z) { break; }
        }
        loop
        {
            PLA
            if (Z) { break; }
            add();
        }
    }

    // A = a character: kept, until the line ends. Keeps Y.
    add()
    {
        LDX efVars+2
        if (MI) { return; }             // ended
        CMP #'\n'
        if (Z)
        {
            LDA #0x80
            TSB efVars+2
            return;
        }
        CPX # efMax
        if (C) { return; }
        STA efLine, X
        INC efVars+2
    }

    // Puts the dispatcher back and writes the line to the file.
    finish()
    {
        LDA efVars
        STA ZP.BIOSDISPATCHL
        LDA efVars+1
        STA ZP.BIOSDISPATCHH
        STZ efVars+1
#ifndef ERRORFILE_LEAN
        pushRegisters();
#endif
        LDA #(efPath % 256)
        STA ZP.STRL
        LDA #(efPath / 256)
        STA ZP.STRH
        File.StartSave();
        if (C)
        {
            LDA #(efLine % 256)
            STA File.SectorSourceL
            LDA #(efLine / 256)
            STA File.SectorSourceH
            LDA efVars+2
            AND #0x7F
            STA File.TransferLengthL
            STZ File.TransferLengthH
            File.AppendStream();
            LDA # Flags.Data
            File.EndSave();
        }
#ifndef ERRORFILE_LEAN
        pullRegisters();
#endif
    }

    // ZP 0x10-0x1F (ACC, TOP, NEXT, IDX, IDY, STR), which the file calls change, onto the
    // stack under the return address (and back).
    pushRegisters()
    {
        PLA                             // the return address
        STA efVars+3
        PLA
        STA efVars+4
        LDX #15
        loop
        {
            LDA ZP.ACCL, X
            PHA
            DEX
            if (MI) { break; }
        }
        LDA efVars+4
        PHA
        LDA efVars+3
        PHA
    }

    pullRegisters()
    {
        PLA
        STA efVars+3
        PLA
        STA efVars+4
        LDX #0
        loop
        {
            PLA
            STA ZP.ACCL, X
            INX
            CPX #16
            if (Z) { break; }
        }
        LDA efVars+4
        PHA
        LDA efVars+3
        PHA
    }
}
