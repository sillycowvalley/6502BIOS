unit Highlight
{
    // The Hopper editor he (Docs/HopperEditor.md): what edit's units need besides themselves when
    // they are built with HOPPER_EDIT. Hopper's words (src/Hopper6502.Hopper/Compiler/Lexer.cs)
    // and Hopper Assembly's (src/Hopper6502.Ui/Core/AsmClassifier.cs), the colours of the pieces of a line, the zero page the highlighter and the mouse use, and the
    // terminal's mouse reporting on and off.

    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"
    uses "../System/Screen"

    // Zero page: free in edit's units (Docs/MemoryMap.md, "Free for applets"; System/debug has
    // 0x60-0x64, System/screen 0x67-0x6C)
    const byte TokLen    = 0x59;   // the length of the piece of the line being drawn
    const byte TokAttr   = 0x5A;   // its colour (packed as ScreenBuffer packs them); Ident: a word not yet looked up
    const byte LineCol   = 0x5B;   // the column in the line (columns scrolled off the left included)
    const byte Flags     = 0x5C;   // not 0: inside a /* block */ comment
    const byte Scratch   = 0x5D;   // the closing quote of a string; a character's colour; a word's character
    const byte Lang      = 0x5E;   // the file's language: 0 Hopper (.hs and any other), 1 Hopper Assembly (.asm)

    const byte MouseB    = 0xD8;   // the button of the last mouse report (0 left, 64 wheel up, 65 wheel down; +32 a drag)
    const byte MouseX    = 0xD9;   // its column, from 0
    const byte MouseY    = 0xDA;   // its row, from 0
    const byte MouseUp   = 0xDB;   // not 0: the button was let go
    const byte AnchorL   = 0xDC;   // where a drag started (the text position)
    const byte AnchorH   = 0xDD;
    const byte Down      = 0x5F;   // Reggie terminal: not 0 while the left button is down (a move is then a drag)
    const byte NumL      = 0xCD;   // a number read from the terminal; a count
    const byte NumH      = 0xCE;
    const byte Reggie    = 0xCF;   // not 0: the terminal is the Reggie terminal (it answered DA with 82), its extensions on

    // Colours: bits 0-2 the foreground, 3-5 the background (black), bit 6 bold. The IDE's
    // colours (AsmColorizer) as near as 8 colours come.
    const byte Plain     = 0x07;   // white
    const byte Keyword   = 0x44;   // bold blue
    const byte Type      = 0x06;   // cyan
    const byte Str       = 0x01;   // red: strings and characters
    const byte Number    = 0x05;   // magenta
    const byte Comment   = 0x02;   // green
    const byte Directive = 0x40;   // grey (bold black): #define, #ifdef, ...
    const byte Mnemonic  = 0x47;   // bold white: LDA, STA, ... (.asm)
    const byte Condition = 0x45;   // bold magenta: Z, NZ, C, NC, ... (.asm)
    const byte Register  = 0x03;   // yellow (brown): A, X, Y (.asm)
    const byte Ident     = 0xFF;

    // Hopper's keywords, and the ones that name types, each followed by a space
    const string KeywordList = "addrof break case const continue default else enum false flags for foreach friend get if in inline library loop noopt program ref reserve return set switch system true typeof unit uses while ";
    const string TypeList    = "array bool byte char delegate dictionary directory file float int list long pair record string type uint var variant ";
    const string AsmExtension  = ".asm";
    const string DirectiveList = "#define #undef #ifdef #ifndef #if #else #endif #error defined ";

    // Hopper Assembly's (Docs/Assembler.md)
    const string AsmKeywordList   = "program unit uses const enum flags friend reserve if else loop switch case default return break continue inline noopt ";
    const string AsmTypeList      = "byte char uint int word string bool long float ";
    const string AsmConditionList = "Z NZ C NC MI PL V NV ";
    const string AsmRegisterList  = "A X Y ";
    const string MnemonicList     = "ADC AND ASL BBR0 BBR1 BBR2 BBR3 BBR4 BBR5 BBR6 BBR7 BBS0 BBS1 BBS2 BBS3 BBS4 BBS5 BBS6 BBS7 BCC BCS BEQ BIT BMI BNE BPL BRA BRK BVC BVS CLC CLD CLI CLV CMP CPX CPY DEC DEX DEY EOR INC INX INY JMP JSR LDA LDX LDY LSR NOP ORA PHA PHP PHX PHY PLA PLP PLX PLY RMB0 RMB1 RMB2 RMB3 RMB4 RMB5 RMB6 RMB7 ROL ROR RTI RTS SBC SEC SED SEI SMB0 SMB1 SMB2 SMB3 SMB4 SMB5 SMB6 SMB7 STA STP STX STY STZ TAX TAY TRB TSB TSX TXA TXS TYA WAI ";

    // xterm mouse reporting: clicks, the wheel and drags (1002), in the SGR encoding (1006)
    const string mouseOn  = "\x1B[?1002h\x1B[?1006h";
    const string mouseOff = "\x1B[?1002l\x1B[?1006l";

    // The Reggie terminal (TTLSim's Reggie16_Console.md 4.5; Docs/IDE.md, "The Reggie terminal"):
    // asked with DA, its extensions (82) and the pointer's moves (85) on and off
    const string daQuery   = "\x1B[c";
    const string reggieOn  = "\x1B[?82h\x1B[?85h";
    const string reggieOff = "\x1B[?85l\x1B[?82l";
    const string pairStart = "\x1B[=";

    // The Reggie terminal's colour for each ScreenBuffer colour (bits 0-2, and 8 for bold): Hopper's
    // 0xRGB, the IDE's dark colours (AsmColorizer). Pairs 0-15 these on black, 16-31 these on the
    // IDE's selection (0x247), for the block.
    const byte[] rgb = { 0x00, 0x00,  0x97, 0x0C,  0x95, 0x06,  0xB7, 0x0D,   // -, strings, comments, registers
                         0x9D, 0x05,  0xCA, 0x0B,  0xCB, 0x04,  0xDD, 0x0D,   // -, numbers, types, text
                         0x99, 0x09,  0x55, 0x0F,  0xF5, 0x05,  0xF5, 0x0F,   // directives, -, -, -
                         0x9D, 0x05,  0x8C, 0x0C,  0xFF, 0x05,  0xDF, 0x09 }; // keywords, conditions, -, mnemonics

    // Asks for the mouse: the Reggie terminal's extensions when the terminal answers DA with 82
    // (and its colours as pairs), else xterm's reporting
    MouseOn()
    {
        STZ Down
        isReggie();
        if (C)
        {
            LDA #(reggieOn % 256)
            STA ZP.STRL
            LDA #(reggieOn / 256)
            STA ZP.STRH
            Print.String();
            definePairs();
            INC Reggie
            Screen.invalidate();
            return;
        }
        LDA #(mouseOn % 256)
        STA ZP.STRL
        LDA #(mouseOn / 256)
        STA ZP.STRH
        Print.String();
    }

    MouseOff()
    {
        LDA Reggie
        if (NZ)
        {
            STZ Reggie
            Screen.invalidate();
            LDA #(reggieOff % 256)
            STA ZP.STRL
            LDA #(reggieOff / 256)
            STA ZP.STRH
            Print.String();
            return;
        }
        LDA #(mouseOff % 256)
        STA ZP.STRL
        LDA #(mouseOff / 256)
        STA ZP.STRH
        Print.String();
    }

    // C set when the terminal answers DA (CSI c) within 100 ms with 82 among its numbers
    isReggie()
    {
        STZ Reggie
        LDA #(daQuery % 256)
        STA ZP.STRL
        LDA #(daQuery / 256)
        STA ZP.STRH
        Print.String();
        Time.Millis();
        LDA ZP.TOP0
        STA NumL
        loop
        {
            Serial.IsAvailable();
            if (C) { break; }
            Time.Millis();
            LDA ZP.TOP0
            SEC
            SBC NumL
            CMP #100
            if (C) { CLC return; }  // no answer
        }
        LDA #32  // the answer: ESC [ ? 1 ; 2 ; 82 ; 7 c, at most 32 characters
        STA NumL
        STZ NumH
        loop
        {
            Serial.WaitForChar();
            PHA
            SEC
            SBC #'0'
            CMP #10
            if (C)  // not a digit: the end of a number
            {
                LDA NumH
                CMP #82
                if (Z) { INC Reggie }
                STZ NumH
                PLA
                CMP #'c'
                if (Z) { break; }
            }
            else
            {
                STA ZP.TEMP
                PLA
                LDA NumH
                CMP #26
                if (C)
                {
                    LDA #0xFF  // too big to be 82
                }
                else
                {
                    ASL A
                    ASL A
                    ADC NumH
                    ASL A
                    ADC ZP.TEMP
                }
                STA NumH
            }
            DEC NumL
            if (Z) { break; }
        }
        LDA Reggie
        STZ Reggie
        CMP #1  // C set when 82 was there
    }

    // The 32 colour pairs: CSI = f ; b ; n m
    definePairs()
    {
        STZ NumL
        loop
        {
            LDA #(pairStart % 256)
            STA ZP.STRL
            LDA #(pairStart / 256)
            STA ZP.STRH
            Print.String();
            LDA NumL
            AND #0x0F
            ASL A
            TAX
            LDA rgb, X
            STA ZP.ACCL
            LDA rgb + 1, X
            STA ZP.ACCH
            sendNumber();
            LDA #';'
            Serial.WriteChar();
            LDA NumL
            AND #0x10
            if (NZ)
            {
                LDA #0x47
                STA ZP.ACCL
                LDA #0x02
            }
            else
            {
                STZ ZP.ACCL
                LDA #0
            }
            STA ZP.ACCH
            sendNumber();
            LDA #';'
            Serial.WriteChar();
            LDA NumL
            STA ZP.ACCL
            STZ ZP.ACCH
            sendNumber();
            LDA #'m'
            Serial.WriteChar();
            INC NumL
            LDA NumL
            CMP #32
            if (Z) { break; }
        }
    }

    const byte[] tens = { 0xE8, 0x03,  100, 0,  10, 0 };  // 1000, 100, 10

    // ZP.ACC (0 to 9999) in decimal, without leading zeros
    sendNumber()
    {
        STZ NumH  // not 0 once a digit is sent
        LDX #0
        loop
        {
            LDY #'0'
            loop  // ACC - tens[X] while it does not go below 0
            {
                SEC
                LDA ZP.ACCL
                SBC tens, X
                PHA
                LDA ZP.ACCH
                SBC tens + 1, X
                if (NC) { PLA break; }
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                INY
            }
            TYA
            CMP #'0'
            if (Z)
            {
                LDA NumH
                if (Z) { INX INX CPX #6 if (Z) { break; } continue; }
                LDA #'0'
            }
            PHX
            Serial.WriteChar();  // (which does not keep X)
            PLX
            INC NumH
            INX
            INX
            CPX #6
            if (Z) { break; }
        }
        LDA ZP.ACCL
        ORA #'0'
        Serial.WriteChar();
    }
}
