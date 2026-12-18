// giblc: Gordon Henderson's GIBL (release 4) in C, for the board's cc. A port of gibl.asm
// (Applets/GIBL/gibl.asm, his ca65 source in Hopper Assembly) that runs his IL: the same IL
// table, with each IL word naming a handler by its number (C has no function pointers) where
// gibl.asm names its address, and one C function for each of his machine-code routines, in
// his order. Same output, same errors, his quirks kept (Applets/GIBL/Docs/GIBL.md).
//
// gibl is Copyright (c) 2023 by Gordon Henderson, distributed under a "Source Available"
// licence: Applets/GIBL/LICENSE. It is NOT Open source and must not be treated as such.
//
//   giblc          the > prompt
//   giblc NAME     types NAME in (NAME.bas if it has no dot), RUN, back to the shell
//
// Not in C: CALL (no way to run machine code) does nothing, and DIR (the runtime cannot list a
// folder) lists nothing.

// error codes (error.h)
const int eSTMT = 0;
const int eCHAR = 1;
const int eSNTX = 2;
const int eVALU = 3;
const int eEND  = 4;
const int eNOGO = 5;
const int eRTRN = 6;
const int eNEST = 7;
const int eNEXT = 8;
const int eFOR  = 9;
const int eDIV0 = 10;
const int eBRK  = 11;
const int eUNTL = 12;
const int eBAD  = 13;
const int eFILE = 14;

// his error messages: the top bit set on each one's last character
const char* errorMsgs = {
    'S', 'T', 'M', 212,
    'C', 'H', 'A', 210,
    'S', 'N', 'T', 216,
    'V', 'A', 'L', 213,
    'E', 'N', 196,
    'N', 'O', 'G', 207,
    'R', 'T', 'R', 206,
    'N', 'E', 'S', 212,
    'N', 'E', 'X', 212,
    'F', 'O', 210,
    'D', 'I', 'V', 176,
    'B', 'R', 203,
    'U', 'N', 'T', 204,
    'B', 'A', 196,
    'F', 'I', 'L', 197
};

