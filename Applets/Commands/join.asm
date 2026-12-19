program Join
{
    // join out in ...: saves the files in, one after the other, as the file out (a data file).
    // An in "-p prefix" stands for every file of the current folder whose name starts with
    // prefix, in name order (so a long list fits on a command line: join pcom.bin -p pcom.j).
    // Every in is checked first: a missing one ("path: file not found"), a folder ("path: is a
    // directory") or out itself ("path: is the output") stops join before out is touched.
    // Each in passes through RAM (one file can be open at a time): up to about 50K each.
    // "join -d out in ...": then deletes each in, once out is saved (pasm joins its pieces so).

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Report"

    const string usageText = "usage: join [-d] out in ...";
    const string isOutput = "is the output";

    const byte outL   = 0x60;           // out's path
    const byte outH   = 0x61;
    const byte argc   = 0x62;
    const byte index  = 0x63;           // the in being worked on
    const byte mode   = 0x64;           // 0: check each in, 1: join them
    const byte dataL  = 0x65;           // the RAM each in passes through
    const byte dataH  = 0x66;
    const byte sizeL  = 0x67;
    const byte sizeH  = 0x68;
    const byte p1L    = 0x69;           // strings compared (same, order)
    const byte p1H    = 0x6A;
    const byte p2L    = 0x6B;
    const byte p2H    = 0x6C;
    const byte entL   = 0x6D;           // the folder entry a pattern's walk is at
    const byte entH   = 0x6E;
    const byte found  = 0x6F;           // a pattern matched a file
    const byte inL    = 0x70;           // the in (an argument or a name a pattern matched)
    const byte inH    = 0x71;
    const byte patL   = 0x72;           // a pattern (an argument ending with '*')
    const byte patH   = 0x73;
    const byte stem   = 0x74;           // its length less the '*'
    const byte namesL = 0x75;           // 32 bytes: the last name a pattern gave, then the next
    const byte namesH = 0x76;
    const byte first  = 0x77;           // out's argument: 1, or 2 after -d

    Hopper()
    {
        LDA #1
        STA first
        Args.GetArg();                  // "-d" first?
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'d'
                if (Z)
                {
                    INY
                    LDA [ZP.STR], Y
                    if (Z) { INC first }
                }
            }
        }
        Args.Count();
        STA argc
        SEC
        SBC first
        CMP #2
        if (NC) { usage(); return; }
        LDA first
        Args.GetArg();
        LDA ZP.STRL
        STA outL
        LDA ZP.STRH
        STA outH
        LDA #32
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA namesL
        LDA ZP.IDXH
        STA namesH
        Memory.Maximum();               // the data: the largest block left
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA dataL
        LDA ZP.IDXH
        STA dataH
        LDA ZP.ACCL
        STA sizeL
        LDA ZP.ACCH
        STA sizeH
        STZ mode
        each();                         // each in checked
        if (NC) { return; }
        setOut();
        File.StartSave();
        if (NC) { report(); return; }
        INC mode
        each();                         // then saved in turn (a failure leaves out as it was)
        if (NC) { return; }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { report(); return; }
        LDA first
        CMP #2
        if (Z)
        {
            INC mode
            each();                     // -d: then each in deleted
        }
    }

    // each in, by mode. C clear (reported) on a failure.
    each()
    {
        LDA first
        INC A
        STA index
        loop
        {
            LDA index
            CMP argc
            if (Z) { break; }
            Args.GetArg();
            LDA ZP.STRL
            STA inL
            LDA ZP.STRH
            STA inH
            LDA [ZP.STR]                // "-p prefix": a pattern
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'p'
                if (NZ) { usage(); CLC return; }
                INY
                LDA [ZP.STR], Y
                if (NZ) { usage(); CLC return; }
                INC index
                LDA index
                CMP argc
                if (Z) { usage(); CLC return; }
                Args.GetArg();
                LDA ZP.STRL
                STA inL
                LDA ZP.STRH
                STA inH
                LDY #0
                loop
                {
                    LDA [ZP.STR], Y
                    if (Z) { break; }
                    INY
                }
                STY stem
                pattern();
            }
            else
            {
                one();
            }
            if (NC) { return; }
            INC index
        }
        SEC
    }

    // the in at inL/H, by mode (0: checked, 1: saved onto out, 2: deleted). C clear (reported)
    // on a failure.
    one()
    {
        LDA mode
        CMP #2
        if (Z)
        {
            setIn();
            File.Delete();
            if (NC) { reportIn(); return; }
            SEC
            return;
        }
        CMP #0
        if (Z)
        {
            LDA outL                    // not out
            STA p1L
            LDA outH
            STA p1H
            LDA inL
            STA p2L
            LDA inH
            STA p2H
            compare();
            if (Z)
            {
                setIn();
                Print.String();
                LDA #':'
                Print.Char();
                Print.Space();
                LDA #(isOutput % 256)
                STA ZP.STRL
                LDA #(isOutput / 256)
                STA ZP.STRH
                Print.String();
                Print.NewLine();
                LDA # BIOSInterface.Failed
                STA ZP.LastError
                CLC
                return;
            }
            setIn();
            LDA # File.FileType.Folder
            File.Exists();
            if (C)
            {
                LDA #0x1A               // ErrorID.IsADirectory
                STA ZP.LastError
                reportIn();
                return;
            }
            setIn();
            LDA # File.FileType.Any
            File.Exists();
            if (NC)
            {
                LDA ZP.LastError
                if (Z)
                {
                    LDA #0x10           // ErrorID.FileNotFound
                    STA ZP.LastError
                }
                reportIn();
                return;
            }
            SEC
            return;
        }
        LDA dataL                       // the whole in into RAM, then onto out
        STA ZP.IDXL
        LDA dataH
        STA ZP.IDXH
        LDA sizeL
        STA ZP.ACCL
        LDA sizeH
        STA ZP.ACCH
        setIn();
        LDA # File.FileType.Any
        File.Load();                    // ACC = its length
        if (NC) { reportIn(); return; }
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { SEC return; }          // an empty file
        LDA ZP.ACCL
        STA File.TransferLengthL
        LDA ZP.ACCH
        STA File.TransferLengthH
        LDA dataL
        STA File.SectorSourceL
        LDA dataH
        STA File.SectorSourceH
        File.AppendStream();
        if (NC) { report(); return; }
        SEC
    }

    // the prefix at inL/H (stem characters): one() for each file of the current folder whose
    // name starts with it, in name order. None: "prefix: file not found".
    pattern()
    {
        LDA inL
        STA patL
        LDA inH
        STA patH
        STZ found
        LDA #0
        STA [namesL]                    // no name yet
        loop
        {
            LDY #16                     // the next: none
            LDA #0
            STA [namesL], Y
            STZ entL
            STZ entH
            loop
            {
                LDA #(emptyName % 256)  // "": the current folder
                STA ZP.STRL
                LDA #(emptyName / 256)
                STA ZP.STRH
                LDA entL
                STA ZP.ACCL
                LDA entH
                STA ZP.ACCH
                File.Entry();
                if (NC) { break; }
                AND # File.Flags.Folder
                PHA
                CLC
                LDA ZP.ACCL
                ADC #1
                STA entL
                LDA ZP.ACCH
                ADC #0
                STA entH
                PLA
                if (NZ) { continue; }   // a folder
                // the name starts with the stem
                LDY #0
                loop
                {
                    CPY stem
                    if (Z) { break; }
                    LDA [patL], Y
                    CMP [ZP.STR], Y
                    if (NZ) { break; }
                    INY
                }
                CPY stem
                if (NZ) { continue; }
                // after the last name given, and before the next found so far
                LDA ZP.STRL
                STA p1L
                LDA ZP.STRH
                STA p1H
                LDA namesL
                STA p2L
                LDA namesH
                STA p2H
                LDA [namesL]
                if (NZ)
                {
                    compare();
                    if (NC) { continue; }   // not after the last
                    if (Z) { continue; }
                }
                CLC
                LDA namesL
                ADC #16
                STA p2L
                LDA namesH
                ADC #0
                STA p2H
                LDY #0
                LDA [p2L], Y
                if (NZ)
                {
                    compare();
                    if (C) { continue; }    // not before the next so far
                }
                LDY #0                  // the next so far
                loop
                {
                    LDA [ZP.STR], Y
                    STA [p2L], Y
                    if (Z) { break; }
                    INY
                }
            }
            LDY #16
            LDA [namesL], Y
            if (Z) { break; }           // no more
            CLC                         // the next becomes the last, and is the in
            LDA namesL
            ADC #16
            STA p2L
            LDA namesH
            ADC #0
            STA p2H
            LDY #0
            loop
            {
                LDA [p2L], Y
                STA [namesL], Y
                if (Z) { break; }
                INY
            }
            LDA namesL
            STA inL
            LDA namesH
            STA inH
            INC found
            one();
            if (NC) { return; }
        }
        LDA found
        if (NZ) { SEC return; }
        LDA patL
        STA inL
        LDA patH
        STA inH
        LDA #0x10                       // ErrorID.FileNotFound
        STA ZP.LastError
        reportIn();
    }

    const string emptyName = "";

    usage()
    {
        LDA #(usageText % 256)
        STA ZP.STRL
        LDA #(usageText / 256)
        STA ZP.STRH
        Print.String();
        Print.NewLine();
    }

    // the strings at p1 and p2: Z set if the same; else C set if p1's is after p2's
    compare()
    {
        LDY #0
        loop
        {
            LDA [p1L], Y
            CMP [p2L], Y
            if (NZ) { return; }
            CMP #0
            if (Z) { return; }
            INY
        }
    }

    // "in: message" for LastError; join fails. C clear.
    reportIn()
    {
        setIn();
        failed();
    }

    // "out: message" for LastError; join fails. C clear.
    report()
    {
        setOut();
        failed();
    }

    // "STR: message" for LastError, then LastError = Failed (said). C clear.
    failed()
    {
        LDA ZP.LastError
        Report.Error();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        CLC
    }

    setIn()
    {
        LDA inL
        STA ZP.STRL
        LDA inH
        STA ZP.STRH
    }

    setOut()
    {
        LDA outL
        STA ZP.STRL
        LDA outH
        STA ZP.STRH
    }
}
