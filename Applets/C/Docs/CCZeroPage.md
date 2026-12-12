## Zero Page Slot Usage Table for C Compiler

| Address | Size | Unit | Symbol | Description |
|---------|------|------|--------|-------------|
| **0x60-0x6F, 0x70-0xDF** | | | **A compiled program, while it runs** | |
| 0x60 | 1 | CodeGen | runtimeBP | Base pointer for stack frame (the stack is the four pages 0x0100-0x04FF) |
| 0x61 | 1 | CodeGen | runtimeFileFlags | The one FILE: open, read or write, end of file |
| 0x62-0x64 | 3 | CodeGen | runtimeFileBufPos | The FILE's place in FileDataBuffer |
| 0x68-0x6F | 8 | Oled.asm | fb, ptr, ... | The OLED driver (only in a program that calls an oled function) |
| 0x70-0xDF | | CodeGen | globals | Global variables, 4 bytes each, from 0x70 |
| | | | | |
| **0x60-0x63** | | | **CC Main** | *Overlaps runtime - used during compilation only* |
| 0x60-0x61 | 2 | CC | sourceName/L/H | Source filename pointer |
| 0x62-0x63 | 2 | CC | outputName/L/H | Output filename pointer |
| | | | | |
| **0x70-0x7B** | | | **Lexer** | |
| 0x70-0x71 | 2 | Lexer | currentLine/L/H | Line number for error reporting |
| 0x72 | 1 | Lexer | currentChar | Current character being processed |
| 0x73 | 1 | Lexer | peekChar | Lookahead character |
| 0x74-0x75 | 2 | Lexer | TokenBuffer/L/H | Pointer to token string buffer |
| 0x76 | 1 | Lexer | tokenLength | Current token length |
| 0x77 | 1 | Lexer | TokenType | Current token type |
| 0x78-0x79 | 2 | Lexer | TokenValue/L/H | Token value (for numbers) |
| 0x7A-0x7B | 2 | Lexer | bufferIndex/L/H | Index into FileDataBuffer |
| 0x7C | 1 | Lexer | keywordEntry | Tokens.CheckKeywords' place in its table |
| | | | | |
| **0x80-0x85** | | | **AST** | |
| 0x80-0x81 | 2 | AST | astRoot/L/H | Root of AST tree |
| 0x82-0x83 | 2 | AST | astNode/L/H | Current AST node pointer |
| 0x84-0x85 | 2 | AST | astTempNode/L/H | Temporary AST node pointer |
| | | | | |
| **0x86-0x8F** | | | **Gen6502: moved code** | |
| 0x86-0x87 | 2 | Gen6502 | realBuffer/L/H | The code buffer's block |
| 0x88-0x89 | 2 | Gen6502 | used/L/H | Bytes in the buffer (the function being compiled) |
| 0x8A-0x8B | 2 | Gen6502 | chunkHead/L/H | First block of finished functions' code (next, length, bytes) |
| 0x8C-0x8D | 2 | Gen6502 | chunkTail/L/H | Last such block |
| 0x8E-0x8F | 2 | Gen6502 | saveChunk/L/H | Save's place in the blocks |
| | | | | |
| **0x90-0x9F** | | | **Gen6502** | |
| 0x90-0x91 | 2 | Gen6502 | codeBuffer/L/H | realBuffer less the offset of its first byte: codeBuffer + offset is that byte |
| 0x92-0x93 | 2 | Gen6502 | codeOffset/L/H | Offset of the next byte in the program |
| 0x94-0x95 | 2 | Gen6502 | codeSize/L/H | The buffer's size (whole pages) |
| 0x96-0x97 | 2 | Gen6502 | runPtr/L/H | emitRun's table of constant bytes |
| 0x98-0x99 | 2 | Gen6502 | codePtr/L/H | Where the next byte goes |
| 0x9A | 1 | Gen6502 | emitFailed | Not zero once the code buffer could not grow |
| 0x9B | 1 | Gen6502 | oledUsed | Not zero if the program calls an oled function |
| 0x9E-0x9F | 2 | CodeGen | elsePatch/L/H | |
| | | | | |
| **0xA0-0xAE** | | | **CodeGen** | |
| 0xA0 | 1 | CodeGen | functionLocals | Locals in the current function |
| 0xA1 | 1 | CodeGen | storeOp | Operator being generated |
| 0xA2-0xA3 | 2 | CodeGen | forwardPatchList/L/H | |
| 0xA4-0xA5 | 2 | CodeGen | backwardPatch/L/H | |
| 0xA6-0xA7 | 2 | CodeGen | continuePatch/L/H | |
| 0xA8-0xA9 | 2 | CodeGen | functionNode/L/H | Current function being compiled |
| 0xAA | 1 | CodeGen | functionFlags | In main, main has arguments, no more locals |
| 0xAB | 1 | CodeGen | globalOffset | Next global's zero page address |
| 0xAC | 1 | CodeGen | forwardPatchCount | |
| 0xAD-0xAE | 2 | CodeGen | endPatch/L/H | |
| | | | | |
| **0xB0-0xBE** | | | **Parser** | |
| 0xB0 | 1 | Parser | currentToken | Current token type |
| 0xB1-0xB2 | 2 | Parser | functionNode/L/H | parseFunction's node |
| 0xB3-0xB4 | 2 | Parser | compoundNode/L/H | parseCompoundStatement's node |
| 0xB5-0xB6 | 2 | Parser | stmtNode/L/H | Statement node (expr/var decl) |
| 0xB7-0xB8 | 2 | Parser | exprNode/L/H | parseCallExpression's node |
| 0xB9-0xBA | 2 | Parser | rhsExprNode/L/H | Right-hand side expression node |
| 0xBB-0xBC | 2 | Parser | binNode/L/H | Binary operation node |
| 0xBD | 1 | Parser | binOp | Binary operator type |
| 0xBE | 1 | Parser | bpOffset | Base pointer offset |
| | | | | |
| **0xC0-0xC3** | | | **Library** | |
| 0xC0-0xC1 | 2 | Library | libArg/L/H | Library argument pointer |
| 0xC2-0xC3 | 2 | Library | libStr/L/H | Library string pointer |
| | | | | |
| **0xC8-0xDF** | | | **VCode** | The peephole buffer and its state (VCode.asm) |

### Notes:
- **0x60-0x63**: CC's own slots while compiling share 0x60-0x6F with a compiled program's, since
  compiling and running never happen at once.
- Free while compiling: 0x64-0x6F, 0x7D-0x7F, 0x9C-0x9D, 0xAF, 0xBF, 0xC4-0xC7.