// The IL program (his il.s, as gibl.asm has it): two bytes an IL word, low first; the top three
// bits of the high byte are testBit (0x20), jmpBit (0x40) and callBit (0x80); the rest is an
// offset in il for an IL jump, call or test, or a handler's number (ml) for a machine-code call.
const char* il = {
    //********************************************************************************
    //* The I.L. program.
    //*	Based on the NIBL one with many tweaks by me.
    //********************************************************************************
    // ilBegin: do clear,newProg ; And fall into ...
    // ilBegin: 0
        1, 0, 2, 0,
    // Start of the interpreter loop. This is interactive mode
    // ilStart: do newLine
    // ilStart: 4
        3, 0,
    // prompt: do doGetLine
    // prompt: 6
        4, 0,
    // testCR prmpt1 ; Empty line?
        13, 32, 141,
    // jump prompt ; ... loop back if-so.
        6, 64,
    // prmpt1: tNum tryList ; Start with a number?
    // prmpt1: 13
        5, 0, 27, 0,
    // do saveCursor,popAE,findLine,editor ; ... Insert the line
        6, 0, 7, 0, 8, 0, 9, 0,
    // jump prompt
        6, 64,
    // Now check for interactive commands
    // tryList: tStr tryRun, "LIST" ; List entire program.
    // tryList: 27
        103, 32, 76, 73, 83, 212,
    // do resetCursor
        10, 0,
    // do listProg
        11, 0,
    // jump ilStart
        4, 64,
    // tryClear: tStr tryNew, "CLEAR" ; Clear variables, etc.
    // tryClear: 39
        52, 32, 67, 76, 69, 65, 210,
    // do stmtDone,clear,stmtNext
        12, 0, 1, 0, 13, 0,
    // tryNew: tStr tryOld, "NEW" ; Newk it all
    // tryNew: 52
        61, 32, 78, 69, 215,
    // do newProg,stmtNext
        2, 0, 13, 0,
    // tryOld: tStr tryDir, "OLD" ; What's old is new again...
    // tryOld: 61
        70, 32, 79, 76, 196,
    // do oldProg,stmtNext
        14, 0, 13, 0,
    // tryDir: tStr tryLoad, "DIR" ; Directory
    // tryDir: 70
        79, 32, 68, 73, 210,
    // do doDir,stmtNext
        15, 0, 13, 0,
    // tryLoad: tStr trySave, "LD" ; LoaD
    // tryLoad: 79
        91, 32, 76, 196,
    // tNum synErr
        16, 0,
    // do doLd,stmtDone,oldProg,stmtNext
    // (port: no oldProg: LD types the file in, as text, so there is nothing for OLD to check)
        17, 0, 12, 0, 13, 0,
    // trySave: tStr ilStatement, "SV" ; SaVe
    // trySave: 91
        112, 32, 83, 214,
    // tNum synErr
        16, 0,
    // do doSv,stmtDone,stmtNext
        18, 0, 12, 0, 13, 0,
    // tryRun: tStr tryClear, "RUN" ; Run a program
    // tryRun: 103
        39, 32, 82, 85, 206,
    // do clear,progStart
        1, 0, 19, 0,
    //jump	ilStatement			; Fall into ...
    // ilStatement:
    //	Program statements - interactive or command
    // ilStatement: tStr tryLet, "LET" ; Optional LET
    // ilStatement: 112
        117, 32, 76, 69, 212,
    // tryLet: tVar tryPokeByte ; If not a variable then carry on
    // tryLet: 117
        20, 0, 132, 0,
    // tStr synErr, "=" ; ... else variable assignment.
        43, 34, 189,
    // call relExp
        45, 130,
    // do storeV,stmtDone,stmtNext
        21, 0, 12, 0, 13, 0,
    // tryPokeByte: tStr tryPokeWord, "?"
    // tryPokeByte: 132
        148, 32, 191,
    // call factor
        184, 130,
    // tStr synErr, "="
        43, 34, 189,
    // call relExp
        45, 130,
    // do pokeByte,stmtDone,stmtNext
        22, 0, 12, 0, 13, 0,
    // tryPokeWord: tStr tryIF, "!"
    // tryPokeWord: 148
        164, 32, 161,
    // call factor
        184, 130,
    // tStr synErr, "="
        43, 34, 189,
    // call relExp
        45, 130,
    // do pokeWord,stmtDone,stmtNext
        23, 0, 12, 0, 13, 0,
    // tryIF: tStr tryUntil, "IF"
    // tryIF: 164
        182, 32, 73, 198,
    // call relExp
        45, 130,
    // tStr tryIf1, "THEN" ; Optional THEN
        176, 32, 84, 72, 69, 206,
    // tryIf1: do popAE,doIF
    // tryIf1: 176
        7, 0, 24, 0,
    // jump ilStatement
        112, 64,
    // tryUntil: tStr tryDo, "UNTIL"
    // tryUntil: 182
        201, 32, 85, 78, 84, 73, 204,
    // do runMode ; Run-time only
        25, 0,
    // call relExp
        45, 130,
    // do stmtDone,popAE,until,stmtNext
        12, 0, 7, 0, 26, 0, 13, 0,
    // tryDo: tStr tryGoto, "DO"
    // tryDo: 201
        213, 32, 68, 207,
    // do runMode,stmtDone,saveDo,stmtNext
        25, 0, 12, 0, 27, 0, 13, 0,
    // tryGoto: tStr tryReturn, "GO" ; Start looking for GO
    // tryGoto: 213
        246, 32, 71, 207,
    // tStr tryGosub, "TO" ; ... then TO or
        227, 32, 84, 207,
    // call relExp
        45, 130,
    // do stmtDone
        12, 0,
    // jump gosCmn
        238, 64,
    // tryGosub: tStr synErr, "SUB" ; ... SUB
    // tryGosub: 227
        43, 34, 83, 85, 194,
    // call relExp
        45, 130,
    // do stmtDone,saveSub
        12, 0, 28, 0,
    // gosCmn: do popAE,findLine,doGoto,stmtNext ; Common code for GOTO and GOSUB
    // gosCmn: 238
        7, 0, 8, 0, 29, 0, 13, 0,
    // tryReturn: tStr tryNext, "RETURN" ; Return from subroutine
    // tryReturn: 246
        4, 33, 82, 69, 84, 85, 82, 206,
    // do stmtDone,returnSub,stmtNext
        12, 0, 30, 0, 13, 0,
    // tryNext: tStr tryFor, "NEXT" ; Setup NEXT statement
    // tryNext: 260
        28, 33, 78, 69, 88, 212,
    // do runMode ; ... Only when running
        25, 0,
    // tVar synErr ; Need a variable: NEXT I
        20, 0, 43, 2,
    // do stmtDone,nextV ; First part of NEXT
        12, 0, 31, 0,
    // call gtrOP ; Test greater than
        87, 130,
    // do popAE, nextV1,stmtNext ; 2nd part of NEXT
        7, 0, 32, 0, 13, 0,
    // tryFor: tStr trySetRnd, "FOR" ; Setup for the FOR loop
    // tryFor: 284
        70, 33, 70, 79, 210,
    // do runMode ; ... Only when running
        25, 0,
    // tVar synErr ; Start
        20, 0, 43, 2,
    // tStr synErr, "=" ; =
        43, 34, 189,
    // call relExp ; Value
        45, 130,
    // tStr synErr, "TO" ; TO
        43, 34, 84, 207,
    // call relExp ; Limit
        45, 130,
    // tStr forStep1, "STEP" ; STEP - if not preset then ...
        60, 33, 83, 84, 69, 208,
    // call relExp
        45, 130,
    // jump tryFor2
        62, 65,
    // forStep1: do push1 ; ... load 1
    // forStep1: 316
        33, 0,
    // tryFor2: do stmtDone,saveFor,storeV,stmtNext
    // tryFor2: 318
        12, 0, 34, 0, 21, 0, 13, 0,
    // trySetRnd: tStr tryDollar, "RND" ; RND = ... Seed the PRNG
    // trySetRnd: 326
        88, 33, 82, 78, 196,
    // tStr synErr, "="
        43, 34, 189,
    // call relExp
        45, 130,
    // do stmtDone,popAE,seedRnd,stmtNext
        12, 0, 7, 0, 35, 0, 13, 0,
    // tryDollar: tStr tryPrint, "$" ; $ factor = "string" ...
    // tryDollar: 344
        116, 33, 164,
    // call factor
        184, 130,
    // tStr synErr, "="
        43, 34, 189,
    // tStr tryDollar1, "\""
        105, 33, 162,
    // do popAE,putString
        7, 0, 36, 0,
    // jump tryDollar2
        112, 65,
    // tryDollar1: tStr synErr, "$" ; ... or = $ factor
    // tryDollar1: 361
        43, 34, 164,
    // call factor
        184, 130,
    // do moveString
        37, 0,
    // tryDollar2: do stmtDone,stmtNext
    // tryDollar2: 368
        12, 0, 13, 0,
    // Printing stuff
    // tryPrint: tStr tryVDU, "PR" ; PRINT can be shortened to PR
    // tryPrint: 372
        176, 33, 80, 210,
    // tStr tryPrint1, "INT"
        125, 33, 73, 78, 212,
    // tryPrint1: tStr tryPrint2, "\"" ; String?
    // tryPrint1: 381
        132, 33, 162,
    // do pStringP
        38, 0,
    // jump prComma
        160, 65,
    // tryPrint2: tStr tryPrint3, "$" ; $ factor?
    // tryPrint2: 388
        143, 33, 164,
    // call factor
        184, 130,
    // do popAE,pStringV
        7, 0, 39, 0,
    // jump prComma
        160, 65,
    // tryPrint3: tStr tryPrint3a, "~" ; Print as Hex?
    // tryPrint3: 399
        154, 33, 254,
    // call relExp
        45, 130,
    // do popAE,pHex
        7, 0, 40, 0,
    // jump prComma
        160, 65,
    //tryPrint3a:	tStr	tryPrint4,	"@"			; VDU?
    //		call	relExp
    //		do	popAE,vdu
    //		jump	prComma
    // tryPrint3a:
    // tryPrint3a: 410
    // tryPrint4: call relExp ; Printing as decimal
    // tryPrint4: 410
        45, 130,
    // do popAE,pDec
        7, 0, 41, 0,
    // prComma: tStr tryPrint5, "," ; Comma separates items
    // prComma: 416
        165, 33, 172,
    // jump tryPrint1 ; Keep going
        125, 65,
    // tryPrint5: tStr tryPrint6, ";" ; Semicolon only at end
    // tryPrint5: 421
        170, 33, 187,
    // jump printDone
        172, 65,
    // tryPrint6: do newLine
    // tryPrint6: 426
        3, 0,
    // printDone: do stmtDone,stmtNext
    // printDone: 428
        12, 0, 13, 0,
    // tryVDU: tStr tryInput, "VDU" ; VDU expr [, expr ...]
    // tryVDU: 432
        196, 33, 86, 68, 213,
    // tryVDU1: call relExp
    // tryVDU1: 437
        45, 130,
    // do popAE,vdu
        7, 0, 42, 0,
    // vduComma: tStr vduDone, ","
    // vduComma: 443
        192, 33, 172,
    // jump tryVDU1
        181, 65,
    // vduDone: do stmtDone,stmtNext
    // vduDone: 448
        12, 0, 13, 0,
    // Input stuff
    //	Single variable at a time input
    // tryInput: tStr tryEnd, "INPUT"
    // tryInput: 452
        247, 33, 73, 78, 80, 85, 212,
    // do runMode ; Only in run mode.
        25, 0,
    // tVar tryInput2 ; Ordinary variable?
        20, 0, 228, 1,
    // do saveCursor
        6, 0,
    // tryInput0: do doGetLine
    // tryInput0: 467
        4, 0,
    // testCR tryInput1
        218, 33, 141,
    // jump tryInput0
        211, 65,
    // tryInput1: call relExp
    // tryInput1: 474
        45, 130,
    // do storeV,restoreCursor,stmtDone,stmtNext
        21, 0, 43, 0, 12, 0, 13, 0,
    // tryInput2: tStr synErr, "$" ; String variable?
    // tryInput2: 484
        43, 34, 164,
    // call factor
        184, 130,
    // do saveCursor,doGetLine,popAE,iString,restoreCursor,stmtDone,stmtNext
        6, 0, 4, 0, 7, 0, 44, 0, 43, 0, 12, 0, 13, 0,
    // tryEnd: tStr tryCall, "END"
    // tryEnd: 503
        0, 34, 69, 78, 196,
    // do stmtDone,progFin
        12, 0, 45, 0,
    // tryCall: tStr tryRem, "CALL"
    // tryCall: 512
        16, 34, 67, 65, 76, 204,
    // call factor
        184, 130,
    // do popAE,callML,stmtDone,stmtNext
        7, 0, 46, 0, 12, 0, 13, 0,
    // tryRem: tStr :+, "REM" ; Remarkable
    // tryRem: 528
        25, 34, 82, 69, 205,
    // do comment,stmtNext
        47, 0, 13, 0,
    // tryChain: tStr :+, "CH" ; Load and Run ...
    // tryChain: 537
        43, 34, 67, 200,
    // tNum synErr
        16, 0,
    // do doLd,stmtDone
    // (port: doCh types the file in, then RUN; stmtNext goes back to the prompt for that,
    //	so ilDoRun below, his SXB's auto-run entry, is not reached)
        48, 0, 12, 0, 13, 0,
    // ilDoRun: do oldProg ; Auto-Run entry
    // ilDoRun: 549
        14, 0,
    // do progStart
        19, 0,
    // jump ilStatement
        112, 64,
    // synErr: do syntaxErr ; Doesn't return
    // synErr: 555
        49, 0,
    // relExp:
    //	Relational operators - compares.
    //	Note that each one does an automatic ilReturn to save space/time...
    // relExp: call expr ; Evaluate expression
    // relExp: 557
        89, 130,
    // tStr rel1, "="
        54, 34, 189,
    // call expr
        89, 130,
    // do EQ ; ... with auto-return
        50, 0,
    // rel1: tStr rel4, "<"
    // rel1: 566
        75, 34, 188,
    // tStr rel2, "="
        64, 34, 189,
    // call expr
        89, 130,
    // do LEQ
        51, 0,
    // rel2: tStr rel3, ">"
    // rel2: 576
        71, 34, 190,
    // call expr
        89, 130,
    // do NEQ
        52, 0,
    // rel3: call expr
    // rel3: 583
        89, 130,
    // do LSS
        53, 0,
    // rel4: tStr retExp, ">"
    // rel4: 587
        142, 34, 190,
    // tStr rel5, "="
        85, 34, 189,
    // call expr
        89, 130,
    // do GEQ
        54, 0,
    // rel5: call expr
    // rel5: 597
        89, 130,
    // gtrOP: do GTR ; Auto-return - Enter here in FOR processing
    // gtrOP: 599
        55, 0,
    // expr:
    //	Arithmetic expressions
    // expr: tStr EX1, "-"
    // expr: 601
        98, 34, 173,
    // call term
        144, 130,
    // do NEG
        56, 0,
    // jump EX3
        103, 66,
    // EX1: tStr EX2, "+"
    // EX1: 610
        101, 34, 171,
    // EX2: call term
    // EX2: 613
        144, 130,
    // EX3: tStr EX4, "+"
    // EX3: 615
        112, 34, 171,
    // call term
        144, 130,
    // do ADD
        57, 0,
    // jump EX3
        103, 66,
    // EX4: tStr tryOR, "-"
    // EX4: 624
        121, 34, 173,
    // call term
        144, 130,
    // do SUB
        58, 0,
    // jump EX3
        103, 66,
    // tryOR: tStr tryEOR, "OR"
    // tryOR: 633
        131, 34, 79, 210,
    // call term
        144, 130,
    // do orOP
        59, 0,
    // jump EX3
        103, 66,
    // tryEOR: tStr retExp, "EOR"
    // tryEOR: 643
        142, 34, 69, 79, 210,
    // call term
        144, 130,
    // do eorOP
        60, 0,
    // jump EX3
        103, 66,
    // retExp: do ilReturn
    // retExp: 654
        61, 0,
    // term:
    //	? higher precidence expressions
    // term: call factor
    // term: 656
        184, 130,
    // t1: tStr tryDiv, "*"
    // t1: 658
        155, 34, 170,
    // call factor
        184, 130,
    // do MUL
        62, 0,
    // jump t1
        146, 66,
    // tryDiv: tStr tryMod, "/"
    // tryDiv: 667
        164, 34, 175,
    // call factor
        184, 130,
    // do DIV
        63, 0,
    // jump t1
        146, 66,
    // tryMod: tStr tryAND, "%"
    // tryMod: 676
        173, 34, 165,
    // call factor
        184, 130,
    // do MOD
        64, 0,
    // jump t1
        146, 66,
    // tryAND: tStr retExp, "AND"
    // tryAND: 685
        142, 34, 65, 78, 196,
    // call factor
        184, 130,
    // do andOP
        65, 0,
    // jump t1
        146, 66,
    // factor:
    //	Moves a value to the stack - variable, constant, system variable, etc.
    //	May call itself recursively.
    // factor: tVar tryNum ; See if its a variable
    // factor: 696
        20, 0, 192, 2,
    // do loadV,ilReturn
        66, 0, 61, 0,
    // tryNum: tNum tryHexNum
    // tryNum: 704
        5, 0, 198, 2,
    // do ilReturn
        61, 0,
    // tryHexNum: tStr tryBraCet, "&" ; Hex?
    // tryHexNum: 710
        205, 34, 166,
    // do getHex,ilReturn
        67, 0, 61, 0,
    // tryBraCet: tStr tryPeekB, "(" ; Brackets?
    // tryBraCet: 717
        215, 34, 168,
    // call relExp
        45, 130,
    // tStr synErr, ")" ; Must match...
        43, 34, 169,
    // do ilReturn
        61, 0,
    // tryPeekB: tStr tryPeekW, "?"
    // tryPeekB: 727
        224, 34, 191,
    // call factor
        184, 130,
    // do peekByte,ilReturn
        68, 0, 61, 0,
    // tryPeekW: tStr tryNot, "!"
    // tryPeekW: 736
        233, 34, 161,
    // call factor
        184, 130,
    // do peekWord,ilReturn
        69, 0, 61, 0,
    // tryNot: tStr tryGetChar, "NOT"
    // tryNot: 745
        244, 34, 78, 79, 212,
    // call factor
        184, 130,
    // do notOP,ilReturn
        70, 0, 61, 0,
    // tryGetChar: tStr tryGetTop, "GET" ; Get single character from keyboard
    // tryGetChar: 756
        253, 34, 71, 69, 212,
    // do doGetChar,ilReturn
        71, 0, 61, 0,
    // tryGetTop: tStr tryGetPage, "TOP" ; Get start of free RAM
    // tryGetTop: 765
        6, 35, 84, 79, 208,
    // do getTop,ilReturn
        72, 0, 61, 0,
    // tryGetPage: tStr tryGetRnd, "PAGE" ; Get start of program RAM
    // tryGetPage: 774
        16, 35, 80, 65, 71, 197,
    // do getPage,ilReturn
        73, 0, 61, 0,
    // tryGetRnd: tStr :+, "RND" ; Get random number
    // tryGetRnd: 784
        25, 35, 82, 78, 196,
    // do getRnd,ilReturn
        74, 0, 61, 0,
    // noFactor: 793
    // jump synErr
        43, 66
};

