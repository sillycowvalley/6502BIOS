unit Loader
{
    // vm's loader (vm.asm and vmd.asm are built from it): reads a VM program's file
    // (Docs/VMOverview.md, Program Format) into memory and runs it (Runtime). vmd (DEMAND) also
    // runs a program too big for memory, reading its functions when they are called; vm hands
    // such a program to vmd, so vm itself stays as small, and as quick to load, as it was.

    const byte vmSlots = 0x60; // 0x60..0x6F (shared with Runtime)
    
    const byte programMemory    = vmSlots+0;
    const byte programMemoryL   = vmSlots+0;
    const byte programMemoryH   = vmSlots+1;
    
    const byte functionCount    = vmSlots+2;
    
    const byte dataSizeL        = vmSlots+3;
    const byte dataSizeH        = vmSlots+4;

    // used in ReadByte()    
    const byte bufferIndexL     = vmSlots+5;
    const byte bufferIndexH     = vmSlots+6;
    
    const byte index            = vmSlots+7;
    const byte indexL           = vmSlots+7;
    const byte indexH           = vmSlots+8;
    
    const byte countL           = vmSlots+9;
    const byte countH           = vmSlots+10;
    
    const byte sizeTable        = vmSlots+11;
    const byte sizeTableL       = vmSlots+11;
    const byte sizeTableH       = vmSlots+12;
    
    const byte binName          = vmSlots+13;
    const byte binNameL         = vmSlots+13;
    const byte binNameH         = vmSlots+14;
    
    const string msgFileNotFound = "File not found\n";
    const string msgOutOfMemory  = "Out of memory\n";
    const string msgBadBinary    = "Bad Binary";
    const string msgBadStart     = "Bad function\n";

    // "-f N": the program starts at its function N, as if function 0 were ENTER 2 (a word for
    // N's value, if it has one), CALL N, HALT. startAt + 3: N's slot, (N + 1) x 2; 0 without -f.
    const byte[] startAt = { OpCode.ENTER, 2, OpCode.CALL, 0, OpCode.HALT };

    // "-k": the globals start as Folio's page (Address.FolioGlobals) holds them, and go back to
    // it when the program ends (keep + 1: the program's block, its page)
    const byte[] keep = { 0, 0 };

    // The arguments after the name: "-k", "-f N", in any order, up to the first other one (the
    // program's). C clear if N is not a number under 127 (said).
    options()
    {
        STZ startAt + 3
        STZ keep
        LDA #2
        STA countL
        loop
        {
            LDA countL
            Args.GetArg();
            if (NC) { break; }
            INC countL
            LDY #0
            LDA [ZP.STR], Y
            CMP #'-'
            if (NZ) { break; }        // another argument: the program's
            INY
            LDA [ZP.STR], Y
            TAX
            INY
            LDA [ZP.STR], Y
            if (NZ) { break; }
            CPX #'k'
            if (Z)
            {
                INC keep
                continue;
            }
            CPX #'f'
            if (NZ) { break; }
            LDA countL
            Args.GetArg();
            if (NC) { badStart(); return; }
            INC countL
            STZ ZP.ACCL               // N
            LDY #0
            LDA [ZP.STR], Y
            if (Z) { badStart(); return; }
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                SEC
                SBC #'0'
                CMP #10
                if (C) { badStart(); return; }
                TAX
                LDA ZP.ACCL
                CMP #13
                if (C) { badStart(); return; }
                ASL A                 // N x 10 + the digit
                ASL A
                ADC ZP.ACCL
                ASL A
                STA ZP.ACCL
                TXA
                ADC ZP.ACCL
                STA ZP.ACCL
                CMP #127
                if (C) { badStart(); return; }
                INY
            }
            LDA ZP.ACCL
            if (NZ)                   // (-f 0: as without it)
            {
                INC A
                ASL A
                STA startAt + 3
            }
        }
        SEC
    }

    // Runs the program, its block at page A (freed after). With -k its globals come from
    // Folio's page and go back to it at the end.
    execute()
    {
        STA keep + 1
        Runtime.Initialize();
        LDA keep
        if (NZ)
        {
            globals();
            loop
            {
                LDA Address.FolioGlobals, Y
                STA [ZP.IDX], Y
                INY
                if (Z) { break; }     // Y 0 again: the PC
            }
        }
        Runtime.Execute();
        LDA keep
        if (NZ)
        {
            globals();
            loop
            {
                LDA [ZP.IDX], Y
                STA Address.FolioGlobals, Y
                INY
                if (Z) { break; }
            }
        }
        LDA #2
        STA ZP.IDXL
        LDA keep + 1
        STA ZP.IDXH
        Memory.Free();
    }

    // IDX: the program's globals page (its block's second), Y 0
    globals()
    {
        STZ ZP.IDXL
        LDA keep + 1
        INC A
        STA ZP.IDXH
        LDY #0
    }

    badStart()
    {
        LDA #(msgBadStart % 256)
        LDY #(msgBadStart / 256)
        say();
        CLC
    }

    // With -f, the program in memory: function 0's slot points at startAt
    begin()
    {
        LDA startAt + 3
        if (Z) { return; }
        LDY #2
        LDA #(startAt % 256)
        STA [programMemory], Y
        INY
        LDA #(startAt / 256)
        STA [programMemory], Y
    }

