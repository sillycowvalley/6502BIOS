unit Services
{
    // SYS n: the services (Applets/VM/Docs/VM.md). Each takes its arguments from the value stack
    // and leaves its results there. Called with Y free (the handler keeps it in PCY); X comes in
    // through SPX and goes back as the stack's pointer.

    const byte servicesSlots = 0x75;          // 0x75..0x7F
    const byte digits        = servicesSlots+0; // the magnitude being written (4 bytes)
    const byte digits0       = servicesSlots+0;
    const byte digits1       = servicesSlots+1;
    const byte digits2       = servicesSlots+2;
    const byte digits3       = servicesSlots+3;
    const byte negative      = servicesSlots+4;
    const byte count         = servicesSlots+5;

    const byte serviceCount  = 23;

    const uint[] serviceTable = {
        writeChar, writeString, writeLn, writeInt, writeUInt, writeLong,
        intToString, uintToString, longToString,
        readChar, isAvailable, isBreak,
        millis, seconds, delay,
        pinMode, pinRead, pinWrite,
        argCount, argGet, die, chain, memAvailable
    };

    // A = the service's number
    Dispatch()
    {
        CMP # serviceCount
        if (C)
        {
            LDA # 0x0A
            Runtime.Fault();
        }
        STX Runtime.SPX
        ASL A
        TAX
        JMP [serviceTable, X]
    }

    // push A as a word
    pushA()
    {
        DEX
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
    }

    // push C as a bool
    pushC()
    {
        LDA #0
        ROL A
        pushA();
    }

    // push TOP as a long (high word first)
    pushTop()
    {
        DEX
        LDA ZP.TOP2
        STA Runtime.VSLO, X
        LDA ZP.TOP3
        STA Runtime.VSHI, X
        DEX
        LDA ZP.TOP0
        STA Runtime.VSLO, X
        LDA ZP.TOP1
        STA Runtime.VSHI, X
    }

    // TOP = the top value as a long: A = 0 unsigned, else signed; dropped
    popToTop()
    {
        PHA
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        INX
        LDA #0
        STA ZP.TOP2
        STA ZP.TOP3
        PLA
        if (Z) { return; }
        BIT ZP.TOP1
        if (MI)
        {
            LDA #0xFF
            STA ZP.TOP2
            STA ZP.TOP3
        }
    }

    // TOP = the top long; dropped
    popLong()
    {
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        LDA Runtime.VSLO1, X
        STA ZP.TOP2
        LDA Runtime.VSHI1, X
        STA ZP.TOP3
        INX
        INX
    }

    writeChar()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        PHX
        Print.Char();
        PLX
    }

    writeString()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        INX
        PHX
        LDY # Objects.offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        CLC
        LDA Runtime.O0L
        ADC # Objects.offsetChars
        STA ZP.STRL
        LDA Runtime.O0H
        ADC #0
        STA ZP.STRH
        LDA Runtime.LENH
        if (Z)
        {
            Print.String();      // up to 255 characters, to the 0 after them
        }
        else
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                Print.Char();
                INY
                if (Z) { INC ZP.STRH }
            }
        }
        PLX
        Objects.Release();
    }

    writeLn()
    {
        LDX Runtime.SPX
        PHX
        Print.NewLine();
        PLX
    }

    writeInt()
    {
        LDX Runtime.SPX
        LDA #1
        popToTop();
        PHX
        Long.Print();
        PLX
    }

    writeUInt()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        PHX
        Long.Print();
        PLX
    }

    writeLong()
    {
        LDX Runtime.SPX
        popLong();
        PHX
        Long.Print();
        PLX
    }

    intToString()
    {
        LDX Runtime.SPX
        LDA #1
        popToTop();
        toString();
    }

    uintToString()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        toString();
    }

    longToString()
    {
        LDX Runtime.SPX
        popLong();
        toString();
    }

    // digits = |digits| / 10, A = the remainder
    divideByTen()
    {
        LDY #3
        LDA #0
        loop
        {
            PHY
            LDY #8
            loop
            {
                ASL digits0
                ROL digits1
                ROL digits2
                ROL digits3
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC digits0
                }
                DEY
                if (Z) { break; }
            }
            PLY
            DEY
            if (MI) { break; }
        }
    }

    // TOP's decimal text as a new string, pushed
    toString()
    {
        STZ negative
        LDA ZP.TOP0
        STA digits0
        LDA ZP.TOP1
        STA digits1
        LDA ZP.TOP2
        STA digits2
        LDA ZP.TOP3
        STA digits3
        if (MI)
        {
            INC negative
            SEC
            LDA #0
            SBC digits0
            STA digits0
            LDA #0
            SBC digits1
            STA digits1
            LDA #0
            SBC digits2
            STA digits2
            LDA #0
            SBC digits3
            STA digits3
        }
        // the digits on the 6502 stack, last first
        STZ count
        loop
        {
            divideByTen();
            CLC
            ADC #'0'
            PHA
            INC count
            LDA digits0
            ORA digits1
            ORA digits2
            ORA digits3
            if (Z) { break; }
        }
        LDA negative
        if (NZ)
        {
            LDA #'-'
            PHA
            INC count
        }
        LDA count
        STA Runtime.LENL
        STZ Runtime.LENH
        Objects.newString();
        Objects.charsOfNew();
        LDY #0
        loop
        {
            PLA
            STA [Runtime.O2], Y
            INY
            CPY count
            if (Z) { break; }
        }
        pushO1();
    }

    pushO1()
    {
        DEX
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
    }

    readChar()
    {
        PHX
        Serial.WaitForChar();
        PLX
        pushA();
    }

    isAvailable()
    {
        PHX
        Serial.IsAvailable();
        PLX
        pushC();
    }

    isBreak()
    {
        PHX
        Serial.IsBreak();
        PLX
        pushC();
    }

    millis()
    {
        PHX
        Time.Millis();
        PLX
        pushTop();
    }

    seconds()
    {
        PHX
        Time.Seconds();
        PLX
        pushTop();
    }

    delay()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        PHX
        Time.Delay();
        PLX
    }

    // the mode on top, the pin under it
    pinMode()
    {
        LDX Runtime.SPX
        LDY Runtime.VSLO, X
        LDA Runtime.VSLO1, X
        INX
        INX
        PHX
        GPIO.PinMode();
        PLX
    }

    pinRead()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        PHX
        GPIO.PinRead();
        PLX
        pushA();
    }

    // the value on top, the pin under it
    pinWrite()
    {
        LDX Runtime.SPX
        LDY Runtime.VSLO, X
        LDA Runtime.VSLO1, X
        INX
        INX
        PHX
        GPIO.PinWrite();
        PLX
    }

    // the program's arguments: its own name is the first (the shell's "vm name ...")
    argCount()
    {
        LDX Runtime.SPX
        PHX
        Args.Count();
        PLX
        DEC A
        pushA();
    }

    argGet()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        INC A
        PHX
        Args.GetArg();
        PLX
        if (NC)
        {
            STZ ZP.STRL          // out of range: ""
            STZ ZP.STRH
        }
        // its length
        STZ Runtime.LENL
        STZ Runtime.LENH
        LDA ZP.STRH
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                INY
            }
            STY Runtime.LENL
        }
        Objects.newString();
        Objects.charsOfNew();
        LDY #0
        loop
        {
            CPY Runtime.LENL
            if (Z) { break; }
            LDA [ZP.STR], Y
            STA [Runtime.O2], Y
            INY
        }
        pushO1();
    }

    die()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        Runtime.Fault();
    }

    chain()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        CLC
        ADC # Objects.offsetChars
        STA ZP.STRL
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        ADC #0
        STA ZP.STRH
        INX
        PHX
        Args.Chain();
        PLX
        if (NC)
        {
            LDA # 0x11
            Runtime.Fault();
        }
        Objects.Release();
    }

    memAvailable()
    {
        LDX Runtime.SPX
        PHX
        Memory.Available();
        PLX
        DEX
        LDA ZP.ACCL
        STA Runtime.VSLO, X
        LDA ZP.ACCH
        STA Runtime.VSHI, X
    }
}