// the IL program's entries (offsets in il)
const int ilBegin = 0;
const int ilStart = 4;
const int ilStatement = 112;

// the workspace (one block of the heap): his data that is not in zero page
const int wsArith = 0;          // the arithmetic stack (his 26 bytes; 64 here)
const int wsPc = 64;            // the IL call stack: 14 words
const int wsSbr = 92;           // GOSUB: 8 words
const int wsDo = 108;           // DO: 8 words
const int wsFor = 124;          // FOR: 8 x 7 bytes
const int wsVarL = 180;         // the variables @ to Z: 27 low bytes, then 27 high
const int wsVarH = 207;
const int wsLine = 234;         // the input line (maxLen)
const int wsName = 354;         // the file name for LD, SV and CH
const int wsDigits = 418;       // pDec's digits (his were on the 6502 stack)
const int wsSize = 560;
const int maxLen = 120;
const int pcStackSize = 28;

char* ws;               // the workspace
char* as;               // the arithmetic stack (ws + wsArith)
char* vL;               // variables, low bytes
char* vH;               // variables, high bytes
char* lineInput;

int pc;                 // the IL program counter: an offset in il
int ap;                 // arithPtr
int pcPtr;
int sbrPtr;
int doPtr;
int forPtr;
int line;               // the current line number (his hiLine, loLine)
char runMod;
char findlFlag;
int num;
char* cursor;
char* svCursor;
int regA;
int regB;
int regC;
char* page;             // PAGE: where the program starts
char* top;              // TOP: the program's end marker (0xFF)
char* memEnd;           // one past the program's block
char rndX;
char rndY;
char quit;
char feeding;
char feedRun;
char feedExit;
char saving;
char* feedPtr;
FILE* saveFile;
int timerBase;

