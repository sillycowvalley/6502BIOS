unit Diagnostics
{
    // Faults: Die stops the program with the code it is given. SetError sets the program's exit
    // status (the BIOS's LastError, what the shell reads when the program ends) without stopping it.
    uses "/Source/System/Memory"

    Die(byte error) system;

    SetError(uint error)
    {
        Memory.WriteByte(0x01, byte(error & 0xFF));     // ZP.LastError (Interface/ZeroPage.asm)
    }
}
