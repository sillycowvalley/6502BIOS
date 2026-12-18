unit OpCodes
{
    enum Arguments
    {
        None,  // 0
        Byte,  // 1
        Char,  // 2
        Word,  // 3
        Int,   // 4
        CharByte,      // 5: a local, then a byte (WRITEBL)
        CharChar,      // 6: two locals (ADDLL)
        CharCharByte,  // 7: two locals, then a byte or a label (BLELR, BGTLF)
        ByteByte,      // 8: two bytes (WAITPIN)
        CharCharCharByte, // 9: three locals, then a byte or a label (STEPLL)
    }
    
    enum OpCode
    {
        // System Operations (0x00-0x02)
        NOP      = 0x00,  // No operation (MUST be 0x00)
        HALT     = 0x02,  // Stop execution (return to BIOS)
        
        // Stack Operations - Immediates (0x04-0x12)
        PUSHB    = 0x04,  // Push 8-bit immediate
        PUSHB0   = 0x06,  // Push 8-bit 0 (optimized)
        PUSHB1   = 0x08,  // Push 8-bit 1 (optimized)
        PUSHW    = 0x0A,  // Push 16-bit immediate
        PUSHW0   = 0x0C,  // Push 16-bit 0 (optimized)
        PUSHW1   = 0x0E,  // Push 16-bit 1 (optimized)
        PUSHA    = 0x10,  // Push A register to stack
        PUSHC    = 0x12,  // Push carry flag (1 if set, 0 if clear)
        
        // Stack Operations - Manipulation (0x14-0x20)
        PUSHZ    = 0x14,  // Push zero flag (1 if set, 0 if clear)
        DUPB     = 0x16,  // Duplicate byte on TOS
        DUPW     = 0x18,  // Duplicate word on TOS
        DROPB    = 0x1A,  // Remove byte from TOS
        DROPW    = 0x1C,  // Remove word from TOS
        SWAPB    = 0x1E,  // Swap top two bytes
        SWAPW    = 0x20,  // Swap top two words
        
        // Arithmetic Operations (0x24-0x32)
        ADDB     = 0x24,  // Pop 2 bytes, push sum
        SUBB     = 0x26,  // Pop 2 bytes, push difference
        NEGB     = 0x28,  // Negate byte (2's complement)
        ADDW     = 0x2A,  // Pop 2 words, push sum
        SUBW     = 0x2C,  // Pop 2 words, push difference
        NEGW     = 0x2E,  // Negate word (2's complement)
        INCLB    = 0x30,  // Local variable 8-bit increment
        INCLW    = 0x32,  // Local variable 16-bit increment
        ADDLW    = 0x22,  // Pop word, add it to the local at BP+offset
        
        // Comparison Operations (0x34-0x42)
        EQB      = 0x34,  // Pop 2 bytes, push 1 if equal, 0 if not
        NEB      = 0x36,  // Pop 2 bytes, push 1 if not equal
        LTB      = 0x38,  // Pop 2 bytes, unsigned less than
        LEB      = 0x3A,  // Pop 2 bytes, unsigned less or equal
        EQW      = 0x3C,  // Pop 2 words, push 1 if equal, 0 if not
        NEW      = 0x3E,  // Pop 2 words, push 1 if not equal
        LTW      = 0x40,  // Pop 2 words, unsigned less than
        LEW      = 0x42,  // Pop 2 words, unsigned less or equal
        
        // Bitwise Operations (0x44-0x50)
        ANDB     = 0x44,  // Pop 2 bytes, push bitwise AND
        ORB      = 0x46,  // Pop 2 bytes, push bitwise OR
        XORB     = 0x48,  // Pop 2 bytes, push bitwise XOR
        NOTB     = 0x4A,  // Pop byte, push bitwise NOT
        XORW     = 0x4C,  // Pop 2 words, push bitwise XOR
        SHLW     = 0x4E,  // Shift word left by byte operand
        SHRW     = 0x50,  // Shift word right by byte operand
        
        // Zero Page Operations (0x54-0x62)
        PUSHZB   = 0x54,  // Push byte from ZP[offset]
        PUSHZW   = 0x56,  // Push word from ZP[offset]
        PUSHZQ   = 0x58,  // Push 32-bit from ZP[offset]
        POPZB    = 0x5A,  // Pop byte to ZP[offset]
        POPZW    = 0x5C,  // Pop word to ZP[offset]
        POPZQ    = 0x5E,  // Pop 32-bit to ZP[offset]
        POPA     = 0x60,  // Pop byte from stack to A register
        POPY     = 0x62,  // Pop byte from stack to Y register
        
        // Local Variable Operations (0x64-0x6E)
        PUSHLB   = 0x64,  // Push byte from BP+offset
        PUSHLW   = 0x66,  // Push word from BP+offset
        PUSHLQ   = 0x68,  // Push 32-bit from BP+offset
        POPLB    = 0x6A,  // Pop byte to BP+offset
        POPLW    = 0x6C,  // Pop word to BP+offset
        POPLQ    = 0x6E,  // Pop 32-bit to BP+offset
        
        // Global Variable Operations (0x70-0x76)
        PUSHGB   = 0x70,  // Push byte from globals+offset
        PUSHGW   = 0x72,  // Push word from globals+offset
        POPGB    = 0x74,  // Pop byte to globals+offset
        POPGW    = 0x76,  // Pop word to globals+offset
        
        // Compare and branch (0x78-0x7A): pop 2 words (NEXT, TOP), unsigned
        BLEWR    = 0x78,  // Branch backward if NEXT <= TOP
        BGTWF    = 0x7A,  // Branch forward if NEXT > TOP
        
        // Control Flow (0x7C-0x8A)
        BRAF     = 0x7C,  // Branch forward by byte (0-255)
        BRAR     = 0x7E,  // Branch backward by byte (0-255)
        BZF      = 0x80,  // Branch forward if Z flag set
        BZR      = 0x82,  // Branch backward if Z flag set
        BNZF     = 0x84,  // Branch forward if Z flag clear
        BNZR     = 0x86,  // Branch backward if Z flag clear
        CALL     = 0x88,  // Call function by ID
        RET      = 0x8A,  // Return from function
        
        // System Calls & Stack Frame (0x8C-0x94)
        SYSCALL  = 0x8C,  // Call BIOS function via X register
        SYSCALLX = 0x8E,  // Call BIOS function (fast version)
        ENTER    = 0x90,  // Push BP, set BP = SP, push zeros
        LEAVE    = 0x92,  // Pop BP (stack frame teardown)
        DUMP     = 0x94,  // Diagnostic stack dump
        
        // String/Data Operations (0x98-0x9E)
        PUSHD    = 0x98,  // Push string address (byte offset)
        PUSHD2   = 0x9A,  // Push string address (word offset)
        STRC     = 0x9C,  // Pop index, pop string, push char
        STRCMP   = 0x9E,  // Pop 2 strings, push 0xFF/0/1 (first < = > second)
        
        // Memory Operations (0xA0-0xA2)
        READB    = 0xA0,  // Pop address word, push byte
        WRITEB   = 0xA2,  // Pop byte, pop address word, write the byte
        READW    = 0xA4,  // Pop address word, push word
        WRITEW   = 0xA6,  // Pop word, pop address word, write the word (LSB first)
        
        // Data Section Array Access (0xA8-0xAA)
        PUSHDAX  = 0xA8,  // Push Data section Address + indeX (word index on stack)
        PUSHDAX2 = 0xAA,  // Push Data section Address + indeX*2 (word array)
        
        // Word Bitwise Operations (0xAC-0xAE)
        ANDW     = 0xAC,  // Pop 2 words, push bitwise AND
        ORW      = 0xAE,  // Pop 2 words, push bitwise OR
        
        // Word Arithmetic (0xB0-0xB4)
        MULW     = 0xB0,  // Pop 2 words, push product (unsigned)
        DIVW     = 0xB2,  // Pop 2 words, push quotient (unsigned)
        MODW     = 0xB4,  // Pop 2 words, push remainder (unsigned)
        
        // Signed word arithmetic (0xB8-0xBC): int, truncated toward zero
        MULI     = 0xB8,  // Pop 2 words, push product (the low 16 bits, as MULW)
        DIVI     = 0xBA,  // Pop 2 words, push quotient (signed)
        MODI     = 0xBC,  // Pop 2 words, push remainder (signed, the sign of the dividend)
        
        // Word Bitwise (0xB6)
        NOTW     = 0xB6,  // Pop word, push bitwise NOT
        
        // Extended Stack Operations (0xC0-0xC8)
        OVERW    = 0xC0,  // Duplicate second word on stack
        ROTW     = 0xC2,  // Rotate top 3 words
        ROTB     = 0xC4,  // Rotate top 3 bytes
        PICKW    = 0xC8,  // Pick nth word from stack (takes byte immediate)
        
        PUSHBP   = 0xCA,  // push 8 bit BP
        
        // Locals as pointers and operands (0xCC-0xD4)
        READBL   = 0xCC,  // Push the byte at the address in local[offset]
        WRITEBL  = 0xCE,  // Write an immediate byte to the address in local[offset]
        ADDLL    = 0xD0,  // local[dst] += local[src] (words)
        BLELR    = 0xD2,  // Branch backward if local[a] <= local[b] (words, unsigned)
        BGTLF    = 0xD4,  // Branch forward if local[a] > local[b] (words, unsigned)
        
        // Signed multiply and divide by a byte constant (0xD6-0xD8)
        MULIB    = 0xD6,  // Pop a word, push it * the byte operand (signed: PUSHW n, MULI)
        DIVIB    = 0xD8,  // Pop a word, push it / the byte operand (signed: PUSHW n, DIVI)
        
        // Tasks (0xDA-0xE4)
        START    = 0xDA,  // START id: a task at the function's start
        YIELD    = 0xDC,  // The next task that can run runs
        WAITMS   = 0xDE,  // Pop a word: this task waits that many ms
        WAITKEY  = 0xE0,  // This task waits for a key
        WAITPIN  = 0xE2,  // WAITPIN pin level: this task waits for the pin to read the level
        STOP     = 0xE4,  // This task ends (the program ends with the last)
        
        // Signed compares and sign-extend (0xE6-0xEA)
        LTI      = 0xE6,  // Pop 2 words, push 1 if NEXT < TOP (signed), else 0
        LEI      = 0xE8,  // Pop 2 words, push 1 if NEXT <= TOP (signed), else 0
        CHARW    = 0xEA,  // The char on top becomes an int (sign-extended)
        PUSHF    = 0xEC,  // Push the running function's address + byte (its own data)
        BEQWF    = 0xEE,  // Branch forward if NEXT == TOP (words, both popped): EQW and BNZF in one
        BNEWF    = 0xF0,  // Branch forward if NEXT != TOP (words, both popped): EQW and BZF in one
        NEXTLW   = 0xF2,  // local[i]++, then branch back if local[i] <= local[n] (words): INCLW and BLELR in one
        STEPLL   = 0xF4,  // local[i] += local[s], then branch back if local[i] <= local[n]: ADDLL and BLELR in one
        STLW     = 0xF6,  // local[offset] = the word on top, which stays: POPLW and PUSHLW of the same local in one
        PUSH2LW  = 0x96,  // Push local[a] then local[b] (words): two PUSHLW in one
        SQRW     = 0x52,  // The word on top squared (the low 16 bits, signed or not): DUPW and MULI in one
#ifdef DEMAND
        // vmd's own (never in a program, and vasm has no names for them): CALL, RET, START and PUSHF
        // when the program is too big for memory and its functions are read when called
        CALLD    = 0xF8,
        RETD     = 0xFA,
        STARTD   = 0xFC,
        PUSHFD   = 0xFE,
#endif
    }
    
    const byte[] opCodes = {
        // The most used first (counted over Samples and Tools): FindOpCode searches in this order
        OpCode.SYSCALL,  Arguments.Byte, 7, 'S','Y','S','C','A','L','L',         // SYSCALL + byte
        OpCode.POPZW,    Arguments.Byte, 5, 'P','O','P','Z','W',                 // POPZW + byte
        OpCode.PUSHB,    Arguments.Byte, 5, 'P','U','S','H','B',                 // PUSHB + byte
        OpCode.POPA,     Arguments.None, 4, 'P','O','P','A',                     // POPA
        OpCode.PUSHLB,   Arguments.Char, 6, 'P','U','S','H','L','B',             // PUSHLB + char
        OpCode.PUSHD,    Arguments.Byte, 5, 'P','U','S','H','D',                 // PUSHD + byte
        OpCode.PUSHLW,   Arguments.Char, 6, 'P','U','S','H','L','W',             // PUSHLW + char
        OpCode.PUSHW0,   Arguments.None, 6, 'P','U','S','H','W','0',             // PUSHW0
        OpCode.PUSHB0,   Arguments.None, 6, 'P','U','S','H','B','0',             // PUSHB0
        OpCode.PUSHZW,   Arguments.Byte, 6, 'P','U','S','H','Z','W',             // PUSHZW + byte
        OpCode.POPZQ,    Arguments.Byte, 5, 'P','O','P','Z','Q',                 // POPZQ + byte
        OpCode.POPLW,    Arguments.Char, 5, 'P','O','P','L','W',                 // POPLW + char
        OpCode.PUSHW,    Arguments.Word, 5, 'P','U','S','H','W',                 // PUSHW + word
        OpCode.POPLB,    Arguments.Char, 5, 'P','O','P','L','B',                 // POPLB + char
        OpCode.BZF,      Arguments.Byte, 3, 'B','Z','F',                         // BZF + byte
        OpCode.ADDW,     Arguments.None, 4, 'A','D','D','W',                     // ADDW
        OpCode.SYSCALLX, Arguments.Byte, 8, 'S','Y','S','C','A','L','L','X',     // SYSCALLX + byte
        OpCode.HALT,     Arguments.None, 4, 'H','A','L','T',                     // HALT
        OpCode.BNZF,     Arguments.Byte, 4, 'B','N','Z','F',                     // BNZF + byte
        OpCode.PUSHZQ,   Arguments.Byte, 6, 'P','U','S','H','Z','Q',             // PUSHZQ + byte
        OpCode.LEAVE,    Arguments.None, 5, 'L','E','A','V','E',                 // LEAVE
        OpCode.ENTER,    Arguments.Byte, 5, 'E','N','T','E','R',                 // ENTER + byte
        OpCode.CALL,     Arguments.Byte, 4, 'C','A','L','L',                     // CALL + byte
        OpCode.BRAR,     Arguments.Byte, 4, 'B','R','A','R',                     // BRAR + byte
        OpCode.POPZB,    Arguments.Byte, 5, 'P','O','P','Z','B',                 // POPZB + byte
        OpCode.DROPW,    Arguments.None, 5, 'D','R','O','P','W',                 // DROPW
        OpCode.PUSHB1,   Arguments.None, 6, 'P','U','S','H','B','1',             // PUSHB1
        OpCode.EQB,      Arguments.None, 3, 'E','Q','B',                         // EQB
        OpCode.RET,      Arguments.None, 3, 'R','E','T',                         // RET
        OpCode.INCLB,    Arguments.Char, 5, 'I','N','C','L','B',                 // INCLB + char
        OpCode.INCLW,    Arguments.Char, 5, 'I','N','C','L','W',                 // INCLW + char
        
        // The rest
        // System Operations (0x00-0x02)
        OpCode.NOP,      Arguments.None, 3, 'N','O','P',                         // NOP
        
        // Stack Operations - Immediates (0x04-0x12)
        OpCode.PUSHW1,   Arguments.None, 6, 'P','U','S','H','W','1',             // PUSHW1
        OpCode.PUSHA,    Arguments.None, 5, 'P','U','S','H','A',                 // PUSHA
        OpCode.PUSHC,    Arguments.None, 5, 'P','U','S','H','C',                 // PUSHC
        OpCode.PUSHBP,   Arguments.None, 6, 'P','U','S','H','B','P',             // PUSHBP
        
        // Stack Operations - Manipulation (0x14-0x20)
        OpCode.PUSHZ,    Arguments.None, 5, 'P','U','S','H','Z',                 // PUSHZ
        OpCode.DUPB,     Arguments.None, 4, 'D','U','P','B',                     // DUPB
        OpCode.DUPW,     Arguments.None, 4, 'D','U','P','W',                     // DUPW
        OpCode.DROPB,    Arguments.None, 5, 'D','R','O','P','B',                 // DROPB
        OpCode.SWAPB,    Arguments.None, 5, 'S','W','A','P','B',                 // SWAPB
        OpCode.SWAPW,    Arguments.None, 5, 'S','W','A','P','W',                 // SWAPW
        
        // Arithmetic Operations (0x24-0x32)
        OpCode.ADDB,     Arguments.None, 4, 'A','D','D','B',                     // ADDB
        OpCode.SUBB,     Arguments.None, 4, 'S','U','B','B',                     // SUBB
        OpCode.NEGB,     Arguments.None, 4, 'N','E','G','B',                     // NEGB
        OpCode.SUBW,     Arguments.None, 4, 'S','U','B','W',                     // SUBW
        OpCode.NEGW,     Arguments.None, 4, 'N','E','G','W',                     // NEGW
        OpCode.ADDLW,    Arguments.Char, 5, 'A','D','D','L','W',                 // ADDLW + char
        
        // Comparison Operations (0x34-0x42)
        OpCode.NEB,      Arguments.None, 3, 'N','E','B',                         // NEB
        OpCode.LTB,      Arguments.None, 3, 'L','T','B',                         // LTB
        OpCode.LEB,      Arguments.None, 3, 'L','E','B',                         // LEB
        OpCode.EQW,      Arguments.None, 3, 'E','Q','W',                         // EQW
        OpCode.NEW,      Arguments.None, 3, 'N','E','W',                         // NEW
        OpCode.LTW,      Arguments.None, 3, 'L','T','W',                         // LTW
        OpCode.LEW,      Arguments.None, 3, 'L','E','W',                         // LEW
        
        // Bitwise Operations (0x44-0x50)
        OpCode.ANDB,     Arguments.None, 4, 'A','N','D','B',                     // ANDB
        OpCode.ORB,      Arguments.None, 3, 'O','R','B',                         // ORB
        OpCode.XORB,     Arguments.None, 4, 'X','O','R','B',                     // XORB
        OpCode.NOTB,     Arguments.None, 4, 'N','O','T','B',                     // NOTB
        OpCode.XORW,     Arguments.None, 4, 'X','O','R','W',                     // XORW
        OpCode.SHLW,     Arguments.Byte, 4, 'S','H','L','W',                     // SHLW + byte
        OpCode.SHRW,     Arguments.Byte, 4, 'S','H','R','W',                     // SHRW + byte
        
        // Zero Page Operations (0x54-0x62)
        OpCode.PUSHZB,   Arguments.Byte, 6, 'P','U','S','H','Z','B',             // PUSHZB + byte
        OpCode.POPY,     Arguments.None, 4, 'P','O','P','Y',                     // POPY
        
        // Local Operations (0x64-0x6E)
        OpCode.PUSHLQ,   Arguments.Char, 6, 'P','U','S','H','L','Q',             // PUSHLQ + char
        OpCode.POPLQ,    Arguments.Char, 5, 'P','O','P','L','Q',                 // POPLQ + char
        
        // Global Operations (0x70-0x76)
        OpCode.PUSHGB,   Arguments.Byte, 6, 'P','U','S','H','G','B',             // PUSHGB + byte
        OpCode.PUSHGW,   Arguments.Byte, 6, 'P','U','S','H','G','W',             // PUSHGW + byte
        OpCode.POPGB,    Arguments.Byte, 5, 'P','O','P','G','B',                 // POPGB + byte
        OpCode.POPGW,    Arguments.Byte, 5, 'P','O','P','G','W',                 // POPGW + byte
        
        // Control Flow (0x7C-0x8A)
        OpCode.BRAF,     Arguments.Byte, 4, 'B','R','A','F',                     // BRAF + byte
        OpCode.BZR,      Arguments.Byte, 3, 'B','Z','R',                         // BZR + byte
        OpCode.BNZR,     Arguments.Byte, 4, 'B','N','Z','R',                     // BNZR + byte
        OpCode.BLEWR,    Arguments.Byte, 5, 'B','L','E','W','R',                 // BLEWR + byte
        OpCode.BGTWF,    Arguments.Byte, 5, 'B','G','T','W','F',                 // BGTWF + byte
        
        // System Calls & Stack Frame (0x8C-0x94)
        OpCode.DUMP,     Arguments.None, 4, 'D','U','M','P',                     // DUMP
        
        // String/Data Operations (0x98-0x9E)
        OpCode.PUSHD2,   Arguments.Word, 6, 'P','U','S','H','D','2',             // PUSHD2 + word
        OpCode.STRC,     Arguments.None, 4, 'S','T','R','C',                     // STRC
        OpCode.STRCMP,   Arguments.None, 6, 'S','T','R','C','M','P',             // STRCMP
        
        // Memory Operations (0xA0-0xA6)
        OpCode.READB,    Arguments.None, 5, 'R','E','A','D','B',                 // READB
        OpCode.WRITEB,   Arguments.None, 6, 'W','R','I','T','E','B',             // WRITEB
        OpCode.READW,    Arguments.None, 5, 'R','E','A','D','W',                 // READW
        OpCode.WRITEW,   Arguments.None, 6, 'W','R','I','T','E','W',             // WRITEW
        
        // Data Section Array Access (0xA8-0xAA)
        OpCode.PUSHDAX,  Arguments.Word, 7, 'P','U','S','H','D','A','X',         // PUSHDAX + word
        OpCode.PUSHDAX2, Arguments.Word, 8, 'P','U','S','H','D','A','X','2',     // PUSHDAX2 + word
        
        // Word Bitwise Operations (0xAC-0xAE)
        OpCode.ANDW,     Arguments.None, 4, 'A','N','D','W',                     // ANDW
        OpCode.ORW,      Arguments.None, 3, 'O','R','W',                         // ORW
        
        // Word Arithmetic (0xB0-0xB4)
        OpCode.MULW,     Arguments.None, 4, 'M','U','L','W',                     // MULW
        OpCode.DIVW,     Arguments.None, 4, 'D','I','V','W',                     // DIVW
        OpCode.MODW,     Arguments.None, 4, 'M','O','D','W',                     // MODW
        
        // Word Bitwise (0xB6)
        OpCode.NOTW,     Arguments.None, 4, 'N','O','T','W',                     // NOTW
        
        // Extended Stack Operations (0xC0-0xC8)
        OpCode.OVERW,    Arguments.None, 5, 'O','V','E','R','W',                 // OVERW
        OpCode.ROTW,     Arguments.None, 4, 'R','O','T','W',                     // ROTW
        OpCode.ROTB,     Arguments.None, 4, 'R','O','T','B',                     // ROTB
        OpCode.PICKW,    Arguments.Byte, 5, 'P','I','C','K','W',                 // PICKW + byte
        
        // Locals as pointers and operands (0xCC-0xD4)
        OpCode.READBL,   Arguments.Char,         6, 'R','E','A','D','B','L',     // READBL + char
        OpCode.WRITEBL,  Arguments.CharByte,     7, 'W','R','I','T','E','B','L', // WRITEBL + char + byte
        OpCode.ADDLL,    Arguments.CharChar,     5, 'A','D','D','L','L',         // ADDLL + char + char
        OpCode.BLELR,    Arguments.CharCharByte, 5, 'B','L','E','L','R',         // BLELR + char + char + byte
        OpCode.BGTLF,    Arguments.CharCharByte, 5, 'B','G','T','L','F',         // BGTLF + char + char + byte
        
        // Signed word arithmetic (0xB8-0xBC)
        OpCode.MULI,     Arguments.None,         4, 'M','U','L','I',             // MULI
        OpCode.DIVI,     Arguments.None,         4, 'D','I','V','I',             // DIVI
        OpCode.MODI,     Arguments.None,         4, 'M','O','D','I',             // MODI
        OpCode.MULIB,    Arguments.Byte,         5, 'M','U','L','I','B',         // MULIB + byte
        OpCode.DIVIB,    Arguments.Byte,         5, 'D','I','V','I','B',         // DIVIB + byte
        OpCode.START,    Arguments.Byte,         5, 'S','T','A','R','T',         // START + function
        OpCode.YIELD,    Arguments.None,         5, 'Y','I','E','L','D',         // YIELD
        OpCode.WAITMS,   Arguments.None,         6, 'W','A','I','T','M','S',     // WAITMS
        OpCode.WAITKEY,  Arguments.None,         7, 'W','A','I','T','K','E','Y', // WAITKEY
        OpCode.WAITPIN,  Arguments.ByteByte,     7, 'W','A','I','T','P','I','N', // WAITPIN + pin + level
        OpCode.STOP,     Arguments.None,         4, 'S','T','O','P',                 // STOP
        OpCode.LTI,      Arguments.None,         3, 'L','T','I',                     // LTI
        OpCode.LEI,      Arguments.None,         3, 'L','E','I',                     // LEI
        OpCode.CHARW,    Arguments.None,         5, 'C','H','A','R','W',         // CHARW
        OpCode.PUSHF,    Arguments.Byte,         5, 'P','U','S','H','F',         // PUSHF + byte
        OpCode.BEQWF,    Arguments.Byte,         5, 'B','E','Q','W','F',         // BEQWF + byte
        OpCode.BNEWF,    Arguments.Byte,         5, 'B','N','E','W','F',         // BNEWF + byte
        OpCode.NEXTLW,   Arguments.CharCharByte, 6, 'N','E','X','T','L','W',     // NEXTLW + i + n + byte
        OpCode.STEPLL,   Arguments.CharCharCharByte, 6, 'S','T','E','P','L','L', // STEPLL + i + s + n + byte
        OpCode.STLW,     Arguments.Char, 4, 'S','T','L','W',                     // STLW + char
        OpCode.PUSH2LW,  Arguments.CharChar, 7, 'P','U','S','H','2','L','W', // PUSH2LW + char + char
        OpCode.SQRW,     Arguments.None, 4, 'S','Q','R','W',                     // SQRW
        
        // End marker
        0xFF
    };
    
    // Input: STR points to the opcode name to find, A = its length
    // Output:
    //   C if found, NC if not
    //   OpCode in A
    //   Arguments in Y
    // Uses ACC, IDX, IDY. An entry's name starts at offset 3, so with IDY = STR - 3 one index Y
    // walks both names.
    FindOpCode()
    {
        STA ZP.ACCL          // the length
        CLC
        ADC #3
        STA ZP.ACCH          // Y at the end of the name
        SEC
        LDA ZP.STRL
        SBC #3
        STA ZP.IDYL
        LDA ZP.STRH
        SBC #0
        STA ZP.IDYH
        
        // Point IDX to start of opcode table
        LDA #(opCodes % 256)
        STA ZP.IDXL
        LDA #(opCodes / 256)
        STA ZP.IDXH
        
        loop
        {
            // Check for end marker
            LDA [ZP.IDX]
            CMP #0xFF
            if (Z) 
            { 
                CLC  // Not found
                break;
            }
            
            LDY #2
            LDA [ZP.IDX], Y  // Name length
            CMP ZP.ACCL
            if (Z)  // Lengths match, compare the names
            {
                INY
                loop
                {
                    LDA [ZP.IDX], Y
                    CMP [ZP.IDY], Y
                    if (NZ) { break; }  // Mismatch
                    INY
                    CPY ZP.ACCH
                    if (Z) { break; }   // Matched all characters
                }
                if (Z)
                {
                    LDY #1
                    LDA [ZP.IDX], Y  // Arguments
                    TAY
                    LDA [ZP.IDX]     // OpCode
                    SEC
                    break;
                }
                LDY #2
                LDA [ZP.IDX], Y  // Name length again
            }
            
            // Skip to the next entry: IDX += 3 + name length
            SEC
            ADC #2
            ADC ZP.IDXL          // C is clear: the length is small
            STA ZP.IDXL
            if (C)
            {
                INC ZP.IDXH
            }
        } // loop
    }
}