//********************************************************************************
// Memory: GIBL's addresses are 16-bit ints; ? and ! reach any of them.
//********************************************************************************

char* at(int a) {
    char* p;
    p = a;
    return p;
}

int addr(char* p) {
    int a;
    a = p;
    return a;
}

int peek(int a) {
    char* p;
    p = a;
    return p[0];
}

void poke(int a, int v) {
    char* p;
    p = a;
    p[0] = v;
}

// the high byte of a 16-bit value
int hi(int v) {
    return (v - (v & 255)) / 256;
}

int rd(char* p) {
    return p[0] + p[1] * 256;
}

void wr(char* p, int v) {
    p[0] = v & 255;
    p[1] = hi(v);
}

// the byte EOR his eorOP makes (cc has no ^)
int eor8(int a, int b) {
    return (a | b) - (a & b);
}

//********************************************************************************
// system: his putChar, newLine, getChar, putStr, checkInt and getLine (gibl.asm's
// system-hopper)
//********************************************************************************

void putChar(int c) {
    if (saving) {
        fputc(c, saveFile);
    } else {
        putchar(c);
    }
}

void newLine() {
    putChar(10);
}

void putStr(char* s) {
    while (s[0] != 0) {
        putChar(s[0]);
        s++;
    }
}

int getChar() {
    return getch();
}

// Ctrl-C: the BIOS's break flag (bit 0 of zero page 0). 1 (after BRK ERROR) if there was one.
int checkInt() {
    if (peek(0) & 1) {
        getch();                // takes the break: 3
        progErr(eBRK);
        return 1;
    }
    return 0;
}

// the next line of a file being typed in; 0 at its end (then RUN, or the keyboard)
int feedLine() {
    int n;
    int c;
    n = 0;
    while (1) {
        if (feedPtr >= memEnd) {
            if (n != 0) {
                break;
            }
            feeding = 0;
            if (feedRun == 0) {
                return 0;
            }
            feedRun = 0;
            if (feedExit != 0) {
                feedExit = 2;
            }
            lineInput[0] = 'R';
            lineInput[1] = 'U';
            lineInput[2] = 'N';
            lineInput[3] = 13;
            return 1;
        }
        c = feedPtr[0];
        feedPtr++;
        if (c == 10) {
            break;
        }
        if (c == 13) {
            if (feedPtr < memEnd) {
                if (feedPtr[0] == 10) {
                    feedPtr++;
                }
            }
            break;
        }
        if (c >= 32 && c < 127 && n != maxLen - 1) {
            lineInput[n] = c;
            n++;
        }
    }
    lineInput[n] = 13;
    return 1;
}

// cheapGetLine: a line with simple editing (Backspace, Delete, Ctrl-C), at lineInput, CR
// terminated. Ctrl-D on an empty line leaves.
void getLine(int prompt) {
    int iLen;
    int c;
    if (feeding) {
        if (feedLine()) {
            return;
        }
    } else if (feedExit == 2 && runMod == 0) {
        quit = 1;
        return;
    }
    putChar(prompt);
    iLen = 0;
    while (1) {
        c = getChar();
        if (c == 3) {
            putChar('\\');
            newLine();
            putChar(prompt);
            iLen = 0;
        } else if (c == 4) {
            if (iLen == 0) {
                quit = 1;
                return;
            }
        } else if (c == 8 || c == 127) {
            if (iLen != 0) {
                putChar(8);
                putChar(' ');
                putChar(8);
                iLen--;
            }
        } else if (c == 13 || c == 10) {
            lineInput[iLen] = 13;
            newLine();
            return;
        } else if (c >= 32 && c < 127) {
            if (iLen != maxLen - 1) {
                lineInput[iLen] = c;
                putChar(c);
                iLen++;
            }
        }
    }
}

//********************************************************************************
// The timer: !160 (Ruby OS's centisecond count) is the BIOS's clock
//********************************************************************************

int centiSeconds() {
    long ms;
    ms = millis();
    ms = ms / 10;
    return ms & 65535;
}

//********************************************************************************
// ilExec: the IL machine
//********************************************************************************

// pushes a word on the arithmetic stack
void push(int v) {
    as[ap] = v & 255;
    as[ap + 1] = hi(v);
    ap += 2;
}

void skipSpaces() {
    while (cursor[0] == ' ') {
        cursor++;
    }
}

// testFail: the IL word at pc (the fail address) becomes pc
void testFail() {
    pc = il[pc] + il[pc + 1] * 256;
}

void ilReturn() {
    pcPtr -= 2;
    pc = rd(ws + wsPc + pcPtr);
}

// testVar: a variable @-Z (not followed by a letter: a keyword) onto the stack as its index
void testVar() {
    int c;
    int n;
    skipSpaces();
    c = cursor[0];
    if (c < '@' || c > 'Z') {
        testFail();
        return;
    }
    n = cursor[1];
    if (n >= '@' && n < 'Z') {
        testFail();
        return;
    }
    cursor++;
    as[ap] = c & 31;
    ap++;
    pc += 2;
}

