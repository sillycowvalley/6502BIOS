program Int
{
    // int6502: int (int.asm) made of the instructions of the 6502, the Apple II's processor. The source is
    // the same: CPU_6502 has the assembler write the 65C02's instructions as the 6502's (Docs/Assembler.md,
    // Small code).

    #define CPU_6502
    #define SMALLCODE

    uses "../System/Definitions"
    uses "../System/File"

    uses "Basic"
    uses "Console"
    uses "Tokens"
    uses "Store"
    uses "Vars"
    uses "Eval"
    uses "Strings"
    uses "Interp"
    uses "Flow"
    uses "Board"
    uses "Disk"

    Hopper() { Interp.Start(); }
}
