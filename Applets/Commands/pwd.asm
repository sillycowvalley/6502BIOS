program Pwd
{
    // pwd: prints the current folder's path from the root ("/" at the root), as Ken's pwd.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"

    Hopper()
    {
        LDA #64
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDA #64
        File.DirName();                 // "?" if it does not fit
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        Print.String();
        Print.NewLine();
    }
}