// testNum: a number onto the stack (VALU if it grows past 15 bits, as he checks it)
void testNum() {
    long r;
    long orig;
    int c;
    skipSpaces();
    c = cursor[0];
    if (c < '0' || c > '9') {
        testFail();
        return;
    }
    r = 0;
    while (1) {
        orig = r;
        r = r * 2;
        if (r & 32768) {
            progErr(eVALU);
            return;
        }
        r = r * 2;
        if (r & 32768) {
            progErr(eVALU);
            return;
        }
        r = r + orig;
        if (r & 32768) {
            progErr(eVALU);
            return;
        }
        r = r * 2;
        if (r & 32768) {
            progErr(eVALU);
            return;
        }
        if ((r & 255) + (c & 15) > 255) {
            r = r + (c & 15);
            if (r & 32768) {
                progErr(eVALU);
                return;
            }
        } else {
            r = r + (c & 15);
        }
        cursor++;
        c = cursor[0];
        if (c < '0' || c > '9') {
            break;
        }
    }
    push(r);
    pc += 2;
}

// a test of the string in the IL at pc against the text at the cursor; fail: the IL goes to v
void testStr(int v) {
    int y;
    int ch;
    skipSpaces();
    y = 0;
    while (1) {
        ch = il[pc + y];
        if ((ch & 127) != cursor[y]) {
            pc = v;
            return;
        }
        y++;
        if (ch & 128) {
            break;
        }
    }
    cursor += y;
    pc += y;
}

void ilExec() {
    int lo;
    int h;
    int v;
    while (quit == 0) {
        lo = il[pc];
        h = il[pc + 1];
        pc += 2;
        v = (h & 31) * 256 + lo;
        if ((h & 224) == 0) {
            ml(v);
        } else if (h & 32) {
            testStr(v);
        } else if (h & 128) {
            if (pcPtr == pcStackSize) {
                progErr(eNEST);
            } else {
                wr(ws + wsPc + pcPtr, pc);
                pcPtr += 2;
                pc = v;
            }
        } else {
            pc = v;
        }
    }
}

//********************************************************************************
// ilUtils.s
//********************************************************************************

void clear() {
    int x;
    for (x = 0; x < 54; x++) {
        vL[x] = 0;
    }
    ap = 0;
    doPtr = 0;
    sbrPtr = 0;
    forPtr = 0;
    runMod = 0;
    pcPtr = 0;
}

void storeV() {
    int y;
    y = as[ap - 3];
    vL[y] = as[ap - 2];
    vH[y] = as[ap - 1];
    ap -= 3;
}

void loadV() {
    int y;
    y = as[ap - 1];
    as[ap - 1] = vL[y];
    as[ap] = vH[y];
    ap++;
}

void resetCursor() {
    cursor = page;
}

void saveCursor() {
    svCursor = cursor;
}

void restoreCursor() {
    cursor = svCursor;
}

void popAE() {
    ap -= 2;
    regA = rd(as + ap);
}

void push1() {
    push(1);
}

void newProg() {
    resetCursor();
    cursor[0] = 255;
    top = cursor;
}

void oldProg() {
    int y;
    resetCursor();
    y = (cursor[2] + 255) & 255;
    if (cursor[y] != 13) {
        progErr(eBAD);
        return;
    }
    cursor[0] = 0;
    regA = -1;
    findLine();
    top = cursor;
}

// pokeByte and pokeWord (his pokeByte is pokeCommon)
void pokeCommon() {
    regB = rd(as + ap - 2);
    regC = rd(as + ap - 4);
    ap -= 4;
    poke(regC, regB & 255);
}

void pokeByte() {
    pokeCommon();
}

void pokeWord() {
    pokeCommon();
    poke(regC + 1, hi(regB));
    if (regC == 160) {                  // the timer: counts from here
        timerBase = centiSeconds() - regB;
    }
}

void peekCommon() {
    regC = rd(as + ap - 2);
    as[ap - 2] = peek(regC);
}

void peekByte() {
    peekCommon();
    as[ap - 1] = 0;
}

void peekWord() {
    peekCommon();
    if (regC == 160) {                  // the timer
        wr(as + ap - 2, centiSeconds() - timerBase);
        return;
    }
    as[ap - 1] = peek(regC + 1);
}

void comment() {
    while (cursor[0] != 13) {
        cursor++;
    }
}

void getTop() {
    push(addr(top) + 1);
}

void getPage() {
    push(addr(page));
}

void getHex() {
    int c;
    int d;
    num = 0;
    regB = 0;
    while (1) {
        c = cursor[0];
        if (c >= 'A' && c <= 'F') {
            d = c - 55;
        } else if (c >= '0' && c <= '9') {
            d = c & 15;
        } else {
            if (num == 0) {
                progErr(eSNTX);
                return;
            }
            push(regB);
            return;
        }
        regB = regB * 16 + d;
        num++;
        cursor++;
    }
}

void runMode() {
    if (runMod == 0) {
        progErr(eSTMT);
    }
}

// CALL: C cannot run machine code, so nothing happens
void callML() {
}

//********************************************************************************
// flow.s
//********************************************************************************

void stmtDone() {
    int c;
    skipSpaces();
    c = cursor[0];
    if (c == 13) {
        return;
    }
    if (c == ':') {
        cursor++;
        return;
    }
    progErr(eCHAR);
}

void progFin() {
    runMod = 0;
    pc = ilStart;
}

void stmtNext() {
    int h;
    if (runMod == 0) {
        progFin();
        return;
    }
    if (cursor[0] == 13) {
        h = cursor[1];
        if (h & 128) {
            progFin();
            return;
        }
        line = h * 256 + cursor[2];
        cursor += 4;
    }
    pc = ilStatement;
}

void progStart() {
    int h;
    resetCursor();
    h = cursor[0];
    if (h & 128) {
        progFin();
        return;
    }
    line = h * 256 + cursor[1];
    cursor += 3;
    runMod = 1;
}

//********************************************************************************
// goto.s
//********************************************************************************

void doGoto() {
    if (checkInt()) {
        return;
    }
    if (findlFlag & 128) {
        progErr(eNOGO);
        return;
    }
    line = cursor[0] * 256 + cursor[1];
    runMod = 1;
    cursor += 3;
    pc = ilStatement;
}

void saveDo() {
    if (doPtr == 16) {
        progErr(eNEST);
        return;
    }
    wr(ws + wsDo + doPtr, addr(cursor));
    doPtr += 2;
}

void until() {
    if (checkInt()) {
        return;
    }
    if (doPtr == 0) {
        progErr(eUNTL);
        return;
    }
    if (regA != 0) {
        doPtr -= 2;
        return;
    }
    cursor = at(rd(ws + wsDo + doPtr - 2));
}

void saveSub() {
    char* p;
    if (sbrPtr == 16) {
        progErr(eNEST);
        return;
    }
    p = ws + wsSbr + sbrPtr;
    p[0] = addr(cursor) & 255;
    if (runMod == 0) {
        p[1] = 255;                     // GOSUB at the prompt: RETURN goes back to it
    } else {
        p[1] = hi(addr(cursor));
    }
    sbrPtr += 2;
}

void returnSub() {
    char* p;
    if (sbrPtr == 0) {
        progErr(eRTRN);
        return;
    }
    sbrPtr -= 2;
    p = ws + wsSbr + sbrPtr;
    cursor = at(rd(p));
    if (p[1] & 128) {
        runMod = 0;
    }
}

