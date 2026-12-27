unit AZ
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // The board assembler's zero page (0x5C-0xDF) and fixed RAM (0xCA00-0xD9FF).
    //
    // Memory: the program at 0x0B00; then the arena, one block from the heap: tokens grow up
    // from its start (tokW), names and declarations grow down from 0xCA00 (symTop). The fixed
    // buffers below sit at 0xCA00-0xD9FF, inside the same block (asm allocates every free byte
    // when it starts). They stay below 0xDA00: the last 1.5 KB before the BIOS is for the screen's driver
    // (Docs/MemoryMap.md).

    // ---- zero page ----
    const byte noImg    = 0x5C;     // not 0: pre-built units are not used (Driver.NoImages)
    const byte run      = 0x5D;     // not 0 with -r: run the program once it is made
    const byte symTop1  = 0x5E;     // symTop before pass 1's declarations (2)
    const byte tok      = 0x60;     // token cursor (read)
    const byte tokL     = 0x60;
    const byte tokH     = 0x61;
    const byte tokW     = 0x62;     // token store's end (write)
    const byte tokWL    = 0x62;
    const byte tokWH    = 0x63;
    const byte symTop   = 0x64;     // lowest byte of the name and declaration area
    const byte symTopL  = 0x64;
    const byte symTopH  = 0x65;
    const byte p        = 0x66;     // scratch pointers
    const byte pL       = 0x66;
    const byte pH       = 0x67;
    const byte q        = 0x68;
    const byte qL       = 0x68;
    const byte qH       = 0x69;
    const byte r        = 0x6A;
    const byte rL       = 0x6A;
    const byte rH       = 0x6B;
    const byte unit     = 0x6C;     // the current unit's declaration
    const byte unitL    = 0x6C;
    const byte unitH    = 0x6D;
    const byte pc       = 0x6E;     // the address being compiled (0-based while sizing a method)
    const byte pcL      = 0x6E;
    const byte pcH      = 0x6F;
    const byte pass     = 0x70;     // Gen.Sizing or Gen.Emitting
    const byte line     = 0x71;     // the source line (for messages)
    const byte lineL    = 0x71;
    const byte lineH    = 0x72;
    const byte file     = 0x73;     // the source file's index
    const byte nLabels  = 0x74;     // labels in the method being compiled
    const byte nBranch  = 0x75;     // branches and jumps in the method being compiled
    const byte changed  = 0x76;     // a branch grew in this pass
    const byte vflags   = 0x77;     // the last value: bit 0 = it uses an address (method or data)
    const byte vsp      = 0x78;     // value stack: entries in use
    const byte rdEnd    = 0x79;     // the end of the chunk in FileDataBuffer (0: 256 bytes)
    const byte rdEmpty  = 0x7A;     // not 0 once the chunk is used up
    const byte rdPos    = 0x7B;     // next byte in FileDataBuffer
    const byte rdChunks = 0x7C;     // chunks read from the file so far
    const byte rdChunksL= 0x7C;
    const byte rdChunksH= 0x7D;
    const byte lineLen  = 0x7E;     // characters in lineBuf
    const byte linePos  = 0x7F;     // next character in lineBuf
    const byte inComment= 0x80;     // inside /* */
    const byte active   = 0x81;     // the current #if branch is on
    const byte condSP   = 0x82;     // #if nesting
    const byte pendNL   = 0x83;     // lines not yet marked in the token store
    const byte hash     = 0x84;
    const byte len      = 0x85;
    const byte val      = 0x86;     // a 32-bit value
    const byte val0     = 0x86;
    const byte val1     = 0x87;
    const byte val2     = 0x88;
    const byte val3     = 0x89;
    const byte name     = 0x8A;     // a name entry
    const byte nameL    = 0x8A;
    const byte nameH    = 0x8B;
    const byte decl     = 0x8C;     // a declaration
    const byte declL    = 0x8C;
    const byte declH    = 0x8D;
    const byte method   = 0x8E;     // the method being compiled
    const byte methodL  = 0x8E;
    const byte methodH  = 0x8F;
    const byte nUsedM   = 0x90;     // methods to assemble
    const byte nUsedD   = 0x91;     // data to place
    const byte outLen   = 0x92;     // bytes waiting in outBuf
    const byte depth    = 0x93;     // block depth in the method
    const byte loopSP   = 0x94;     // loops open in the method
    const byte nFiles   = 0x95;
    const byte nUser    = 0x96;     // user labels in the method
    const byte mode     = 0x97;     // addressing mode
    const byte opRec    = 0x98;     // the mnemonic's opcode record
    const byte opRecL   = 0x98;
    const byte opRecH   = 0x99;
    const byte opcode   = 0x9A;
    const byte kind     = 0x9B;
    const byte addr     = 0x9C;     // layout address
    const byte addrL    = 0x9C;
    const byte addrH    = 0x9D;
    const byte s        = 0x9E;     // a saved token position
    const byte sL       = 0x9E;
    const byte sH       = 0x9F;
    const byte t0       = 0xA0;     // scratch bytes
    const byte t1       = 0xA1;
    const byte t2       = 0xA2;
    const byte t3       = 0xA3;
    const byte zpv      = 0xA4;     // a bit branch's zero page byte
    const byte inlineD  = 0xA5;     // inline depth
    const byte braSerial= 0xA6;     // the branch's number
    const byte target   = 0xA7;     // a branch's label
    const byte argPath  = 0xA8;     // the source path argument
    const byte argPathL = 0xA8;
    const byte argPathH = 0xA9;
    const byte outPath  = 0xAA;     // the output path argument (0: from the source)
    const byte outPathL = 0xAA;
    const byte outPathH = 0xAB;
    const byte progUnit = 0xAC;     // the program's unit declaration
    const byte progUnitL= 0xAC;
    const byte progUnitH= 0xAD;
    const byte endAddr  = 0xAE;     // where the image ends
    const byte endAddrL = 0xAE;
    const byte endAddrH = 0xAF;
    const byte eval     = 0xB0;     // evaluating: 0 = values, 1 = only skip the expression
    const byte cflags   = 0xB1;     // the current unit's file during declarations
    const byte savedTok = 0xB2;     // 2 bytes
    const byte savedTokL= 0xB2;
    const byte savedTokH= 0xB3;
    const byte fileTop  = 0xB4;     // the file being read: its index
    const byte totalL   = 0xB5;     // bytes written to the output
    const byte totalH   = 0xB6;
    const byte base     = 0xB7;     // the token store's start (the arena's start)
    const byte baseL    = 0xB7;
    const byte baseH    = 0xB8;
    const byte savedSP  = 0xB9;     // the stack pointer when asm started (Driver.Stop)
    const byte userLab  = 0xBA;     // a label's number while it is looked up
    const byte nodes    = 0xBB;     // instructions emitted in the method (counted for 'switch')
    const byte lastCall = 0xBC;     // the last one was a JSR
    const byte kwi      = 0xBD;     // a keyword number being tried
    const byte isJmp    = 0xBE;     // the instruction is JMP
    const byte isBra    = 0xBF;     // the instruction is BRA
    const byte index    = 0xC0;     // an operand's index register: 0, 1 X, 2 Y
    const byte neg      = 0xC1;     // a written branch offset is negative
    const byte bitBr    = 0xC2;     // the branch is BBR/BBS (its zero page byte in zpv)
    const byte pk       = 0xC3;     // Store.PeekKind: the token cursor kept
    const byte pkL      = 0xC3;
    const byte pkH      = 0xC4;
    const byte rdSkip   = 0xC5;     // the line read so far is a // comment: nothing of it is kept
    const byte opDig    = 0xC6;     // n x 16 for BBRn ... SMBn (Names.Mnemonic)
    const byte w0       = 0xC7;     // Expr's * / %: the multiplier, the dividend and the quotient (4)
    const byte w4       = 0xCB;     // the multiplicand, the divisor (4)
    const byte w8       = 0xCF;     // the remainder (4)
    const byte w12      = 0xD3;     // scratch (4)
    const byte wSign    = 0xD7;     // bit 7: the dividend's sign
    const byte wQSign   = 0xD8;     // bit 7: the quotient's sign
    const byte fMode    = 0xD9;     // the read: 0 the one pass, 1 pass 1, 2 pass 2 (Driver.Build)
    const byte fDepth   = 0xDA;     // braces open in the file
    const byte fBody    = 0xDB;     // braces open in a method's body (0: not in one)
    const byte fDrop    = 0xDC;     // in the body: 0 keep, 1 names only (pass 1), 2 nothing
    const byte fParen   = 0xDD;     // a ')' (a method's) came last in the unit
    const byte owner    = 0xDE;     // the last name in the unit (the method's, at its body)
    const byte ownerL   = 0xDE;
    const byte ownerH   = 0xDF;

    // ---- fixed RAM ----
    const uint ramStart   = 0xCA00;
