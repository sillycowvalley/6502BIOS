// hasm name: assembles name.hsa (Applets/Hopper/VM/Docs/HVM.md) into the Hopper program name (the
// BIOS's VM flag). The IDE's Hasm writes the same bytes.
program HASM
{
    #define CPU_65C02S

    const byte hasmSlots = 0x90; // 0x90..0x9F

    const byte filenameL    = hasmSlots+0;
    const byte filenameH    = hasmSlots+1;
    const byte outFilenameL = hasmSlots+2;
    const byte outFilenameH = hasmSlots+3;

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Shared"
    uses "../../System/Print"
    uses "../../System/Long"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/Char"
    uses "../../System/String"

    uses "Image"
    uses "Symbols"
    uses "Parser"

    const string msgOutOfMemory    = "Out of memory\n";
    const string msgSourceNotFound = "Source Not Found\n";
    const string msgFailedSaving   = "Failed Writing Output\n";
    const string msgSuccess        = " Created\n";

    getFilename() // appends ".hsa" when the last part of the path has no '.'
    {
        LDA #1
        Args.GetArg();  // ZP.STR points to filename
        
        LDX #0          // not 0 once a '.' is seen in the last part
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { LDX #1 }
            CMP #'/'
            if (Z) { LDX #0 }
            INY
        }
        CPX #0
        if (NZ) { return; }  // it has an extension
        
        // Y points to the null terminator: append ".hsa"
        LDA #'.'
        STA [ZP.STR], Y
        INY
        LDA #'h'
        STA [ZP.STR], Y
        INY
        LDA #'s'
        STA [ZP.STR], Y
        INY
        LDA #'a'
        STA [ZP.STR], Y
        INY
        LDA #0               // New null terminator
        STA [ZP.STR], Y
    }
    
    // The program's name: the source's path without its ".hsa" ("hello.hsa" -> "hello").
    // STR -> STR; C clear if there is no memory or the path is too long.
    makeOutputName()
    {
        LDA #64
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            return;
        }
        
        // copy the source's path
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA [ZP.IDX], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                CLC
                return;
            }
        }
        // drop a ".hsa" at its end
        CPY #5
        if (C)
        {
            PHY
            DEY
            LDA [ZP.IDX], Y
            CMP #'a'
            if (Z)
            {
                DEY
                LDA [ZP.IDX], Y
                CMP #'s'
                if (Z)
                {
                    DEY
                    LDA [ZP.IDX], Y
                    CMP #'h'
                    if (Z)
                    {
                        DEY
                        LDA [ZP.IDX], Y
                        CMP #'.'
                        if (Z)
                        {
                            LDA #0
                            STA [ZP.IDX], Y
                        }
                    }
                }
            }
            PLY
        }
        
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        
        SEC
    }
    freeOutputName()
    {
        LDA outFilenameL
        STA ZP.IDXL
        LDA outFilenameH
        STA ZP.IDXH
        Memory.Free();
    }
    
    // A message (STR), and the exit status Failed
    Error()
    {
        Print.String();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        CLC
    }

    Hopper()
    {
        STZ outFilenameL
        STZ outFilenameH
        loop
        {
            Args.HasFilename();
            if (NC)
            {
                LDA #(msgSourceNotFound / 256) STA ZP.STRH LDA #(msgSourceNotFound % 256) STA ZP.STRL
                Error();
                break;
            }
            getFilename();               // "<source>.hsa" -> STR
            LDA ZP.STRL
            STA filenameL
            LDA ZP.STRH
            STA filenameH
            Image.Initialize();
            if (NC)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            LDA filenameL
            STA ZP.STRL
            LDA filenameH
            STA ZP.STRH
            LDA # File.FileType.Any
            File.StartLoad();
            if (NC)
            {
                LDA #(msgSourceNotFound / 256) STA ZP.STRH LDA #(msgSourceNotFound % 256) STA ZP.STRL
                Error();
                break;
            }
            Parser.Initialize();
            if (NC)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            Parser.Parse();
            if (NC)
            {
                LDA # BIOSInterface.Failed
                STA ZP.LastError
                break;
            }
            LDA Image.OutOfMemory
            if (NZ)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            LDA filenameL
            STA ZP.STRL
            LDA filenameH
            STA ZP.STRH
            makeOutputName();            // STR -> STR
            if (NC)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            LDA ZP.STRL
            STA outFilenameL
            LDA ZP.STRH
            STA outFilenameH
            LDA Parser.GlobalsL
            STA ZP.TOP0
            LDA Parser.GlobalsH
            STA ZP.TOP1
            LDA Parser.EntryL
            STA ZP.NEXT0
            LDA Parser.EntryH
            STA ZP.NEXT1
            Image.Save();
            if (NC)
            {
                LDA #(msgFailedSaving / 256) STA ZP.STRH LDA #(msgFailedSaving % 256) STA ZP.STRL
                Error();
                break;
            }
            LDA outFilenameL
            STA ZP.STRL
            LDA outFilenameH
            STA ZP.STRH
            Print.String();
            LDA #(msgSuccess / 256) STA ZP.STRH LDA #(msgSuccess % 256) STA ZP.STRL
            Print.String();
            break;
        }
    }
}