void saveFor() {
    char* f;
    if (forPtr == 56) {
        progErr(eNEST);
        return;
    }
    f = ws + wsFor + forPtr;
    f[0] = as[ap - 7];                  // the variable
    f[1] = as[ap - 4];                  // the limit
    f[2] = as[ap - 3];
    f[3] = as[ap - 2];                  // the step
    f[4] = as[ap - 1];
    wr(f + 5, addr(cursor));
    forPtr += 7;
    ap -= 4;                            // the variable and its value stay, for storeV
}

void nextV() {
    char* f;
    int y;
    int step;
    int k;
    if (forPtr == 0) {
        progErr(eNEXT);
        return;
    }
    f = ws + wsFor + forPtr - 7;
    y = as[ap - 1];
    if (y != f[0]) {
        progErr(eFOR);
        return;
    }
    ap--;
    step = f[3] + f[4] * 256;
    regB = vL[y] + vH[y] * 256 + step;
    vL[y] = regB & 255;
    vH[y] = hi(regB);
    as[ap] = vL[y];
    as[ap + 1] = vH[y];
    as[ap + 2] = f[1];
    as[ap + 3] = f[2];
    ap += 4;
    if (f[4] & 128) {                   // a negative step: compare the other way
        for (k = 1; k <= 4; k++) {
            as[ap - k] = 255 - as[ap - k];
        }
    }
}

void nextV1() {
    if (checkInt()) {
        return;
    }
    if ((regA & 255) == 0) {
        cursor = at(rd(ws + wsFor + forPtr - 2));
        return;
    }
    forPtr -= 7;
}

void doIF() {
    if (regA != 0) {
        return;
    }
    while (cursor[0] != 13) {
        cursor++;
    }
    stmtNext();
}

//********************************************************************************
// findLine.s: the line regA, or where it would go (findlFlag 0x80: not there)
//********************************************************************************

void findLine() {
    int h;
    int ah;
    int al;
    ah = hi(regA) & 255;
    al = regA & 255;
    resetCursor();
    while (1) {
        h = cursor[0];
        if (h & 128) {
            findlFlag = 128;
            return;
        }
        if (h == ah && cursor[1] == al) {
            findlFlag = 0;
            return;
        }
        if (ah < h) {
            findlFlag = 128;
            return;
        }
        if (ah == h && al < cursor[1]) {
            findlFlag = 128;
            return;
        }
        cursor += cursor[2];
    }
}

//********************************************************************************
// error.s
//********************************************************************************

void progErr(int e) {
    char* m;
    int k;
    newLine();
    m = errorMsgs;
    for (k = 0; k < e; k++) {           // scan to the message
        while ((m[0] & 128) == 0) {
            m++;
        }
        m++;
    }
    while ((m[0] & 128) == 0) {
        putChar(m[0]);
        m++;
    }
    putChar(m[0] & 127);
    if (e != eBRK) {
        putStr(" ERROR");
    }
    if (runMod) {
        putStr(" AT ");
        regA = line;
        pDec();
    }
    progFin();
}

void syntaxErr() {
    progErr(eSNTX);
}

//********************************************************************************
// arith.s: 16-bit two's complement on the arithmetic stack, as his code does it
//********************************************************************************

void ADD() {
    long r;
    r = rd(as + ap - 4);
    r = r + rd(as + ap - 2);
    wr(as + ap - 4, r);
    if (r > 32767 || r < -32768) {
        progErr(eVALU);
        return;
    }
    ap -= 2;
}

void SUB() {
    long r;
    r = rd(as + ap - 4);
    r = r - rd(as + ap - 2);
    wr(as + ap - 4, r);
    if (r > 32767 || r < -32768) {
        progErr(eVALU);
        return;
    }
    ap -= 2;
}

// flipSign: the word at p becomes 0 - it
void flipSign(char* p) {
    wr(p, 0 - rd(p));
}

// fixSigns: the top two made positive, num counting the negatives
void fixSigns() {
    num = 0;
    if (as[ap - 1] & 128) {
        flipSign(as + ap - 2);
        num++;
    }
    if (as[ap - 3] & 128) {
        flipSign(as + ap - 4);
        num++;
    }
}

// MUL (Michael T. Barry's, from his VTL port): the bits regB runs out of are lost
void MUL() {
    long b;
    long c;
    long p;
    fixSigns();
    b = rd(as + ap - 4) & 65535;
    c = rd(as + ap - 2) & 65535;
    p = 0;
    wr(as + ap - 4, 0);
    while (c != 0) {
        if (c & 1) {
            p = p + b;
            if (p > 65535) {
                wr(as + ap - 4, p);
                progErr(eVALU);
                return;
            }
            wr(as + ap - 4, p);
        }
        c = c / 2;
        b = (b * 2) & 65535;
        if (b == 0) {
            break;
        }
    }
    ap -= 2;
    if (num & 1) {
        flipSign(as + ap - 2);
    }
}

void NEG() {
    flipSign(as + ap - 2);
}

// remDiv: his 16 steps of shift and subtract on the magnitudes: the quotient and the remainder
long quot;
long rem;

int remDiv() {
    long a;
    long b;
    fixSigns();
    a = rd(as + ap - 2) & 65535;
    if (a == 0) {
        progErr(eDIV0);
        return 0;
    }
    b = rd(as + ap - 4) & 65535;
    quot = b / a;
    rem = b % a;
    ap -= 2;
    return 1;
}

void DIV() {
    if (remDiv()) {
        wr(as + ap - 2, quot);
    }
    if (num & 1) {
        flipSign(as + ap - 2);
    }
}

void MOD() {
    if (remDiv()) {
        wr(as + ap - 2, rem);
    }
    if (num & 1) {
        flipSign(as + ap - 2);
    }
}

void getRnd() {
    int t;
    int c;
    int y;
    t = 17 + rndX;
    rndX = t & 255;
    c = 0;
    if (t > 255) {
        c = 1;
    }
    t = rndX + rndY + c;
    rndY = t & 255;
    c = 0;
    if (rndY & 128) {
        c = 1;
    }
    t = ((rndY * 2) & 255) + rndX + c;
    y = t & 255;
    as[ap] = eor8(y, rndX);
    as[ap + 1] = y & 127;
    ap += 2;
}

void seedRnd() {
    rndX = regA & 255;
    rndY = hi(regA);
}

//********************************************************************************
// relationals.s: each pushes 1 or 0 in place of the two and returns from the IL call
//********************************************************************************

void pushResult(int r) {
    as[ap - 4] = r;
    as[ap - 3] = 0;
    ap -= 2;
    ilReturn();
}

int testEq() {
    if (as[ap - 4] != as[ap - 2]) {
        return 0;
    }
    return as[ap - 3] == as[ap - 1];
}

// multiCmp: the flags of s[1] - s[0] (16 bits): 1 equal, 2 negative (his "less than")
int multiCmp() {
    int f;
    regA = rd(as + ap - 4) - rd(as + ap - 2);
    f = 0;
    if (regA == 0) {
        f = 1;
    }
    if (hi(regA) & 128) {
        f = f | 2;
    }
    num = f;
    return f;
}

void NEQ() {
    pushResult(1 - testEq());
}

void EQ() {
    pushResult(testEq());
}

void LSS() {
    pushResult((multiCmp() & 3) == 2);
}

void LEQ() {
    pushResult((multiCmp() & 3) != 0);
}

