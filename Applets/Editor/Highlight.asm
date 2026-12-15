unit Highlight
{
    // The Hopper editor he (Docs/HopperEditor.md): what edit's units need besides themselves when
    // they are built with HOPPER_EDIT. Hopper's words (src/Hopper6502.Hopper/Compiler/Lexer.cs)
    // and Hopper Assembly's (src/Hopper6502.Ui/Core/AsmClassifier.cs), the colours of the pieces of a line, the zero page the highlighter and the mouse use, and the
    // terminal's mouse reporting on and off.

    uses "../System/Print"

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

    MouseOn()
    {
        LDA #(mouseOn % 256)
        STA ZP.STRL
        LDA #(mouseOn / 256)
        STA ZP.STRH
        Print.String();
    }

    MouseOff()
    {
        LDA #(mouseOff % 256)
        STA ZP.STRL
        LDA #(mouseOff / 256)
        STA ZP.STRH
        Print.String();
    }
}
