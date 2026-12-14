program Swap
{
    // swap N: the card I/O of a true call / return (Docs/Research/ChildPrograms.md): saves
    // N pages from 0x0B00 (the program and its heap) to /.swap, loads them back over
    // themselves and deletes the file. "swap 0" does the same with nothing saved.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"

    const string swapName = "/.swap";
    const byte pages = 0x59;

    Hopper()
    {
        STZ pages
        LDA #1
        Args.GetArg();
        if (NC) { return; }
        loop                            // pages = the decimal argument
        {
            LDA [ZP.STR]
            if (Z) { break; }
            SEC
            SBC #'0'
            PHA
            LDA pages
            ASL
            STA pages
            ASL
            ASL
            CLC
            ADC pages
            STA pages
            PLA
            CLC
            ADC pages
            STA pages
            INC ZP.STRL
        }
        name();
        File.StartSave();
        if (NC) { return; }
        STZ File.SectorSourceL
        LDA #(Address.UserMemory / 256)
        STA File.SectorSourceH
        STZ File.TransferLengthL
        LDA pages
        STA File.TransferLengthH
        if (NZ)
        {
            File.AppendStream();
            if (NC) { return; }
        }
        LDA #0
        File.EndSave();
        if (NC) { return; }
        name();
        STZ ZP.IDXL
        LDA #(Address.UserMemory / 256)
        STA ZP.IDXH
        STZ ZP.ACCL
        LDA pages
        STA ZP.ACCH
        LDA # FileType.Any
        File.Load();
        if (NC) { return; }
        name();
        File.Delete();
    }

    name()
    {
        LDA #(swapName % 256)
        STA ZP.STRL
        LDA #(swapName / 256)
        STA ZP.STRH
    }
}
