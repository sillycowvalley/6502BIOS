program Rm
{
    // rm path...: removes each file, or folder if it is empty (and not the current folder), as
    // Ken's rm. It stops at the first that cannot be removed and the shell says why.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"

    const byte index = 0x60;

    Hopper()
    {
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            File.Delete();
            if (NC) { return; }
            INC index
        }
        LDA index
        CMP #1
        if (Z)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
        }
    }
}
