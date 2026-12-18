# Zero page: cc and the programs it makes

## A program while it runs

| Address | Who | What |
|---|---|---|
| 0x10-0x1F | BIOS registers | `ZP.ACC`, `TOP`, `NEXT`, `IDX`, `IDY`, `STR`: values are worked on in `TOP` (and `NEXT`) |
| 0x30-0x40 | BIOS scratch M0-M16 | The OLED calls' inputs and COled's working space |
| 0x5A-0x65 | The C runtime | `FP` (the frame pointer) and the frames' block (CRuntime), multiply and divide scratch (CMath 0x5F-0x60), signs and long scratch (CMath32 0x61-0x65) |
| 0x66 | The program | The stack `cmain()` started with, which `cbreak()`, its break handler, puts back on a Ctrl+C ([CC.md](CC.md#ctrlc)) |
| 0x68-0x6F | COled | The frame buffer and drawing state (only in a program that calls an `oled` function) |
| 0x70-0xDF | The program | Globals (as wide as their type), then the variables of functions that are not recursive or have at most 8 bytes of them ([CC.md](CC.md#calls)) |

## cc while it compiles

Compiling and running never happen at once, so cc's slots overlap a program's.

| Address | Unit | What |
|---|---|---|
| 0x5B-0x5F | AsmGen (cc2) | Tail calls: the function's label, the tail call written, the call that may be one, and the function's last statement (low; its high byte at 0x8F) |
| 0x60-0x63 | CC | The source's and the output's names |
| 0x64-0x6F | AsmGen | The frame planner's rows, places and bit mask; a binary operation's left side; where a result goes |
| 0x70-0x7C | Lexer | Line, characters, token buffer, type and value (in cc2: AsmGen's multiply by a constant at 0x70-0x71 and 0x73-0x74, its labels and walks at 0x76-0x7A, the statement being written at 0x72 and 0x75 (for a call's saves), 0x7B-0x7C its constant's top digit and an index) |
| 0x7D-0x7F | AsmGen | The assignment's operator; `p[i]`'s pointer and index (in cc: 0x7D-0x7E the Lexer's line of the current token, which errors report) |
| 0x80-0x85 | AST | The root, the current node, a temporary node |
| 0x86-0x8E | AsmOut | The output buffer, its count, the block depth, the line start, a failed write, the text pointer |
| 0x90-0xAF | AsmGen | Frames, loops, string labels, the simple operand (`srcKind`, `srcOffset`, `srcValue0-3`), types, widths, printf; 0xA8-0xA9 is `AST.functionNode` |
| 0x90-0xA3 | Parser (in cc) | `switch`: the one being parsed (its flag, the name it tests, its segments; kept on the stack for an outer one), the count of switches, the function's temporaries, building scratch ([CC.md](CC.md#switch)) |
| 0xB0-0xBC | Parser | Its nodes and state (only while parsing) |
| 0xBD-0xBF | AsmGen | OLED used; the innermost `for` (for `continue`) |
| 0xC0-0xC6 | AsmGen | Label names and kinds, printf's width and `l` |
| 0xC8-0xD7 | AsmGen | A call's parameters' places and widths (8 each) |
| 0xD8-0xDF | AsmGen | The frame planner's block, counts and indexes |
