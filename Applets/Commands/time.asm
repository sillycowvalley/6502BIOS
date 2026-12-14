program Time
{
    // time command [args ...]: runs the command and then prints the real time it took,
    // "real 1.23" (seconds to the hundredth), as Ken's time.
    //
    // The BIOS runs one program at a time, so time cannot call the command and wait. It queues
    // two quiet lines ('@', Docs/Shell.md) with Chain instead: the command, then "time -r HHHHHHHH"
    // (its start, from TimeMillis, in hex). The second line is time again, which prints the
    // difference and fails (LastError = Failed) if the line before it failed (Address.ExitStatus).

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Long"

    const string usage    = "usage: time command [args ...]";
    const string resume   = "@time -r ";
    const string real     = "real ";
    const string digits   = "0123456789ABCDEF";

    const byte first = 0x59;            // the next argument to join
    const byte count = 0x5A;            // the number of arguments
    const byte ticks = 0x5B;            // 0x5B-0x5E: the time in hundredths of a second

    Hopper()
    {
        Args.Count();
        STA count
        CMP #2
        if (NC)
        {
            LDA #(usage % 256)
            STA ZP.STRL
            LDA #(usage / 256)
            STA ZP.STRH
            Print.String();
            Print.NewLine();
            return;
        }
        LDA #1
        Args.GetArg();
        LDA [ZP.STR]
        CMP #'-'
        if (Z)
        {
            LDY #1
            LDA [ZP.STR], Y
            CMP #'r'
            if (Z)
            {
                finish();
                return;
            }
        }
        start();
    }

    // Queues "command args ..." and then "time -r start".
    start()
    {
        LDA #64
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();              // cleared
        if (NC) { return; }

        LDA #1
        STA first
        LDA #'@'                        // a quiet line
        STA [ZP.IDX]
        LDY #1                          // where the next character goes
        loop
        {
            LDA first
            CMP count
            if (C) { break; }
            CPY #1
            if (NZ)
            {
                LDA #' '
                STA [ZP.IDX], Y
                INY
            }
            LDA first
            PHY
            Args.GetArg();
            PLY
            loop
            {
                LDA [ZP.STR]
                if (Z) { break; }
                STA [ZP.IDX], Y
                INY
                INC ZP.STRL
                if (Z) { INC ZP.STRH }
            }
            INC first
        }
        LDA #0
        STA [ZP.IDX], Y
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        Args.Chain();                   // the command first
        if (NC) { return; }             // too long: the shell says so

        LDY #0                          // then "time -r " and the start in eight hex digits
        loop
        {
            LDA resume, Y
            if (Z) { break; }
            STA [ZP.IDX], Y
            INY
        }
        millis();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            PHA
            LSR LSR LSR LSR
            PHX
            TAX
            LDA digits, X
            STA [ZP.IDX], Y
            INY
            PLX
            PLA
            AND #0x0F
            PHX
            TAX
            LDA digits, X
            STA [ZP.IDX], Y
            INY
            PLX
            DEX
            if (MI) { break; }
        }
        LDA #0
        STA [ZP.IDX], Y
        Args.Chain();
    }

    // "time -r start": prints "real S.HH", the time since start.
    finish()
    {
        millis();                  // NEXT = now
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.NEXT0, X
            STZ ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        LDA #2
        Args.GetArg();                  // TOP = start, from its hex digits
        if (NC) { return; }
        loop
        {
            LDA [ZP.STR]
            if (Z) { break; }
            CMP #'A'
            if (C)
            {
                AND #0xDF
                SBC #('A' - 10)
            }
            else
            {
                SEC
                SBC #'0'
            }
            LDX #4
            loop
            {
                ASL ZP.TOP0
                ROL ZP.TOP1
                ROL ZP.TOP2
                ROL ZP.TOP3
                DEX
                if (Z) { break; }
            }
            ORA ZP.TOP0
            STA ZP.TOP0
            INC ZP.STRL
            if (Z) { INC ZP.STRH }
        }
        Long.Sub();                     // NEXT = now - start (ms)
        LDA #10
        setTop();
        Long.Div();                     // hundredths
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ticks, X
            DEX
            if (MI) { break; }
        }
        LDA #100
        setTop();
        Long.Div();                     // seconds
        LDA #(real % 256)
        STA ZP.STRL
        LDA #(real / 256)
        STA ZP.STRH
        Print.String();
        nextToTop();
        Long.Print();
        LDA #'.'
        Print.Char();
        LDX #3
        loop
        {
            LDA ticks, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        LDA #100
        setTop();
        Long.Mod();                     // hundredths of the second
        LDA ZP.NEXT0
        CMP #10
        if (NC)
        {
            LDA #'0'
            Print.Char();
        }
        nextToTop();
        Long.Print();
        Print.NewLine();
        LDA Address.ExitStatus          // the command's failure is time's
        if (NZ)
        {
            LDA # BIOSInterface.Failed
            STA ZP.LastError
        }
    }

    // TOP = milliseconds since reset (TimeMillis; the program's name keeps System/Time out)
    millis()
    {
        LDX # SysCall.TimeMillis
        JMP [ZP.BIOSDISPATCH]
    }

    // TOP = A
    setTop()
    {
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
    }

    nextToTop()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }
}
