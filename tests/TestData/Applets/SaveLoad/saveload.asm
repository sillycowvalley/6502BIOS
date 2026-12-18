// A FileLoad while a save is open (Docs/FileSystem.md): saves 300 bytes of "out", loads "src"
// (two sectors and more, so its chain is read through the table), saves 700 bytes more, and
// ends the save. Prints "ok", or "failed" and where. Used by FileSystemTests.LoadWhileSaving.
program SaveLoad
{
    #define CPU_65C02S

    uses "../../../../Applets/System/Definitions"
    uses "../../../../Applets/System/Print"
    uses "../../../../Applets/System/File"

    const uint pattern = 0x3000;            // 1000 bytes: byte i is i % 251
    const uint loaded  = 0x5000;            // where src goes
    const string outPath = "out";
    const string srcPath = "src";
    const string msgOk = "ok\n";
    const string msgFailed = "failed ";

    Hopper()
    {
        // the pattern
        LDA #(pattern % 256)
        STA ZP.IDXL
        LDA #(pattern / 256)
        STA ZP.IDXH
        LDX #0
        LDY #0
        loop
        {
            TXA
            STA [ZP.IDX], Y
            INX
            CPX #251
            if (Z) { LDX #0 }
            INY
            if (Z)
            {
                INC ZP.IDXH
                LDA ZP.IDXH
                CMP #((pattern / 256) + 4)
                if (Z) { break; }
            }
        }
        LDA #(outPath % 256)
        STA ZP.STRL
        LDA #(outPath / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { LDA #'1' failed(); return; }
        LDA #(pattern % 256)
        LDY #(pattern / 256)
        LDX #(300 % 256)
        STX File.TransferLengthL
        LDX #(300 / 256)
        STX File.TransferLengthH
        append();
        if (NC) { LDA #'2' failed(); return; }
        // the load, with the save open
        LDA #(srcPath % 256)
        STA ZP.STRL
        LDA #(srcPath / 256)
        STA ZP.STRH
        LDA #(loaded % 256)
        STA ZP.IDXL
        LDA #(loaded / 256)
        STA ZP.IDXH
        LDA #0
        STA ZP.ACCL
        LDA #0x20
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { LDA #'3' failed(); return; }
        // the rest of the save
        LDA #((pattern + 300) % 256)
        LDY #((pattern + 300) / 256)
        LDX #(700 % 256)
        STX File.TransferLengthL
        LDX #(700 / 256)
        STX File.TransferLengthH
        append();
        if (NC) { LDA #'4' failed(); return; }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { LDA #'5' failed(); return; }
        LDA #(msgOk % 256)
        STA ZP.STRL
        LDA #(msgOk / 256)
        STA ZP.STRH
        Print.String();
    }

    // A, Y = the bytes, TransferLength = how many
    append()
    {
        STA File.SectorSourceL
        STY File.SectorSourceH
        File.AppendStream();
    }

    // "failed " and the step A
    failed()
    {
        PHA
        LDA #(msgFailed % 256)
        STA ZP.STRL
        LDA #(msgFailed / 256)
        STA ZP.STRH
        Print.String();
        PLA
        Print.Char();
        Print.NewLine();
    }
}
