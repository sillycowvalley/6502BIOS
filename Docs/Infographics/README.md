# Infographics

One-page quick-reference sheets. Each `.png` sits beside the one `.html` it is rendered from;
the HTML is plain HTML and CSS, and its opening comment gives the render steps
(1920 x 1358 at device pixel ratio 2, giving 3840 x 2716; Liberation Sans and DejaVu Sans Mono).

| Sheet | Covers |
|-------|--------|
| [IDE_Editing_Quick_Reference](IDE_Editing_Quick_Reference.png) ([html](IDE_Editing_Quick_Reference.html)) | The IDE's window, menus and keys, Build (F7) and Messages, Listing, Go To Definition, Quick Reference, New Applet / New ROM Program, Copy File to Board, Board Files, settings |
| [IDE_Debugging_Quick_Reference](IDE_Debugging_Quick_Reference.png) ([html](IDE_Debugging_Quick_Reference.html)) | Run modes, running and stepping keys, breakpoints, registers, call stack, memory and zero page, the console, applet arguments, the board, the profiler |
| [Applets_Quick_Reference](Applets_Quick_Reference.png) ([html](Applets_Quick_Reference.html)) | EDIT's keys, CC and the C it accepts, VASM and VM, the tools, dot, NRL, RECEIVE; what to copy and what to type |
| [Board_Quick_Reference](Board_Quick_Reference.png) ([html](Board_Quick_Reference.html)) | The Hopper 6502 SBC v2: chips, clock, address map, wait states, serial settings, GPIO and I2C, buttons and LEDs, power, the emulator |
| [Board_V3_Quick_Reference](Board_V3_Quick_Reference.png) ([html](Board_V3_Quick_Reference.html)) | The Hopper 6502 SBC v3 (3.3 V): block diagram, CPU and clock, memory and boot from flash, banking, the two glue designs and wait states, USB serial (FT245RL FIFO), files (HF3, XMODEM), the expansion header, VIA, power and reset, debug, memory map. A4 landscape: 1684 x 1191 at device pixel ratio 2, giving 3368 x 2382 |
| [BIOS_API_Quick_Reference](BIOS_API_Quick_Reference.png) ([html](BIOS_API_Quick_Reference.html)) | The BIOS system calls |
| [BIOS_Usage_Quick_Reference](BIOS_Usage_Quick_Reference.png) ([html](BIOS_Usage_Quick_Reference.html)) | Using the BIOS: the shell and its commands |
| [EDIT_Quick_Reference](EDIT_Quick_Reference.png) ([html](EDIT_Quick_Reference.html)) | EDIT, the editor on the board: starting and leaving, the screen and status line, every key (moving, typing and deleting, blocks, clipboard, find, files, undo), the F1 help screen, prompts, messages, line ends, tabs, the 80-column limit, the gap buffer and memory |
| [C_Compiler_Quick_Reference](C_Compiler_Quick_Reference.png) ([html](C_Compiler_Quick_Reference.html)) | cc and cc2: from source to program, -r, what they read and write, the runtime units, error codes; the C they take (types, literals, declarations, statements, operators, what is not there); built-in functions and printf; examples, limits, samples and speed |
| [Pascal_Quick_Reference](Pascal_Quick_Reference.png) ([html](Pascal_Quick_Reference.html)) | pas, the Pascal compiler on the board: pas and pas -r, the Pascal it takes, what it writes, errors, limits |
| [Turbo_Quick_Reference](Turbo_Quick_Reference.png) ([html](Turbo_Quick_Reference.html)) | turbo: its menu commands, files, compiling .c with cc and .pas with pas, compile errors and Esc to edit, /.turbo and /.turbo.err |
| [VM_Quick_Reference](VM_Quick_Reference.png) ([html](VM_Quick_Reference.html)) | The stack VM and vasm: commands, output and arguments, messages, the .vma syntax (sections, constants, data, labels, numbers, strings, operand kinds), the VM model, the stack frame, calling the BIOS, all 103 opcodes by kind, a sample (Fibo) |
| [HVM_Quick_Reference](HVM_Quick_Reference.png) ([html](HVM_Quick_Reference.html)) | Hopper's VM, hvm, and hasm: commands and arguments, messages, the .hsa syntax (sections, constants, data, globals, labels), the machine (registers, stacks, frames, objects, the program file), the services, the faults, all 171 instructions by kind (48 behind `EXT`, 13 of them the float part's, in hvmf), a sample (Fibo) |
| [Board_Assembler_Quick_Reference](Board_Assembler_Quick_Reference.png) ([html](Board_Assembler_Quick_Reference.html)) | asm and mku on the board: commands, what they read and write, the Hopper Assembly asm takes and what it does not, units and how `uses` finds them in /usr/include, pre-built units (.u), limits and memory, error messages, an example |
| [Integer_BASIC_Quick_Reference](Integer_BASIC_Quick_Reference.png) ([html](Integer_BASIC_Quick_Reference.html)) | int, the Integer BASIC: starting and leaving, the > prompt and its keys, commands (LIST, RUN, SAVE, LOAD, AUTO, DEL, TRACE, DSP, HIMEM:, LOMEM:), statements, operators and their priority, functions, numbers, variables, arrays and strings, the board (PINS, PINMODE, SLEEP, PEEK, POKE, CALL), limits, error messages, a short session |
| [Commands_Quick_Reference](Commands_Quick_Reference.png) ([html](Commands_Quick_Reference.html)) | The small programs in /bin (ls pwd mkdir rmdir du df, cp mv rm touch, cat more head tail wc grep cmp hd, echo time man diskerr receive): synopsis, options, output and messages; the shell's built-in commands in brief |
| [File_System_Quick_Reference](File_System_Quick_Reference.png) ([html](File_System_Quick_Reference.html)) | HF4 on the v2 board's CompactFlash: sectors, header, allocation table, directory entries and flags, how a save reaches the card, names, folders and paths, limits, how the shell finds programs, the standard folders and what installs them, format, file errors and diskerr, space used, the RAM it uses, the calls applets use |
| [Hopper_Assembly_Quick_Reference](Hopper_Assembly_Quick_Reference.png) ([html](Hopper_Assembly_Quick_Reference.html)) | The Hopper Assembly language |
| [Memory_Quick_Reference](Memory_Quick_Reference.png) ([html](Memory_Quick_Reference.html)) | The memory map and zero page |
| [65C02_Quick_Reference](65C02_Quick_Reference.png) ([html](65C02_Quick_Reference.html)) | The 65C02 instruction set |
| [Sieve_History](Sieve_History.png) ([html](Sieve_History.html)) | The BYTE sieve: our assembly, C and VM, and Tigger C on the v1 board, beside the 6502 and Z80 figures BYTE printed in 1981 and 1983, as wall clock and scaled to 1 MHz |
| [InterfaceAge_History](InterfaceAge_History.png) ([html](InterfaceAge_History.html)) | The Interface Age Prime Number Cruncher: our assembly, C and VM beside the sixteen machines Interface Age timed in June 1980 (all BASIC) and Turbo Pascal 3 on a Z80, as wall clock and scaled to 1 MHz |
| [C_Compilers_Shootout](C_Compilers_Shootout.png) ([html](C_Compilers_Shootout.html)) | cc against llvm-mos, Oscar64 and cc65 on the sieve, the Mandelbrot, the cruncher and Fibo: cycles, seconds, bytes and the ratio to cc, why each winner wins, how it was made fair, the versions and options |

To render a sheet again: open its HTML in Chrome or Edge, and follow the steps in the file's
opening comment.
