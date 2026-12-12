program DiskErr
{
    // diskerr: why the last "disk error" happened, as the BIOS recorded it (Address.DiskError):
    //   busy, cmd 30, sector 0142, status D0, error 00
    // busy: the card stayed busy for about 2 s; card error: it set its error bit (the error
    // register says which: 04 aborted, 10 sector not found, 40 uncorrectable, 80 bad block);
    // no data request: it did not ask for the sector's data; no file system; bad chain: a
    // file's chain leads to a sector that is not data; card too small.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Print"

    const uint why    = Address.DiskError;
    const uint cmd    = Address.DiskError + 1;
    const uint lbaL   = Address.DiskError + 2;
    const uint lbaH   = Address.DiskError + 3;
    const uint status = Address.DiskError + 4;
    const uint error  = Address.DiskError + 5;

    const string none         = "no disk error since reset\n";
    const string busy         = "busy";
    const string cardError    = "card error";
    const string noData       = "no data request";
    const string noFileSystem = "no file system";
    const string badChain     = "bad chain";
    const string tooSmall     = "card too small";
    const uint[] whyTexts = { busy, cardError, noData, noFileSystem, badChain, tooSmall };
    const string cmdText      = ", cmd ";
    const string sectorText   = ", sector ";
    const string statusText   = ", status ";
    const string errorText    = ", error ";

    Hopper()
    {
        LDA why
        if (Z) { noError(); return; }
        CMP #7
        if (C) { noError(); return; }
        DEC A
        ASL A
        TAX
        LDA whyTexts, X
        STA ZP.STRL
        LDA whyTexts + 1, X
        STA ZP.STRH
        Print.String();
        LDA why
        CMP #5                           // bad chain: the sector
        if (Z) { sector(); Print.NewLine(); return; }
        CMP #4
        if (C) { Print.NewLine(); return; }
        LDA #(cmdText % 256)
        STA ZP.STRL
        LDA #(cmdText / 256)
        STA ZP.STRH
        Print.String();
        LDA cmd
        Print.Hex();
        sector();
        LDA #(statusText % 256)
        STA ZP.STRL
        LDA #(statusText / 256)
        STA ZP.STRH
        Print.String();
        LDA status
        Print.Hex();
        LDA #(errorText % 256)
        STA ZP.STRL
        LDA #(errorText / 256)
        STA ZP.STRH
        Print.String();
        LDA error
        Print.Hex();
        Print.NewLine();
    }

    noError()
    {
        LDA #(none % 256)
        STA ZP.STRL
        LDA #(none / 256)
        STA ZP.STRH
        Print.String();
    }

    sector()
    {
        LDA #(sectorText % 256)
        STA ZP.STRL
        LDA #(sectorText / 256)
        STA ZP.STRH
        Print.String();
        LDA lbaH
        Print.Hex();
        LDA lbaL
        Print.Hex();
    }
}
