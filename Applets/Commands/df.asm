program Df
{
    // df: the free space on the disk, in bytes, as Ken's df (which counts sectors).

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Print"

    const string bytesFree = " bytes free\n";

    Hopper()
    {
        File.Free();
        if (NC) { return; }
        Long.Print();
        LDA #(bytesFree % 256)
        STA ZP.STRL
        LDA #(bytesFree / 256)
        STA ZP.STRH
        Print.String();
    }
}