void GTR() {
    pushResult((multiCmp() & 3) == 0);
}

void GEQ() {
    pushResult((multiCmp() & 2) == 0);
}

//********************************************************************************
// logic.s: his AND, OR and EOR combine the low bytes; the result keeps the left side's high
// byte (and the right side's high byte becomes junk he drops)
//********************************************************************************

void andOP() {
    as[ap - 4] = as[ap - 2] & as[ap - 4];
    as[ap - 2] = as[ap - 1] & as[ap - 2];
    ap -= 2;
}

void orOP() {
    as[ap - 4] = as[ap - 2] | as[ap - 4];
    as[ap - 2] = as[ap - 1] | as[ap - 2];
    ap -= 2;
}

void eorOP() {
    as[ap - 4] = eor8(as[ap - 2], as[ap - 4]);
    as[ap - 2] = eor8(as[ap - 1], as[ap - 2]);
    ap -= 2;
}

void notOP() {
    if ((as[ap - 2] | as[ap - 1]) == 0) {
        as[ap - 2] = 1;
    } else {
        as[ap - 2] = 0;
        as[ap - 1] = 0;
    }
}

//********************************************************************************
// string.s
//********************************************************************************

void putString() {
    int c;
    while (1) {
        c = cursor[0];
        cursor++;
        if (c == '"') {
            break;
        }
        if (c == 13) {
            progErr(eEND);
            return;
        }
        poke(regA, c);
        regA++;
    }
    poke(regA, 13);
}

void moveString() {
    int y;
    int c;
    regB = rd(as + ap - 4);
    regC = rd(as + ap - 2);
    for (y = 0; y < 256; y++) {
        c = peek(regC + y);
        poke(regB + y, c);
        if (c == 13) {
            break;
        }
    }
    ap -= 4;
}

void iString() {
    int y;
    int c;
    for (y = 0; y < 256; y++) {
        c = cursor[y];
        poke(regA + y, c);
        if (c == 13) {
            break;
        }
    }
}

//********************************************************************************
// input.s
//********************************************************************************

void doGetChar() {
    push(getChar() & 255);
}

void doGetLine() {
    if (runMod) {
        getLine('?');
    } else {
        getLine('>');
    }
    cursor = lineInput;
}

//********************************************************************************
// print.s
//********************************************************************************

// pDec: regA in decimal, padded to @ + 1 characters (his width)
void pDec() {
    long u;
    int n;
    int k;
    char* d;
    u = regA;
    if (regA < 0) {
        u = 0 - u;
        putChar('-');
    }
    u = u & 65535;
    num = vL[0] & 127;
    d = ws + wsDigits;
    n = 0;
    while (1) {
        d[n] = '0' + u % 10;
        n++;
        num--;
        u = u / 10;
        if (u == 0) {
            break;
        }
    }
    while (num >= 0) {
        d[n] = ' ';
        n++;
        num--;
    }
    for (k = n - 1; k >= 0; k--) {
        putChar(d[k]);
    }
}

void oHex4(int v) {
    if (v < 10) {
        putChar('0' + v);
    } else {
        putChar('A' - 10 + v);
    }
}

void pHex() {
    int h;
    h = hi(regA) & 255;
    oHex4(h / 16);
    oHex4(h & 15);
    oHex4((regA & 255) / 16);
    oHex4(regA & 15);
}

void pStringV() {
    int y;
    int c;
    for (y = 0; y < 256; y++) {
        c = peek(regA + y);
        if (c == 0 || c == 13) {
            break;
        }
        putChar(c);
    }
}

void pStringP() {
    int c;
    while (1) {
        c = cursor[0];
        if (c == '"') {
            cursor++;
            return;
        }
        if (c == 13) {
            progErr(eEND);
            return;
        }
        putChar(c);
        cursor++;
    }
}

void vdu() {
    putChar(regA & 255);
}

//********************************************************************************
// list.s
//********************************************************************************

void listProg() {
    int y;
    resetCursor();
    vL[0] = 4;                          // @: the width, so five columns
    while ((cursor[0] & 128) == 0) {
        regA = cursor[0] * 256 + cursor[1];
        pDec();
        putChar(' ');
        y = 3;
        while (cursor[y] != 13) {
            putChar(cursor[y]);
            y++;
        }
        newLine();
        cursor += y + 1;
    }
}

//********************************************************************************
// editor.s
//********************************************************************************

void editor() {
    int x;
    line = regA;
    x = 4;
    while (svCursor[x - 4] != 13) {
        x++;
    }
    if (x == 4) {
        if (findlFlag & 128) {
            return;
        }
        deleteLine();
        return;
    }
    if ((findlFlag & 128) == 0) {
        deleteLine();
    }
    insertNew(x);
}

void insertNew(int x) {
    char* b;
    char* c;
    int y;
    b = top;
    c = top + x;
    top = c;
    while (1) {
        c[0] = b[0];
        if (b == cursor) {
            break;
        }
        b--;
        c--;
    }
    cursor[0] = hi(line);
    cursor[1] = line & 255;
    cursor[2] = x;
    cursor += 3;
    for (y = 0; y <= x - 4; y++) {
        cursor[y] = svCursor[y];
    }
}

void deleteLine() {
    char* b;
    char* c;
    b = cursor;
    c = cursor + cursor[2];
    while (1) {
        b[0] = c[0];
        if (c[0] == 255) {
            break;
        }
        b++;
        c++;
    }
    top = b;
}

//********************************************************************************
// Files (the port's): text, a line to a line
//********************************************************************************

// the file name at the cursor into the workspace, ".bas" added to a name with no dot
void getName() {
    char* n;
    int k;
    int dot;
    int c;
    skipSpaces();
    n = ws + wsName;
    k = 0;
    dot = 0;
    while (1) {
        c = cursor[0];
        if (c == ' ' || c == ':' || c == 13) {
            break;
        }
        if (k == 63) {
            progErr(eSNTX);
            return;
        }
        if (c == '.') {
            dot = 1;
        }
        n[k] = c;
        k++;
        cursor++;
    }
    if (k == 0 || (dot == 0 && k > 59)) {
        progErr(eSNTX);
        return;
    }
    if (dot == 0) {
        n[k] = '.';
        n[k + 1] = 'b';
        n[k + 2] = 'a';
        n[k + 3] = 's';
        k += 4;
    }
    n[k] = 0;
}

// the file ws + wsName, to be typed in from the top of the program's block. 1 if it was.
int loadText() {
    FILE* f;
    char* p;
    char* q;
    int c;
    int n;
    f = fopen(ws + wsName, "r");
    if (f == null) {
        return 0;
    }
    p = top + 1;
    n = 0;
    while (1) {
        c = fgetc(f);
        if (c == -1) {
            break;
        }
        if (p + n >= memEnd) {
            fclose(f);
            return 0;
        }
        p[n] = c;
        n++;
    }
    fclose(f);
    feedPtr = memEnd - n;
    q = memEnd;
    while (n > 0) {
        n--;
        q--;
        q[0] = p[n];
    }
    feeding = 1;
    return 1;
}

void doLd() {
    if (loadText() == 0) {
        progErr(eFILE);
    }
}

void doCh() {
    doLd();
    feedRun = 1;
}