#ifdef DEMAND
    // With -f, the program read when called: startAt over function 0 in its page (read first,
    // and pinned, so it stays; CALLD from it comes back to it as to function 0)
    beginCached()
    {
        LDA startAt + 3
        if (Z) { return; }
        LDY #2
        LDA [programMemory], Y
        STA indexL
        INY
        LDA [programMemory], Y
        STA indexH
        LDY #4
        loop
        {
            LDA startAt, Y
            STA [index], Y
            DEY
            if (MI) { break; }
        }
    }
#endif
    const string handOnTo        = "@hvm";          // vm makes it "@vmd" for a program too big
    
    // Another program runs it: the shell runs handOnTo ("@hvm" for a Hopper program, "@vmd" for a VM
    // program too big for memory) and the same arguments (quietly, as if typed) once vm returns
    handOn()
    {
        LDY #0
        loop
        {
            LDA handOnTo, Y
            if (Z) { break; }
            STA File.FileDataBuffer, Y
            INY
        }
        LDA #1                           // each argument after vm's own name
        loop
        {
            PHA
            Args.GetArg();               // keeps Y
            PLA
            if (NC) { break; }
            PHA
            LDA #' '
            STA File.FileDataBuffer, Y
            INY
            PHY
            LDY #0                       // the argument's characters
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                PLX                      // X: where it goes
                STA File.FileDataBuffer, X
                INX
                PHX
                INY
                CPX #64
                if (Z) { break; }        // too long: Chain refuses it
            }
            PLY
            PLA
            INC A
            CPY #64
            if (C) { break; }
        }
        LDA #0
        STA File.FileDataBuffer, Y
        LDA #(File.FileDataBuffer % 256)
        STA ZP.STRL
        LDA #(File.FileDataBuffer / 256)
        STA ZP.STRH
        Args.Chain();                    // C clear (too long): the BIOS's error
    }

    // Prints the string at A (low), Y (high)
    say()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    getFilename() // the program's path, as typed (the shell gives "vm path ...")
    {
        // must be 256 bytes
        LDA #(256-2)
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.AllocateRaw();          // written before it is read: no need to clear it
        LDA ZP.IDXL
        STA binNameL
        LDA ZP.IDXH
        STA binNameH
        
        LDA #1
        Args.GetArg();  // ZP.STR points to filename
        
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA [binName], Y
            if (Z) { break; }
            INY
        }
        
        LDA binNameL
        STA ZP.STRL
        LDA binNameH
        STA ZP.STRH
    }
    
    ReadByte()
    {
        PHY PHX
        loop
        {
            LDA bufferIndexH
            CMP File.TransferLengthH
            if (Z)
            {
                LDA bufferIndexL
                CMP File.TransferLengthL
                if (Z)  // Need more data
                {
                    File.NextStream();
                    if (NC)
                    {
                        break;
                    }
                    STZ bufferIndexL
                    STZ bufferIndexH
                }
            }
            
            // Get character from buffer
            LDY bufferIndexL
            LDA File.FileDataBuffer, Y
            
            INC bufferIndexL
            if (Z) { INC bufferIndexH }
            SEC
            break;
        }
        PLX PLY
    }
    
    // Dump 256-byte page in hex/ASCII format
    // Input: ZP.IDXH = start address of page
    DumpPage()
    {
        PHY
        
        STZ ZP.ACCL  // Offset counter
        STZ ZP.IDXL
        
        loop
        {
            // Print offset (4 hex digits)
            LDA ZP.IDXH
            Print.Hex();
            LDA ZP.ACCL
            Print.Hex();
            LDA #':'
            Print.Char();
            Print.Space();
            
            // Print 16 bytes in hex
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                Print.Hex();
                Print.Space();
                
                // Extra space after 8 bytes
                INY
                CPY #8
                if (Z)
                {
                    Print.Space();
                }
                CPY #16
                if (Z) { break; }
            }
            
            // Print ASCII representation
            Print.Space();
            
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                // Check if printable (32-126)
                CMP #32
                if (C)  // >= 32
                {
                    CMP #128
                    if (C)  // >= 128
                    {
                        LDA #'.'    
                    }
                }
                else
                {
                    LDA #'.'
                }
                Print.Char();
                
                INY
                CPY #16
                if (Z) { break; }
            }
            
            Print.NewLine();
            
            // Advance to next line
            CLC
            LDA ZP.IDXL
            ADC #16
            STA ZP.IDXL
            if (C)
            {
                INC ZP.IDXH
            }
            
            // Update offset
            CLC
            LDA ZP.ACCL
            ADC #16
            STA ZP.ACCL
            if (Z) { break; }  // Wrapped after 256 bytes
        }
        PLY
    }
    