#ifdef MKU
    const uint symStart   = 0xB800; // names and declarations grow down from here (mku: Writer's RAM above)
#else
    const uint symStart   = 0xCA00; // names and declarations grow down from here
#endif
    const uint lineBuf    = 0xCA00; // a source line (256)
    const uint outBuf     = 0xCB00; // output bytes on the way to the file (256)
    const uint pathBuf    = 0xCC00; // a path being built (128)
    const uint pathBuf2   = 0xCC80; // the including file's path (128)
    const uint condStack  = 0xCD00; // #if: per level bit 0 active, bit 1 taken, bit 2 parent active (64)
    const uint loopCont   = 0xCD40; // per open loop: its continue label (16)
    const uint loopBreak  = 0xCD50; // and its break label (16)
    const uint userId     = 0xCD60; // a method's own labels (64; Gen.userLabel): label number;
                                    // name entry in userName, userNameH (in 0xD480-0xD4FF)
    const uint drop       = 0xCDA0; // not 0 with -d: the source is deleted once the program is made
                                    // 0xCDA1-0xCDBF: free
    const uint fileLo     = 0xCDC0; // each file's path (name entry): 32 files
    const uint fileHi     = 0xCDE0;
    const uint labelLo    = 0xCE00; // each label's address (256 labels a method)
    const uint labelHi    = 0xCF00;
    const uint names      = 0xCE00; // while an image loads: its names' entries (2 bytes each, 512)
    const uint depTab     = 0xD200; // while an image loads: the units it depends on (path, 0, size,
                                    // A, B; an empty path ends them)
    const uint brFromLo   = 0xD000; // each short branch: the address it branches from
    const uint brFromHi   = 0xD100;
    const uint brLabel    = 0xD200; // its label
    const uint brLong     = 0xD300; // not 0 once it is long (kept between the passes of one method)
    const uint vstack0    = 0xD400; // value stack, byte planes (32 entries)
    const uint vstack1    = 0xD420;
    const uint vstack2    = 0xD440;
    const uint vstack3    = 0xD460;
    const uint userName   = 0xD480; // a method's own labels' name entries (64 x 2)
    const uint userNameH  = 0xD4C0;
    const uint usedMLo    = 0xD500; // methods to assemble, in order of first use, from index 0 up;
    const uint usedMHi    = 0xD600; // data to place, in order of first use, from index 255 down
                                    // (Gen.dataDecl): 256 in all
    const uint bucketLo   = 0xD700; // name hash buckets (256)
    const uint bucketHi   = 0xD800;
    const uint keywords   = 0xD900; // the keywords' name entries (2 bytes each, see Names)
    const uint fileUnitLo = 0xD980; // each file's unit (its Unit declaration): 32 files
    const uint fileUnitHi = 0xD9A0;
                                    // 0xD9F0-0xD9FF: Opt's variables
}