void doSv() {
    char* c;
    int y;
    int width;
    saveFile = fopen(ws + wsName, "w");
    if (saveFile == null) {
        progErr(eFILE);
        return;
    }
    c = cursor;
    width = vL[0];
    vL[0] = 0;
    saving = 1;
    resetCursor();
    while ((cursor[0] & 128) == 0) {
        regA = cursor[0] * 256 + cursor[1];
        pDec();
        y = 3;
        while (cursor[y] != 13) {
            putChar(cursor[y]);
            y++;
        }
        newLine();
        cursor += y + 1;
    }
    saving = 0;
    vL[0] = width;
    cursor = c;
    fclose(saveFile);
}

// DIR: the C runtime cannot list a folder
void doDir() {
}

//********************************************************************************
// The handlers by number, as the IL names them
//********************************************************************************

void ml(int n) {
    if (n <= 37) {
        if (n <= 19) {
            if (n <= 10) {
                if (n <= 5) {
                    if (n <= 3) {
                        if (n == 1) {
                            clear();
                        } else if (n == 2) {
                            newProg();
                        } else {
                            newLine();
                        }
                    } else {
                        if (n == 4) {
                            doGetLine();
                        } else {
                            testNum();
                        }
                    }
                } else {
                    if (n <= 8) {
                        if (n == 6) {
                            saveCursor();
                        } else if (n == 7) {
                            popAE();
                        } else {
                            findLine();
                        }
                    } else {
                        if (n == 9) {
                            editor();
                        } else {
                            resetCursor();
                        }
                    }
                }
            } else {
                if (n <= 15) {
                    if (n <= 13) {
                        if (n == 11) {
                            listProg();
                        } else if (n == 12) {
                            stmtDone();
                        } else {
                            stmtNext();
                        }
                    } else {
                        if (n == 14) {
                            oldProg();
                        } else {
                            doDir();
                        }
                    }
                } else {
                    if (n == 16) {
                        getName();
                    } else if (n == 17) {
                        doLd();
                    } else if (n == 18) {
                        doSv();
                    } else {
                        progStart();
                    }
                }
            }
        } else {
            if (n <= 28) {
                if (n <= 24) {
                    if (n <= 22) {
                        if (n == 20) {
                            testVar();
                        } else if (n == 21) {
                            storeV();
                        } else {
                            pokeByte();
                        }
                    } else {
                        if (n == 23) {
                            pokeWord();
                        } else {
                            doIF();
                        }
                    }
                } else {
                    if (n == 25) {
                        runMode();
                    } else if (n == 26) {
                        until();
                    } else if (n == 27) {
                        saveDo();
                    } else {
                        saveSub();
                    }
                }
            } else {
                if (n <= 33) {
                    if (n <= 31) {
                        if (n == 29) {
                            doGoto();
                        } else if (n == 30) {
                            returnSub();
                        } else {
                            nextV();
                        }
                    } else {
                        if (n == 32) {
                            nextV1();
                        } else {
                            push1();
                        }
                    }
                } else {
                    if (n == 34) {
                        saveFor();
                    } else if (n == 35) {
                        seedRnd();
                    } else if (n == 36) {
                        putString();
                    } else {
                        moveString();
                    }
                }
            }
        }
    } else {
        if (n <= 56) {
            if (n <= 47) {
                if (n <= 42) {
                    if (n <= 40) {
                        if (n == 38) {
                            pStringP();
                        } else if (n == 39) {
                            pStringV();
                        } else {
                            pHex();
                        }
                    } else {
                        if (n == 41) {
                            pDec();
                        } else {
                            vdu();
                        }
                    }
                } else {
                    if (n <= 45) {
                        if (n == 43) {
                            restoreCursor();
                        } else if (n == 44) {
                            iString();
                        } else {
                            progFin();
                        }
                    } else {
                        if (n == 46) {
                            callML();
                        } else {
                            comment();
                        }
                    }
                }
            } else {
                if (n <= 52) {
                    if (n <= 50) {
                        if (n == 48) {
                            doCh();
                        } else if (n == 49) {
                            syntaxErr();
                        } else {
                            EQ();
                        }
                    } else {
                        if (n == 51) {
                            LEQ();
                        } else {
                            NEQ();
                        }
                    }
                } else {
                    if (n == 53) {
                        LSS();
                    } else if (n == 54) {
                        GEQ();
                    } else if (n == 55) {
                        GTR();
                    } else {
                        NEG();
                    }
                }
            }
        } else {
            if (n <= 65) {
                if (n <= 61) {
                    if (n <= 59) {
                        if (n == 57) {
                            ADD();
                        } else if (n == 58) {
                            SUB();
                        } else {
                            orOP();
                        }
                    } else {
                        if (n == 60) {
                            eorOP();
                        } else {
                            ilReturn();
                        }
                    }
                } else {
                    if (n == 62) {
                        MUL();
                    } else if (n == 63) {
                        DIV();
                    } else if (n == 64) {
                        MOD();
                    } else {
                        andOP();
                    }
                }
            } else {
                if (n <= 70) {
                    if (n <= 68) {
                        if (n == 66) {
                            loadV();
                        } else if (n == 67) {
                            getHex();
                        } else {
                            peekByte();
                        }
                    } else {
                        if (n == 69) {
                            peekWord();
                        } else {
                            notOP();
                        }
                    }
                } else {
                    if (n == 71) {
                        doGetChar();
                    } else if (n == 72) {
                        getTop();
                    } else if (n == 73) {
                        getPage();
                    } else {
                        getRnd();
                    }
                }
            }
        }
    }
}

//********************************************************************************
// main: his gibl.s, after the system's start
//********************************************************************************

void main(char* exe, char* arg) {
    int n;
    int k;
    char* p;
    poke(1604, 0);                      // 0x0644: no break handler, so Ctrl-C is BRK
    ws = malloc(wsSize);
    if (ws == null) {
        printf("No room\n");
        return;
    }
    as = ws + wsArith;
    vL = ws + wsVarL;
    vH = ws + wsVarH;
    lineInput = ws + wsLine;
    page = null;
    for (k = 0; k < 44; k++) {          // the program's block: the largest the heap has
        n = 45056 - k * 1024;
        page = malloc(n);
        if (page != null) {
            break;
        }
    }
    if (page == null) {
        printf("No room\n");
        return;
    }
    memEnd = at(addr(page) + n);
    top = page;
    quit = 0;
    feeding = 0;
    feedRun = 0;
    feedExit = 0;
    saving = 0;
    timerBase = 0;
    if (arg != null) {
        p = ws + wsName;
        k = 0;
        n = 0;
        while (arg[k] != 0 && k < 59) {
            if (arg[k] == '.') {
                n = 1;
            }
            p[k] = arg[k];
            k++;
        }
        if (n == 0) {
            p[k] = '.';
            p[k + 1] = 'b';
            p[k + 2] = 'a';
            p[k + 3] = 's';
            k += 4;
        }
        p[k] = 0;
        if (loadText() == 0) {
            printf("FILE ERROR\n");
            return;
        }
        feedRun = 1;
        feedExit = 1;
    } else {
        putStr("GIBL: [v04]");
        newLine();
    }
    pc = ilBegin;
    ilExec();
}