#ifdef DEMAND
    // The program does not fit in memory: its functions are read from the file when called
    // (Runtime.Fetch). In memory: the function table, the globals and the data in one block (as
    // always), the file's name, a page of sizes and a page of places in the file (two bytes for each
    // ID), and a cache of pages for the functions, leaving 2K for the program's own blocks.
    demand()
    {
        STZ ZP.LastError              // the whole program did not fit: not an error here
        getFilename();                // its name again (freed above)
        LDA binNameH
        STA Runtime.NameH
        LDA binNameL
        STA Runtime.NameL
        STZ ZP.ACCL                   // the block: function table, globals, data
        LDA dataSizeH
        STA ZP.ACCH
        LDA dataSizeL
        if (NZ) { INC ZP.ACCH }
        INC ZP.ACCH
        INC ZP.ACCH
        DEC ZP.ACCH
        LDA #0xFE
        STA ZP.ACCL
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); return; }
        STZ programMemoryL
        LDA ZP.IDXH
        STA programMemoryH
        LDA #0                        // no function read yet (bytes 0, 1: the block's size word)
        LDY #2
        loop
        {
            STA [programMemory], Y
            INY
            if (Z) { break; }
        }
        LDA #0xFE                     // the sizes' page and the places' page
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); return; }
        LDA ZP.IDXH
        STA Runtime.SizesH
        STA sizeTableH
        STZ sizeTableL
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); return; }
        LDA ZP.IDXH
        STA Runtime.OffsetsH
        STA ZP.IDYH
        STZ ZP.IDYL
        LDX #0                        // the sizes, from the header
        LDY #2
        loop
        {
            ReadByte();
            STA [sizeTable], Y
            INY
            ReadByte();
            STA [sizeTable], Y
            INY
            INX
            CPX functionCount
            if (C) { break; }
        }
        LDA functionCount             // the places: after the header (6), the sizes and the data
        ASL A
        STA indexL
        LDA #0
        ROL A
        STA indexH
        CLC
        LDA indexL
        ADC #6
        STA indexL
        LDA indexH
        ADC #0
        STA indexH
        CLC
        LDA indexL
        ADC dataSizeL
        STA indexL
        LDA indexH
        ADC dataSizeH
        STA indexH
        LDX functionCount
        LDY #2
        loop
        {
            LDA indexL
            STA [ZP.IDY], Y
            CLC
            ADC [sizeTable], Y
            STA indexL
            INY
            LDA indexH
            STA [ZP.IDY], Y
            ADC [sizeTable], Y
            STA indexH
            INY
            DEX
            if (Z) { break; }
        }
        LDA dataSizeL                 // the data, into page 2 of the block
        STA countL
        LDA dataSizeH
        STA countH
        CLC
        LDA programMemoryH
        ADC #2
        STA indexH
        STZ indexL
        loop
        {
            LDA countL
            ORA countH
            if (Z) { break; }
            ReadByte();
            STA [index]
            INC indexL if (Z) { INC indexH }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
        }
        Memory.Maximum();             // the cache: whole pages of what is left, but 2K
        LDA ZP.ACCH
        SEC
        SBC #9
        if (NC) { outOfMemory(); return; }
        CMP # Runtime.MaxSlots
        if (C) { LDA # Runtime.MaxSlots }
        CMP #11                       // 8 tasks pinned, and room to run
        if (NC) { outOfMemory(); return; }
        STA Runtime.SlotCount
        STA ZP.ACCH                   // whole pages from the slot start (+ 2)
        STZ ZP.ACCL
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); return; }
        LDA ZP.IDXH
        STA Runtime.CacheFirst
        Runtime.Demand();             // .MAIN read; CALL, RET, START read functions when called
        if (NC) { return; }
        beginCached();
        LDA programMemoryH
        execute();
    }

    outOfMemory()
    {
        LDA #(msgOutOfMemory % 256)
        LDY #(msgOutOfMemory / 256)
        say();
    }
#endif

    // vm's whole work: the program named by the first argument, loaded and run
    Run()
    {
        STZ binNameL
        STZ binNameH
        
        Args.HasFilename();
        if (NC)
        {
            LDA #(msgFileNotFound / 256) STA ZP.STRH LDA #(msgFileNotFound % 256) STA ZP.STRL
            Print.String();
            return;
        }
        options();
        if (NC) { return; }
        // "<program>" -> STR
        getFilename();
        
        // open source
        LDA # FileType.Any // all files
        File.Exists();
        if (NC)
        {
            LDA #(msgFileNotFound % 256)
            LDY #(msgFileNotFound / 256)
            say();
            return;
        }
        
        // Open file for reading
        LDA # FileType.Any
        File.StartLoad();
        if (NC)
        {
            LDA #(msgFileNotFound % 256)
            LDY #(msgFileNotFound / 256)
            say();
            return;
        }
        // read the header
        STZ functionCount            // 0xFF below: a Hopper program ('H' 'B'), for hvm
        loop
        {
            File.NextStream();
            if (NC) { break; }
            
            STZ bufferIndexL
            STZ bufferIndexH
            
            ReadByte(); if (NC) { break; }
            CMP #'V'
            if (NZ)
            {
                CMP #'H'
                if (Z)
                {
                    ReadByte(); if (NC) { break; }
                    CMP #'B'
                    if (Z)
                    {
                        LDA #0xFF
                        STA functionCount
                    }
                }
                CLC break;
            }
            ReadByte(); if (NC) { break; }
            CMP #'M'
            if (NZ) { CLC break; }
            ReadByte(); if (NC) { break; }
            CMP #'B'
            if (NZ) { CLC break; }
            ReadByte(); if (NC) { break; }
            STA functionCount
            ReadByte(); if (NC) { break; }
            STA dataSizeL
            ReadByte(); if (NC) { break; }
            STA dataSizeH
            SEC
            break;
        }
        if (NC)
        {
            LDA functionCount
            CMP #0xFF
            if (Z)
            {
                handOn();                // a Hopper program: hvm runs it
            }
            else
            {
                LDA #(msgBadBinary % 256)
                LDY #(msgBadBinary / 256)
                say();
                Print.NewLine();
            }
            CLC
        }
        PHP                          // C: a good header
        
        // done with the file name (always there by now)
        LDA binNameL
        STA ZP.IDXL
        LDA binNameH
        STA ZP.IDXH
        Memory.Free();
        PLP
        if (NC) { return; }          // not a VM program: stop here
        LDA functionCount            // -f N: N must be one of its functions
        ASL A
        if (NC)
        {
            CMP startAt + 3
            if (NC) { badStart(); return; }
        }
        
        // Allocate 2K (including the 2 byte size field = 0x800 - 2 = 0x7FE)
        // - 256 bytes for function table
        // - 256 bytes reserved for globals
        // - round up to nearest page for constant data
        // - 1 page per function (for now)
        // - subtract 2 bytes to ignore the Memory size word
        STZ ZP.ACCL

        LDA dataSizeH
        STA ZP.ACCH
        LDA dataSizeL
        if (NZ)
        {
            INC ZP.ACCH
        }
        INC ZP.ACCH // function table
        INC ZP.ACCH // globals
        
        CLC
        LDA ZP.ACCH 
        ADC functionCount
        STA ZP.ACCH
 
        SEC  
        LDA ZP.ACCL
        SBC #2
        STA ZP.ACCL
        LDA ZP.ACCH
        SBC #0
        STA ZP.ACCH

        Memory.AllocateRaw();          // written before it is read: no need to clear it
        if (NC)
        {
#ifdef DEMAND
            demand();                  // too big: its functions are read when called
#else
            STZ ZP.LastError           // too big: vmd runs it, reading its functions when called
            LDA #'v'
            STA handOnTo + 1
            LDA #'m'
            STA handOnTo + 2
            LDA #'d'
            STA handOnTo + 3
            NOP                        // keeps Runtime.Execute and its tables at the addresses they
            NOP                        // had: a taken branch or an indexed read that crosses a page
            NOP                        // costs a cycle, so moving them changes programs' speed
            handOn();
#endif
            return;
        }
        
        STZ programMemoryL
        STZ ZP.ACCH

        LDA ZP.IDXH
        STA programMemoryH
        
        // temporary space for function sizes
        LDA #0xFE
        STA ZP.ACCL
        
        Memory.AllocateRaw();          // written before it is read: no need to clear it
        if (NC)
        {
            LDA #(msgOutOfMemory % 256)
            LDY #(msgOutOfMemory / 256)
            say();
            return;
        }
        STZ sizeTableL

        LDA ZP.IDXH
        STA sizeTableH
        
        // == Page 0 is the function table starting with .MAIN at slot 1 (slot 0 is empty because it is the size for Memory.Allocate) ==
        
        LDX #0
        LDY #2
        loop
        {
            ReadByte();
            STA [sizeTable], Y
            INY
            ReadByte();
            STA [sizeTable], Y
            INY
            
            INX
            CPX functionCount
            if (C) { break; } // X >= functionCount
        }
        
        // == Page 1 is reserved for globals ==
        
        // == Page 2 is where we start loading constant data ==
        LDA dataSizeL
        STA countL
        LDA dataSizeH
        STA countH
                
        CLC
        LDA programMemoryH
        ADC #2
        STA indexH
        STZ indexL

        loop
        {
            LDA countL
            ORA countH
            if (Z) { break; }
            ReadByte();
            STA [index]

            INC indexL if (Z) { INC indexH }
            
            LDA countL
            if (Z)
            {
                DEC countH
            }
            DEC countL
        }
        // == done loading constant data ==
        
        
        // set index to be first function page
        LDA indexL
        if (NZ)
        {
            INC indexH
        }
        STZ indexL
        
        LDA #2
        STA countL
        
        // == load functions ==
        LDX #0
        loop
        {
            // function index = (function number + 1) * 2
            // - get the function size in count
            // - set the new function offsets in the function table
            TXA
            INC

            ASL
            TAY
            LDA indexL
            STA [programMemory], Y
            LDA [sizeTable], Y
            STA countL
            INY
            LDA indexH
            STA [programMemory], Y
            LDA [sizeTable], Y
            STA countH
            
            loop
            {
                ReadByte(); if (NC) { break; }
                STA [index]

                INC indexL if (Z) { INC indexH }
                
                LDA countL
                if (Z)
                {
                    DEC countH
                }
                DEC countL
                LDA countH
                ORA countL
                if (Z) { break; }
            } // loop
            
            // Check if next function fits in current page
            INX
            CPX functionCount
            if (C) { break; }      // No more functions
            
            // Get this function size: 0.. 256 bytes
            TXA
            ASL
            TAY
            LDA [sizeTable], Y     // Next function size LSB
            STA ZP.ACCL
            INY
            LDA [sizeTable], Y     // Next function size MSB
            STA ZP.ACCH
            
            // Calculate remaining space: 256 - indexL
            SEC
            LDA #0           // Low byte of 256
            SBC indexL       // 256 - indexL  
            STA ZP.TOP0      // Low byte of remaining space
            LDA #1           // High byte of 256
            SBC #0           // Propagate borrow if any
            STA ZP.TOP1      // High byte of remaining space
            
            LDA ZP.TOP1
            CMP ZP.ACCH
            if (Z)
            {
                LDA ZP.TOP0
                CMP ZP.ACCL
            }
            if (C)  // TOP >= ACC : next function fits in current page
            {
                // Stay on current page - don't change indexH/indexL
            }
            else
            {
                // Move to next page
                LDA indexL
                if (NZ)
                {
                    INC indexH
                }
                STZ indexL
            }
        } // outer loop
        
#ifdef DEBUG        
        LDA programMemoryH
        STA ZP.IDXH
        DumpPage();
        DumpPage();
        DumpPage();
        DumpPage();
        DumpPage();
        
        Print.NewLine();
        LDA sizeTableH
        STA ZP.IDXH
        DumpPage();
#endif        
        
        LDA #2
        STA ZP.IDXL
        LDA sizeTableH
        STA ZP.IDXH
        Memory.Free();
        
        begin();
        LDA programMemoryH // Runtime also uses zero page slots 0x60..0x6F
        execute();
    }
}
