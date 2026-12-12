unit VCode
{
    friend Gen6502;
    
    const byte vzSlots  = 0xD0;
    const byte vzESlots = 0xC8;      // 0xC8-0xCF: 0xE0-0xEF is the CompactFlash and UART on the v2 board
    
    const byte vcodeBuffer     = vzSlots+0;
    const byte vcodeBufferL    = vzSlots+0;
    const byte vcodeBufferH    = vzSlots+1;
    
    const byte vcodeOffset     = vzSlots+2;
    
    const byte vcodeSize       = vzSlots+4;
    const byte vcodeSizeL      = vzSlots+4;
    const byte vcodeSizeH      = vzSlots+5;
    
    const byte vzOffset        = vzSlots+6;
    const byte vzArgument      = vzSlots+7;
    const byte vzArgument1     = vzSlots+8;
    
    const byte vOpCode         = vzSlots+9;
    const byte vOpBits         = vzSlots+10;
    
    const byte VarType         = vzSlots+11;
    const byte vFlags          = vzSlots+12;
    
    // Bit 7 - set means currently flushing, not set means adding a VCode
    // Bit 6 - peeps were printed (in DEBUG)
    
    const byte peep0           = vzESlots+0;
    const byte peep1           = vzESlots+1;
    const byte peep2           = vzESlots+2;
    const byte peep3           = vzESlots+3;
    const byte peep4           = vzESlots+4;
    const byte peep5           = vzESlots+5;
    const byte peep6           = vzESlots+6;
    const byte peep7           = vzESlots+7;
    
    
    enum VOpCode
    {
        None            = 0x00,
        PushNEXT        = 0x01,
        PushTOP         = 0x02,
        PopNEXT         = 0x03,
        PopTOP          = 0x04,
        PutNEXT         = 0x05,
        GetNEXT         = 0x06,
        IncNEXT         = 0x07,
        DecNEXT         = 0x08,
        PushC           = 0x09,
        LongADD         = 0x0A,
        
        Discard         = 0x0B,
        
        Inc             = 0x0C,               // GetNEXT[BP+offset] + PushNEXT + IncNEXT + PutNEXT[BP+offset] + Discard -> Inc[BP+offset]
        
        NEXTtoTOP       = 0x0D,
        TOPtoNEXT       = 0x0E,
        CtoNEXT         = 0x0F,
        PushBYTE        = 0x10,               // push 32 bits but top 24 bits are zero
        BYTEtoNEXT      = 0x11,               // 8 bits non-zero, 24 bits zero
        
        GetTOP          = 0x12,
        PutTOP          = 0x13,
        Reserve         = 0x14,
        NEXTZero        = 0x15,
        PushWORD        = 0x16,               // push 32 bits but top 16 bits are zero
        CtoONE          = 0x17,
        WORDtoTOP       = 0x18,
        LoadNEXT        = 0x19,
        StoreNEXT       = 0x1A,
        
        PutZERO         = 0x1B,
        PutONE          = 0x1C,
        BYTEtoTOP       = 0x1D,               // 8 bits non-zero, 24 bits zero
        
        LongSUB         = 0x1E,
        PushZero        = 0x1F,
        PushOne         = 0x20,
        ZeroNEXT        = 0x21,
        OneNEXT         = 0x22,
        OneTOP          = 0x23,
        PopBYTE         = 0x24,               // pop LSB to A
        GetBYTE         = 0x25,
        LongADDPut      = 0x26,
        
        Void            = 0b00000000,
        SInt            = 0b00000000,             // int: 16 bits, signed (Void ops never load or store)
        Char            = 0b01000000,
        Int             = 0b10000000,             // char*, FILE*: 16 bits, unsigned
        Long            = 0b11000000,
        
        Bits            = 0b11000000,
        Mask            = 0b00111111,

    }
    const string strNone = "Undefined";
    const string strPushNEXT = "pshN";
    const string strPushTOP = "pshT";
    const string strPopNEXT = "popN";
    const string strPopBYTE = "popBYT";
    const string strPopTOP = "popT";
    const string strPutNEXT = "putN";
    const string strPutZERO = "putZ";
    const string strPutONE  = "put1";
    const string strPutTOP = "putT";
    const string strGetNEXT = "getN";
    const string strGetBYTE = "getBYT";
    const string strGetTOP = "getT";
    const string strIncNEXT = "incN";
    const string strDecNEXT = "decN";
    const string strPushC = "pshC";
    const string strLongADD = "lAdd";
    const string strLongADDPut = "lAddPut";
    const string strLongSUB = "lSub";
    const string strDiscard = "Disc";
    const string strReserve = "Rsrv";
    const string strInc = "Inc";
    const string strNEXTtoTOP = "NtoT";
    const string strTOPtoNEXT = "TtoN";
    const string strCtoNEXT = "CtoN";
    const string strPushBYTE = "pshBYT";
    const string strPushZero = "pshZ";
    const string strPushOne  = "psh1";
    const string strPushWORD = "pshW";
    const string strBYTEtoNEXT = "BYTtoN";
    const string strBYTEtoTOP  = "BYTtoT";
    const string strNEXTZero = "Nzer";
    const string strCtoONE   = "Cto1";
    const string strWORDtoTOP = "WtoT";
    const string strLoadNEXT = "ldN";
    const string strStoreNEXT = "stN";
    const string strZeroNEXT  = "ZN";
    const string strOneNEXT  = "1N";
    const string strOneTOP   = "1T";
    
    ClearVarType()
    {
        LDA # VOpCode.Long // default to long
        STA VCode.VarType
    }
    SetVarType()
    {
        switch (A)
        {
            case Token.Long:
            {
                LDA # VOpCode.Long
            }
            case Token.Int:
            {
                LDA # VOpCode.SInt
            }
            case Token.CharPtr:
            case Token.FilePtr:
            {
                LDA # VOpCode.Int
            }
            case Token.Char:
            {
                LDA # VOpCode.Char
            }
        }
        STA VCode.VarType
    }
            
    
    printPeep()
    {
        PHA
        AND # VOpCode.Bits
        STA vOpBits
        PLA
        AND # VOpCode.Mask
        STA vOpCode
        
        switch (A)
        {
            case VOpCode.ZeroNEXT:
            {
                LDA #(strZeroNEXT % 256)
                STA ZP.STRL
                LDA #(strZeroNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.OneNEXT:
            {
                LDA #(strOneNEXT % 256)
                STA ZP.STRL
                LDA #(strOneNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.OneTOP:
            {
                LDA #(strOneTOP % 256)
                STA ZP.STRL
                LDA #(strOneTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.LoadNEXT:
            {
                LDA #(strLoadNEXT % 256)
                STA ZP.STRL
                LDA #(strLoadNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.StoreNEXT:
            {
                LDA #(strStoreNEXT % 256)
                STA ZP.STRL
                LDA #(strStoreNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.WORDtoTOP:
            {
                LDA #(strWORDtoTOP % 256)
                STA ZP.STRL
                LDA #(strWORDtoTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.CtoONE:
            {
                LDA #(strCtoONE % 256)
                STA ZP.STRL
                LDA #(strCtoONE / 256)
                STA ZP.STRH
            }
            case VOpCode.PushNEXT:
            {
                LDA #(strPushNEXT % 256)
                STA ZP.STRL
                LDA #(strPushNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.PushTOP:
            {
                LDA #(strPushTOP % 256)
                STA ZP.STRL
                LDA #(strPushTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.PopNEXT:
            {
                LDA #(strPopNEXT % 256)
                STA ZP.STRL
                LDA #(strPopNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.PopBYTE:
            {
                LDA #(strPopBYTE % 256)
                STA ZP.STRL
                LDA #(strPopBYTE / 256)
                STA ZP.STRH
            }
            case VOpCode.PopTOP:
            {
                LDA #(strPopTOP % 256)
                STA ZP.STRL
                LDA #(strPopTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.PutNEXT:
            {
                LDA #(strPutNEXT % 256)
                STA ZP.STRL
                LDA #(strPutNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.PutZERO:
            {
                LDA #(strPutZERO % 256)
                STA ZP.STRL
                LDA #(strPutZERO / 256)
                STA ZP.STRH
            }
            case VOpCode.PutONE:
            {
                LDA #(strPutONE % 256)
                STA ZP.STRL
                LDA #(strPutONE / 256)
                STA ZP.STRH
            }
            case VOpCode.PutTOP:
            {
                LDA #(strPutTOP % 256)
                STA ZP.STRL
                LDA #(strPutTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.GetNEXT:
            {
                LDA #(strGetNEXT % 256)
                STA ZP.STRL
                LDA #(strGetNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.GetBYTE:
            {
                LDA #(strGetBYTE % 256)
                STA ZP.STRL
                LDA #(strGetBYTE / 256)
                STA ZP.STRH
            }
            case VOpCode.GetTOP:
            {
                LDA #(strGetTOP % 256)
                STA ZP.STRL
                LDA #(strGetTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.IncNEXT:
            {
                LDA #(strIncNEXT % 256)
                STA ZP.STRL
                LDA #(strIncNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.DecNEXT:
            {
                LDA #(strDecNEXT % 256)
                STA ZP.STRL
                LDA #(strDecNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.PushC:
            {
                LDA #(strPushC % 256)
                STA ZP.STRL
                LDA #(strPushC / 256)
                STA ZP.STRH
            }
            case VOpCode.LongADD:
            {
                LDA #(strLongADD % 256)
                STA ZP.STRL
                LDA #(strLongADD / 256)
                STA ZP.STRH
            }
            case VOpCode.LongADDPut:
            {
                LDA #(strLongADDPut % 256)
                STA ZP.STRL
                LDA #(strLongADDPut / 256)
                STA ZP.STRH
            }
            case VOpCode.LongSUB:
            {
                LDA #(strLongSUB % 256)
                STA ZP.STRL
                LDA #(strLongSUB / 256)
                STA ZP.STRH
            }
            case VOpCode.Discard:
            {
                LDA #(strDiscard % 256)
                STA ZP.STRL
                LDA #(strDiscard / 256)
                STA ZP.STRH
            }
            case VOpCode.Reserve:
            {
                LDA #(strReserve % 256)
                STA ZP.STRL
                LDA #(strReserve / 256)
                STA ZP.STRH
            }
            case VOpCode.NEXTZero:
            {
                LDA #(strNEXTZero % 256)
                STA ZP.STRL
                LDA #(strNEXTZero / 256)
                STA ZP.STRH
            }
            case VOpCode.Inc:
            {
                LDA #(strInc % 256)
                STA ZP.STRL
                LDA #(strInc / 256)
                STA ZP.STRH
            }
            case VOpCode.NEXTtoTOP:
            {
                LDA #(strNEXTtoTOP % 256)
                STA ZP.STRL
                LDA #(strNEXTtoTOP / 256)
                STA ZP.STRH
            }
            case VOpCode.TOPtoNEXT:
            {
                LDA #(strTOPtoNEXT % 256)
                STA ZP.STRL
                LDA #(strTOPtoNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.CtoNEXT:
            {
                LDA #(strCtoNEXT % 256)
                STA ZP.STRL
                LDA #(strCtoNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.PushWORD:
            {
                LDA #(strPushWORD % 256)
                STA ZP.STRL
                LDA #(strPushWORD / 256)
                STA ZP.STRH
            }
            case VOpCode.PushBYTE:
            {
                LDA #(strPushBYTE % 256)
                STA ZP.STRL
                LDA #(strPushBYTE / 256)
                STA ZP.STRH
            }
            case VOpCode.PushZero:
            {
                LDA #(strPushZero % 256)
                STA ZP.STRL
                LDA #(strPushZero / 256)
                STA ZP.STRH
            }
            case VOpCode.PushOne:
            {
                LDA #(strPushOne % 256)
                STA ZP.STRL
                LDA #(strPushOne / 256)
                STA ZP.STRH
            }
            case VOpCode.BYTEtoNEXT:
            {
                LDA #(strBYTEtoNEXT % 256)
                STA ZP.STRL
                LDA #(strBYTEtoNEXT / 256)
                STA ZP.STRH
            }
            case VOpCode.BYTEtoTOP:
            {
                LDA #(strBYTEtoTOP % 256)
                STA ZP.STRL
                LDA #(strBYTEtoTOP / 256)
                STA ZP.STRH
            }
            default:
            {
                LDA #(strNone % 256)
                STA ZP.STRL
                LDA #(strNone / 256)
                STA ZP.STRH
            }
        }
        Print.String();
        
        LDA vOpBits
        switch (A)
        {
            case VOpCode.Void:
            {
                // void : Reserve / Discard
            }
            case VOpCode.Char:
            {
                LDA #'[' Print.Char();
                LDA #'c'
                Print.Char();
                LDA #']' Print.Char();
            }
            case VOpCode.Int:
            {
                LDA #'[' Print.Char();
                LDA #'i'
                Print.Char();
                LDA #']' Print.Char();
            }
            case VOpCode.Long:
            {
                LDA #'[' Print.Char();
                LDA #'l'
                Print.Char();
                LDA #']' Print.Char();
            }
        }
        
    }
    
    Initialize()
    {
        // 256 bytes should be plenty
        LDA #0x00
        STA ZP.ACCL
        LDA #0x01
        STA ZP.ACCH
        Memory.Allocate();
        
        LDA ZP.IDXL
        STA vcodeBufferL
        LDA ZP.IDXH
        STA vcodeBufferH
        
        STZ vcodeOffset   // Start at offset 0
        
        LDA #0x01
        STA vcodeSizeH
        STZ vcodeSizeL
        
        ClearVarType(); // default to Long
        
        clearPeeps();
    }
    Dispose()
    {
        // Free code buffer
        LDA vcodeBufferL
        ORA vcodeBufferH
        if (NZ)
        {
            LDA vcodeBufferL
            STA ZP.IDXL
            LDA vcodeBufferH
            STA ZP.IDXH
            Memory.Free();
            
            STZ vcodeBufferL
            STZ vcodeBufferH
        }
    }
    
    IsEmpty()
    {
        PHA
        LDA vcodeOffset
        if (Z)
        {
            SEC
        }
        else
        {
            CLC
        }
        PLA
    }
    Flush()
    {
        STZ vFlags
#ifdef PEEPHOLE  
#ifdef UNIVERSAL
        LDA #0b10000000
        ORA vFlags
        STA vFlags
#else
        SMB7 vFlags // flushing
#endif        
        LDX #0
        loop
        {  
            PHX
            tryPeeps();
            PLX
            if (NC)
            {
                break; // no more optimizations
            }
            INX
        }
  #ifdef DEBUG
        if (BBS6, vFlags)
        {
            Print.NewLine();
        }
  #endif
#endif         
        
        flush();
    }
    // Number of argument bytes after each VCode (indexed by VOpCode)
    const byte[] vopArguments = {
        0,  // None
        0,  // PushNEXT
        0,  // PushTOP
        0,  // PopNEXT
        0,  // PopTOP
        1,  // PutNEXT
        1,  // GetNEXT
        0,  // IncNEXT
        0,  // DecNEXT
        0,  // PushC
        0,  // LongADD
        0,  // Discard
        1,  // Inc
        0,  // NEXTtoTOP
        0,  // TOPtoNEXT
        0,  // CtoNEXT
        1,  // PushBYTE
        1,  // BYTEtoNEXT
        1,  // GetTOP
        1,  // PutTOP
        0,  // Reserve
        0,  // NEXTZero
        2,  // PushWORD
        0,  // CtoONE
        2,  // WORDtoTOP
        1,  // LoadNEXT
        1,  // StoreNEXT
        1,  // PutZERO
        1,  // PutONE
        1,  // BYTEtoTOP
        0,  // LongSUB
        0,  // PushZero
        0,  // PushOne
        0,  // ZeroNEXT
        0,  // OneNEXT
        0,  // OneTOP
        0,  // PopBYTE
        1,  // GetBYTE
        1   // LongADDPut
    };
    
    // Generate the 6502 code for the VCodes in the buffer, then empty it
    // Output: C set on success, clear on failure
    flush()
    {
        IsEmpty();
        if (C) { return; }
        
        LDY #0
        loop
        {
   
#ifdef DEBUG
PHY
LDA # OpCode.NOP  
Gen6502.emitByte(); SEC PLY
#endif
            LDA [vcodeBuffer], Y
            AND # VOpCode.Bits
            STA vOpBits
            
            LDA [vcodeBuffer], Y
            AND # VOpCode.Mask
            STA vOpCode
            TAX
            INY
            
            TYA
            CLC
            ADC vopArguments, X
            PHA                    // index of the next VCode
            
            INY
            LDA [vcodeBuffer], Y   // second argument byte (MSB of a word), if any
            STA vzArgument1
            DEY
            LDA [vcodeBuffer], Y   // first argument byte (LSB or BP offset), if any
            
            flushOp();             // X = VOpCode, A = first argument
            PLY
            if (NC) { return; }
#ifdef DEBUG
PHY
LDA #OpCode.NOP  
Gen6502.emitByte(); SEC PLY
#endif

            CPY vcodeOffset
            if (Z) { break; }
        }
        STZ vcodeOffset
        clearPeeps();
        SEC
    }
    
    // Generate the 6502 code for one VCode (a jump table)
    // Input: X = VOpCode, A = first argument byte, vzArgument1 = second argument byte
    // Output: C set on success, clear on failure
    flushOp()
    {
        switch (X)
        {
            case VOpCode.PushNEXT:     { pushNEXT(); }
            case VOpCode.PushTOP:      { pushTOP(); }
            case VOpCode.PopNEXT:      { popNEXT(); }
            case VOpCode.PopTOP:       { popTOP(); }
            case VOpCode.PutNEXT:      { putNEXT(); }
            case VOpCode.GetNEXT:      { getNEXT(); }
            case VOpCode.IncNEXT:      { incNEXT(); }
            case VOpCode.DecNEXT:      { decNEXT(); }
            case VOpCode.PushC:        { pushC(); }
            case VOpCode.LongADD:      { longADD(); }
            case VOpCode.Discard:      { discard(); }
            case VOpCode.Inc:          { inc(); }
            case VOpCode.NEXTtoTOP:    { NEXTtoTOP(); }
            case VOpCode.TOPtoNEXT:    { TOPtoNEXT(); }
            case VOpCode.CtoNEXT:      { CtoNEXT(); }
            case VOpCode.PushBYTE:     { pushCHAR(); }
            case VOpCode.BYTEtoNEXT:   { BYTEtoNEXT(); }
            case VOpCode.GetTOP:       { getTOP(); }
            case VOpCode.PutTOP:       { putTOP(); }
            case VOpCode.Reserve:      { reserveSlot(); }
            case VOpCode.NEXTZero:     { nextZero(); }
            case VOpCode.PushWORD:     { pushWORD(); }
            case VOpCode.CtoONE:       { CtoONE(); }
            case VOpCode.WORDtoTOP:    { WORDtoTOP(); }
            case VOpCode.LoadNEXT:     { loadNEXT(); }
            case VOpCode.StoreNEXT:    { storeNEXT(); }
            case VOpCode.PutZERO:      { putZERO(); }
            case VOpCode.PutONE:       { putONE(); }
            case VOpCode.BYTEtoTOP:    { BYTEtoTOP(); }
            case VOpCode.LongSUB:      { longSUB(); }
            case VOpCode.PushZero:     { pushZero(); }
            case VOpCode.PushOne:      { pushOne(); }
            case VOpCode.ZeroNEXT:     { zeroNEXT(); }
            case VOpCode.OneNEXT:      { oneNEXT(); }
            case VOpCode.OneTOP:       { oneTOP(); }
            case VOpCode.PopBYTE:      { popBYTE(); }
            case VOpCode.GetBYTE:      { getBYTE(); }
            case VOpCode.LongADDPut:   { longADDPut(); }
            default:                 { notImplemented(); }
        }
    }
    
    notImplemented()
    {
#ifdef DEBUG
TXA Print.Hex(); LDA #'v' Print.Char();LDA #'c' Print.Char();
#endif
        LDA #Error.NotImplemented
        Errors.ShowIDX();
        loop { }
    }
    
    clearPeeps()
    {
        STZ peep0
        STZ peep1
        STZ peep2
        STZ peep3
        STZ peep4
        STZ peep5
        STZ peep6
        STZ peep7
    }
    
    pushPeep() // A
    {
        PHA
        LDA peep6
        STA peep7
        LDA peep5
        STA peep6
        LDA peep4
        STA peep5
        LDA peep3
        STA peep4
        LDA peep2
        STA peep3
        LDA peep1
        STA peep2
        LDA peep0
        STA peep1
        PLA
        STA peep0
    }
    
    popPeep()
    {
        LDA peep1
        STA peep0
        LDA peep2
        STA peep1
        LDA peep3
        STA peep2
        LDA peep4
        STA peep3
        LDA peep5
        STA peep4
        LDA peep6
        STA peep5
        LDA peep7
        STA peep6
        STZ peep7
    }
    
#ifdef DEBUG
    dumpPeeps()
    {
        CPX #0
        if (NZ)
        {
            Print.Space(); LDA #'>' Print.Char(); Print.Space();
        }
        
        LDA peep0
        if (NZ)
        {
            TXA
            ORA peep1
            if (NZ) // at least two (or X != 0)
            {
                CPX #0
                if (Z)
                {
                    Print.NewLine();
                }
                
                LDA peep7
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep6
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep5
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep4
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep3
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep2
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep1
                if (NZ)
                {
                    printPeep(); Print.Space();
                }
                
                LDA peep0
                printPeep(); Print.Space();
                
                SMB6 vFlags
            }
        }
    }
#endif
    // X = number of laps
    tryPeeps()
    {
#ifdef DEBUG
        dumpPeeps();
#endif  
        loop
        {
            LDA peep0
            switch (A)
            {
                case VOpCode.PopBYTE:
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.PushNEXT | VOpCode.Int):
                        case (VOpCode.PushNEXT | VOpCode.SInt):
                        case (VOpCode.PushNEXT | VOpCode.Long):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.GetNEXT | VOpCode.Int):
                                case (VOpCode.GetNEXT | VOpCode.SInt):
                                case (VOpCode.GetNEXT | VOpCode.Long):
                                {
                                    BIT vFlags if (MI) // Flushing
                                    {
                                        // GetNEXT, PushNEXT, PopBYTE -> GetBYTE
                                        DEC vcodeOffset
                                        DEC vcodeOffset
                                        LDY vcodeOffset
                                        DEY
                                        DEY
                                        popPeep();
                                        popPeep();
                                        popPeep();
                                        LDA # VOpCode.GetBYTE
                                        STA [vcodeBuffer], Y
                                        pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'U' Print.Char();
#endif                            
                                        SEC
                                        break;
                                    }
                                }
                            }
                        }
                    }
                }
                case VOpCode.Discard:
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.PushNEXT | VOpCode.Long):
                        case (VOpCode.PushNEXT | VOpCode.Int):
                        case (VOpCode.PushNEXT | VOpCode.SInt):
                        case (VOpCode.PushTOP  | VOpCode.Long):
                        case (VOpCode.PushTOP  | VOpCode.Int):
                        case (VOpCode.PushTOP | VOpCode.SInt):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // PushNEXT, Discard -> NOP
                                DEC vcodeOffset
                                DEC vcodeOffset
                                popPeep();
                                popPeep();
#ifdef DEBUG
Print.Space(); LDA #'A' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        
                        case (VOpCode.PutNEXT | VOpCode.Int):
                        case (VOpCode.PutNEXT | VOpCode.SInt):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.IncNEXT | VOpCode.Int):
                                case (VOpCode.IncNEXT | VOpCode.SInt):
                                {
                                    LDA peep3
                                    switch (A)
                                    {
                                        case (VOpCode.PushNEXT | VOpCode.Int):
                                        case (VOpCode.PushNEXT | VOpCode.SInt):
                                        {
                                            LDA peep4
                                            switch (A)
                                            {
                                                case (VOpCode.GetNEXT | VOpCode.Int):
                                                case (VOpCode.GetNEXT | VOpCode.SInt):
                                                {
                                                    BIT vFlags if (MI) // Flushing
                                                    {
                                                        // GetNEXT[BP+offset] + PushNEXT + IncNEXT + PutNEXT[BP+offset] + Discard -> Inc[BP+offset]                                                    
                                                        //                      1 byte     1 byte    2 bytes              1 byte     = 5 bytes to remove
                                                        //
                                                        // decrement vcodeOffset by 5
                                                        // then modify [vcodeOffset-2]
                                                        
                                                        clearPeeps();
                                                        SEC
                                                        LDA vcodeOffset
                                                        SBC #5
                                                        STA vcodeOffset
                                                        LDY vcodeOffset
                                                        DEY
                                                        DEY
                                                        LDA # (VOpCode.Inc | VOpCode.Int)
                                                        STA [vcodeBuffer], Y
                                                        pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'G' Print.Char();LDA #'2' Print.Char();
#endif                                               
                                                        SEC
                                                        break;   
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    
                        
                        case (VOpCode.PutNEXT | VOpCode.Long):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.IncNEXT | VOpCode.Long):
                                {
                                    LDA peep3
                                    switch (A)
                                    {
                                        case (VOpCode.PushNEXT | VOpCode.Long):
                                        {
                                            LDA peep4
                                            switch (A)
                                            {
                                                case (VOpCode.GetNEXT | VOpCode.Long):
                                                {
                                                    BIT vFlags if (MI) // Flushing
                                                    {
                                                        // GetNEXT[BP+offset] + PushNEXT + IncNEXT + PutNEXT[BP+offset] + Discard -> Inc[BP+offset]                                                    
                                                        //                      1 byte     1 byte    2 bytes              1 byte     = 5 bytes to remove
                                                        //
                                                        // decrement vcodeOffset by 5
                                                        // then modify [vcodeOffset-2]
                                                        
                                                        clearPeeps();
                                                        SEC
                                                        LDA vcodeOffset
                                                        SBC #5
                                                        STA vcodeOffset
                                                        LDY vcodeOffset
                                                        DEY
                                                        DEY
                                                        LDA # (VOpCode.Inc | VOpCode.Long)
                                                        STA [vcodeBuffer], Y
                                                        pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'G' Print.Char();LDA #'1' Print.Char();
#endif                                               
                                                        SEC
                                                        break; 
                                                    }  
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                case (VOpCode.PopNEXT | VOpCode.Long):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.PushOne | VOpCode.Long):
                        {
                            // PushOne, PopNEXT -> OneNEXT
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # VOpCode.OneNEXT
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'S' Print.Char(); LDA #'2' Print.Char();
#endif    
                            SEC
                            break;
                        }
                        case (VOpCode.PushZero | VOpCode.Long):
                        {
                            // PushZero, PopNEXT -> ZeroNEXT
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # VOpCode.ZeroNEXT
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'S' Print.Char(); LDA #'1' Print.Char();
#endif    
                            SEC
                            break;
                        }
                        case (VOpCode.WORDtoTOP | VOpCode.Long):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.PushNEXT | VOpCode.Int):
                                case (VOpCode.PushNEXT | VOpCode.SInt):
                                {
                                    LDA peep3
                                    switch (A)
                                    {   
                                        case (VOpCode.GetNEXT | VOpCode.Int):
                                        case (VOpCode.GetNEXT | VOpCode.SInt):
                                        {    
                                            // GetNEXT, PushNEXT, WORDtoTOP, PopNEXT -> GetNEXT, WORDtoTOP
                                            popPeep();
                                            popPeep();
                                            popPeep();
                                            DEC vcodeOffset
                                            DEC vcodeOffset
                                            LDY vcodeOffset
                                            LDA [vcodeBuffer], Y // Word MSB
                                            STA ZP.ACCH
                                            DEY
                                            LDA [vcodeBuffer], Y // Word LSB
                                            STA ZP.ACCL
                                            LDA ZP.ACCH
                                            STA [vcodeBuffer], Y // Word MSB
                                            DEY
                                            LDA ZP.ACCL
                                            STA [vcodeBuffer], Y // Word LSB
                                            DEY
                                            LDA # VOpCode.WORDtoTOP
                                            STA [vcodeBuffer], Y
                                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'R' Print.Char();LDA #'1' Print.Char();
#endif    
                                            SEC
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                        case (VOpCode.BYTEtoTOP | VOpCode.Long):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.PushNEXT | VOpCode.Int):
                                case (VOpCode.PushNEXT | VOpCode.SInt):
                                {
                                    LDA peep3
                                    switch (A)
                                    {   
                                        case (VOpCode.GetNEXT | VOpCode.Int):
                                        case (VOpCode.GetNEXT | VOpCode.SInt):
                                        {    
                                            // GetNEXT, PushNEXT, BYTEtoTOP, PopNEXT -> GetNEXT, WORDtoTOP
                                            popPeep();
                                            popPeep();
                                            popPeep();
                                            DEC vcodeOffset
                                            DEC vcodeOffset
                                            LDY vcodeOffset
                                            LDA [vcodeBuffer], Y // Word LSB
                                            DEY
                                            STA [vcodeBuffer], Y // Word LSB
                                            DEY
                                            LDA # VOpCode.BYTEtoTOP
                                            STA [vcodeBuffer], Y
                                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'R' Print.Char();LDA #'2' Print.Char();
#endif    
                                            SEC
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                        case (VOpCode.GetTOP | VOpCode.Long):
                        case (VOpCode.GetTOP | VOpCode.Int):
                        case (VOpCode.GetTOP | VOpCode.SInt):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.PushNEXT | VOpCode.Long):
                                {     
                                    // PushNEXT, GetTOP, PopNEXT -> PutTOP
                                    LDA peep1
                                    PHA
                                    
                                    popPeep();
                                    popPeep();
                                    popPeep();
                                    DEC vcodeOffset
                                    DEC vcodeOffset
                                    LDY vcodeOffset
                                    LDA  [vcodeBuffer], Y // PutTOP offset
                                    DEY
                                    STA  [vcodeBuffer], Y
                                    DEY
                                    //LDA # (VOpCode.GetTOP | VOpCode.Long)
                                    PLA
                                    STA  [vcodeBuffer], Y
                                    pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'L' Print.Char();
#endif                            
                                    SEC
                                    break;
                                }
                            }
                        }
                        case (VOpCode.PushNEXT | VOpCode.Long):
                        {
                            // PushNEXT, PopNEXT -> NOP
                            DEC vcodeOffset
                            DEC vcodeOffset
                            popPeep();
                            popPeep();
#ifdef DEBUG
Print.Space(); LDA #'B' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushNEXT | VOpCode.Int):
                        case (VOpCode.PushNEXT | VOpCode.SInt):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.GetNEXT | VOpCode.Int):
                                case (VOpCode.GetNEXT | VOpCode.SInt):
                                {
                                    BIT vFlags if (MI) // Flushing
                                    {
                                        // GetNEXT, PushNEXT, PopNEXT -> GetNEXT
                                        popPeep();
                                        popPeep();
                                        DEC vcodeOffset
                                        DEC vcodeOffset
#ifdef DEBUG
Print.Space(); LDA #'X' Print.Char();
#endif                                  
                                        SEC
                                        break;  
                                    }
                                }
                            }
                        }
                        case (VOpCode.PushC | VOpCode.Long):
                        {
                            // PushC, PopNEXT -> CtoNEXT
                            popPeep();
                            popPeep();
                            DEC vcodeOffset // PopNEXT
                            LDY vcodeOffset
                            DEY
                            LDA # (VOpCode.CtoNEXT | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();

#ifdef DEBUG
Print.Space(); LDA #'C' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushBYTE | VOpCode.Long):
                        {
                            // PushBYTE, PopNEXT -> BYTEtoNEXT
                            popPeep();
                            popPeep();
                            DEC vcodeOffset // PopNEXT
                            LDY vcodeOffset
                            DEY // char argument
                            DEY 
                            LDA # (VOpCode.BYTEtoNEXT | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();

#ifdef DEBUG
Print.Space(); LDA #'D' Print.Char();LDA #'1' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushTOP | VOpCode.Long):
                        {
                            // PushTOP, PopNEXT -> TOPtoNEXT
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # (VOpCode.TOPtoNEXT | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'E' Print.Char();
#endif
                            SEC
                            break;
                        }
                        case (VOpCode.NEXTtoTOP | VOpCode.Int):
                        case (VOpCode.NEXTtoTOP | VOpCode.SInt):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.GetNEXT | VOpCode.Int):
                                case (VOpCode.GetNEXT | VOpCode.SInt):
                                {
                                    // GetNEXT, NEXTtoTOP, PopNEXT -> GetTOP, PopNEXT (keeping Int or SInt)
                                    LDA peep2
                                    AND # VOpCode.Bits
                                    ORA # VOpCode.GetTOP
                                    PHA
                                    popPeep();
                                    popPeep();
                                    popPeep();
                                    DEC vcodeOffset
                                    LDY vcodeOffset
                                    DEY
                                    LDA # (VOpCode.PopNEXT | VOpCode.Long)
                                    STA [vcodeBuffer], Y
                                    DEY
                                    DEY
                                    PLA
                                    STA [vcodeBuffer], Y
                                    pushPeep();
                                    LDA # (VOpCode.PopNEXT | VOpCode.Long)
                                    pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'V' Print.Char();LDA #'1' Print.Char();
#endif                                  
                                    SEC
                                    break;  
                                }
                            }
                        }
                        case (VOpCode.NEXTtoTOP | VOpCode.Long):
                        {
                            LDA peep2
                            switch (A)
                            {
                                case (VOpCode.GetNEXT | VOpCode.Long):
                                {
                                    // GetNEXT, NEXTtoTOP, PopNEXT -> GetTOP, PopNEXT
                                    popPeep();
                                    popPeep();
                                    popPeep();
                                    DEC vcodeOffset
                                    LDY vcodeOffset
                                    DEY
                                    LDA # (VOpCode.PopNEXT | VOpCode.Long)
                                    STA [vcodeBuffer], Y
                                    DEY
                                    DEY
                                    LDA # (VOpCode.GetTOP | VOpCode.Long)
                                    STA [vcodeBuffer], Y
                                    pushPeep();
                                    LDA # (VOpCode.PopNEXT | VOpCode.Long)
                                    pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'V' Print.Char();LDA #'2' Print.Char();
#endif
                                    SEC
                                    break;   
                                }
                            }
                        } // (VOpCode.NEXTtoTOP | VOpCode.Long)
                    } // switch (peep1)
                } // case (VOpCode.PopNEXT | VOpCode.Long):
                
                case (VOpCode.NEXTtoTOP | VOpCode.Int):
                case (VOpCode.NEXTtoTOP | VOpCode.SInt):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.GetNEXT | VOpCode.Int):
                        case (VOpCode.GetNEXT | VOpCode.SInt):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // GetNEXT, NEXTtoTOP -> GetTOP (keeping Int or SInt)
                                LDA peep1
                                AND # VOpCode.Bits
                                ORA # VOpCode.GetTOP
                                PHA
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                DEY // BP argument
                                DEY
                                PLA
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'O' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                    }
                }
                case (VOpCode.NEXTtoTOP | VOpCode.Long):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.GetNEXT | VOpCode.Long):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // GetNEXT, NEXTtoTOP -> GetTOP
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                DEY // BP argument
                                DEY
                                LDA # (VOpCode.GetTOP | VOpCode.Long)
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'H' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                    }
                }
                case (VOpCode.PutNEXT | VOpCode.Int):
                case (VOpCode.PutNEXT | VOpCode.SInt):
                {
                    LDA peep1
                    switch (A)
                    {
                        case VOpCode.ZeroNEXT:
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // ZeroNEXT, PutNEXT -> PutZERO
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # VOpCode.PutZERO
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'M' Print.Char(); LDA #'3' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        case VOpCode.OneNEXT:
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // OneNEXT, PutNEXT -> PutOne
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # VOpCode.PutONE
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'M' Print.Char(); LDA #'1' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        case (VOpCode.TOPtoNEXT | VOpCode.Long):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // TOPtoNEXT, PutNEXT -> PutTOP
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # (VOpCode.PutTOP | VOpCode.Int)
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'I' Print.Char();LDA #'2' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        case (VOpCode.BYTEtoNEXT | VOpCode.Long):
                        {
                            // BYTEtoNEXT, PutNEXT -> PutZERO | PutONE
                            LDY vcodeOffset
                            DEY
                            LDA [vcodeBuffer], Y // PutNEXT argument
                            TAX
                            DEY
                            DEY
                            LDA [vcodeBuffer], Y // BYTEtoNEXT argument
                            if (Z)
                            {
                                BIT vFlags if (MI) // Flushing
                                {
                                    popPeep();
                                    popPeep();
                                    TXA
                                    STA  [vcodeBuffer], Y // PutNEXT argument  
                                    DEY
                                    LDA #(VOpCode.PutZERO | VOpCode.Int)
                                    STA  [vcodeBuffer], Y
                                    pushPeep();
                                    DEC vcodeOffset
                                    DEC vcodeOffset
                                
#ifdef DEBUG
Print.Space(); LDA #'Q' Print.Char(); LDA #'1' Print.Char();
#endif      
                                    SEC
                                    break;
                                }
                            } 
                            CMP #1
                            if (Z)
                            {
                                BIT vFlags if (MI) // Flushing
                                {
                                    popPeep();
                                    popPeep();
                                    TXA
                                    STA  [vcodeBuffer], Y // PutNEXT argument  
                                    DEY
                                    LDA #(VOpCode.PutONE | VOpCode.Int)
                                    STA  [vcodeBuffer], Y
                                    pushPeep();
                                    DEC vcodeOffset
                                    DEC vcodeOffset
                                    
#ifdef DEBUG
Print.Space(); LDA #'Q' Print.Char(); LDA #'3' Print.Char(); 
#endif      
                                    SEC
                                    break;
                                }
                            }
                                                 
                        }
                    }
                }
                case (VOpCode.PutNEXT | VOpCode.Long):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.LongADD | VOpCode.Long):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // LongADD, PutNEXT -> LongADDPut
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # (VOpCode.LongADDPut | VOpCode.Long)
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'W' Print.Char();
#endif                            
                                SEC
                                break;                                
                            }
                        }
                        case VOpCode.ZeroNEXT:
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // ZeroNEXT, PutNEXT -> PutZERO
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # VOpCode.PutZERO
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'M' Print.Char(); LDA #'4' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        case VOpCode.OneNEXT:
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // OneNEXT, PutNEXT -> PutOne
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # VOpCode.PutONE
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'M' Print.Char(); LDA #'2' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                        case (VOpCode.BYTEtoNEXT | VOpCode.Long):
                        {
                            // BYTEtoNEXT, PutNEXT -> PutZERO
                            LDY vcodeOffset
                            DEY
                            LDA [vcodeBuffer], Y // PutNEXT argument
                            TAX
                            DEY
                            DEY
                            LDA [vcodeBuffer], Y // BYTEtoNEXT argument
                            if (Z)
                            {
                                BIT vFlags if (MI) // Flushing
                                {
                                    popPeep();
                                    popPeep();
                                    TXA
                                    STA  [vcodeBuffer], Y // PutNEXT argument  
                                    DEY
                                    LDA #(VOpCode.PutZERO | VOpCode.Long)
                                    STA  [vcodeBuffer], Y
                                    pushPeep();
                                    DEC vcodeOffset
                                    DEC vcodeOffset
#ifdef DEBUG
Print.Space(); LDA #'Q' Print.Char(); LDA #'2' Print.Char(); 
#endif
                                    SEC
                                    break;
                                }
                            }   
                            CMP #1
                            if (Z)
                            {
                                BIT vFlags if (MI) // Flushing
                                {
                                    popPeep();
                                    popPeep();
                                    TXA
                                    STA  [vcodeBuffer], Y // PutNEXT argument  
                                    DEY
                                    LDA #(VOpCode.PutONE | VOpCode.Long)
                                    STA  [vcodeBuffer], Y
                                    pushPeep();
                                    DEC vcodeOffset
                                    DEC vcodeOffset
#ifdef DEBUG
Print.Space(); LDA #'Q' Print.Char(); LDA #'4' Print.Char(); 
#endif             
                                    SEC
                                    break;
                                }
                            } 
                        }
                        case (VOpCode.TOPtoNEXT | VOpCode.Long):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // DEFECT: see (c = fgetc(fp)) != -1
                                // TOPtoNEXT, PutNEXT -> PutTOP
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                LDA [vcodeBuffer], Y // BP argument 
                                DEY 
                                STA [vcodeBuffer], Y // BP argument 
                                DEY
                                LDA # (VOpCode.PutTOP | VOpCode.Long)
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'I' Print.Char();LDA #'1' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                    }
                }
                case (VOpCode.PopTOP | VOpCode.Int):
                case (VOpCode.PopTOP | VOpCode.SInt):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.PushOne | VOpCode.Long):
                        case (VOpCode.PushOne | VOpCode.Int):
                        case (VOpCode.PushOne | VOpCode.SInt):
                        {
                            // PushOne, PopTOP -> OneTOP
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # VOpCode.OneTOP
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'S' Print.Char(); LDA #'3' Print.Char();
#endif    
                            SEC
                            break;
                        }
                        case (VOpCode.PushNEXT | VOpCode.Int):
                        case (VOpCode.PushNEXT | VOpCode.SInt):
                        {
                            // PushNEXT, PopTOP -> NEXTtoTOP (keeping Int or SInt)
                            LDA peep1
                            AND # VOpCode.Bits
                            ORA # VOpCode.NEXTtoTOP
                            PHA
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            PLA
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'N' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                    }
                }
                case (VOpCode.PopTOP | VOpCode.Long):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.PushOne | VOpCode.Long):
                        case (VOpCode.PushOne | VOpCode.Int):
                        case (VOpCode.PushOne | VOpCode.SInt):
                        {
                            // PushOne, PopTOP -> OneTOP
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # VOpCode.OneTOP
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'S' Print.Char(); LDA #'3' Print.Char();
#endif    
                            SEC
                            break;
                        }
                        case VOpCode.ZeroNEXT:
                        {
                            // ZeroNEXT, PopTOP -> PopTOP, ZeroNEXT
                            popPeep();
                            popPeep();
                            LDY vcodeOffset
                            DEY
                            LDA # VOpCode.ZeroNEXT
                            STA [vcodeBuffer], Y
                            DEY
                            LDA # (VOpCode.PopTOP | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();
                            LDA # VOpCode.ZeroNEXT
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'T' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushNEXT | VOpCode.Int):
                        case (VOpCode.PushNEXT | VOpCode.SInt):
                        {
                            // PushNEXT, PopTOP -> NEXTtoTOP (keeping Int or SInt)
                            LDA peep1
                            AND # VOpCode.Bits
                            ORA # VOpCode.NEXTtoTOP
                            PHA
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            PLA
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'P' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushNEXT | VOpCode.Long):
                        {
                            // PushNEXT, PopTOP -> NEXTtoTOP
                            popPeep();
                            popPeep();
                            DEC vcodeOffset
                            LDY vcodeOffset
                            DEY
                            LDA # (VOpCode.NEXTtoTOP | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'F' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushBYTE | VOpCode.Long):
                        {
                            // PushBYTE, PopTOP -> BYTEtoTOP
                            popPeep();
                            popPeep();
                            DEC vcodeOffset // PopTOP
                            LDY vcodeOffset
                            DEY // char argument
                            DEY 
                            LDA # (VOpCode.BYTEtoTOP | VOpCode.Long)
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'D' Print.Char();LDA #'2' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                        case (VOpCode.PushWORD | VOpCode.Long):
                        {
                            // PushWORD, PopTOP -> WORDtoTOP
                            popPeep();
                            popPeep();
                            DEC vcodeOffset // PopTOP
                            LDY vcodeOffset
                            DEY // MSB argument
                            DEY // LSB argument
                            DEY 
                            LDA # (VOpCode.WORDtoTOP | VOpCode.Long)
                            ORA vOpBits
                            STA [vcodeBuffer], Y
                            pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'K' Print.Char();
#endif                            
                            SEC
                            break;
                        }
                    }
                    
                }
                case (VOpCode.NEXTZero | VOpCode.Long):
                {
                    LDA peep1
                    switch (A)
                    {
                        case (VOpCode.CtoNEXT | VOpCode.Long):
                        {
                            BIT vFlags if (MI) // Flushing
                            {
                                // CtoNEXT, NEXTZero -> CtoONE
                                popPeep();
                                popPeep();
                                DEC vcodeOffset
                                LDY vcodeOffset
                                DEY
                                LDA # (VOpCode.CtoONE | VOpCode.Long)
                                ORA vOpBits
                                STA [vcodeBuffer], Y
                                pushPeep();
#ifdef DEBUG
Print.Space(); LDA #'J' Print.Char();
#endif                            
                                SEC
                                break;
                            }
                        }
                    }
                }
            }
            
            CLC
            break;
        } // single exit
    }
    
    addVCode()
    {
        STZ vFlags
        
        PHY // possible MSB
        PHA // BP offset or LSB
        PHX // VOpCode
        
        LDY vcodeOffset
        CPY #250
        if (C) // >= 250
        {
            flush(); if (NC) { PLX PLA PLY return; }
        }
        
        LDY vcodeOffset
        PLX // VOpCode
        TXA 
        AND # VOpCode.Mask
        STA vOpCode
        TXA 
        AND # VOpCode.Bits
        STA vOpBits
        
        LDY vcodeOffset
        TXA
        STA [vcodeBuffer], Y
        pushPeep(); // A -> peep0
        INC vcodeOffset
        
        PLA // BP offset or LSB
        PLY // possible MSB
        
        LDX vOpCode
        switch (X)
        {
            case VOpCode.GetNEXT:
            case VOpCode.GetTOP:
            case VOpCode.PutNEXT:
            case VOpCode.PutZERO:
            case VOpCode.PutONE:
            case VOpCode.PutTOP:
            case VOpCode.LoadNEXT:
            case VOpCode.StoreNEXT:
            {
                // offset argument
                LDY vcodeOffset
                STA [vcodeBuffer], Y
                INC vcodeOffset
            }
            case VOpCode.PushBYTE:
            {
                // char argument
                LDY vcodeOffset
                STA [vcodeBuffer], Y
                INC vcodeOffset
            }
            case VOpCode.PushWORD:
            {
                // word argument
                PHY // MSB
                LDY vcodeOffset
                STA [vcodeBuffer], Y // LSB
                INC vcodeOffset
                PLA // MSB
                LDY vcodeOffset
                STA [vcodeBuffer], Y // MSB
                INC vcodeOffset
            }
        }
#ifdef PEEPHOLE        
        LDX #0
        loop
        {  
            PHX
            tryPeeps();
            PLX
            if (NC)
            {
                break; // no more optimizations
            }
            INX
        }
#endif        
        SEC
    }
    
    PushC()
    {
        LDX # (VOpCode.PushC | VOpCode.Long)
        addVCode();
    }
    Discard()
    {
        LDX # (VOpCode.Discard | VOpCode.Void)
        addVCode();
    }
    Reserve()
    {
        LDX # (VOpCode.Reserve | VOpCode.Void)
        addVCode();
    }
    NEXTZero()
    {
        LDX # (VOpCode.NEXTZero | VOpCode.Long)
        addVCode();
    }
    
    
    LongADD()
    {
        LDX # (VOpCode.LongADD | VOpCode.Long)
        addVCode();
    }
    LongSUB()
    {
        LDX # (VOpCode.LongSUB | VOpCode.Long)
        addVCode();
    }
    
    buildTypeX()
    {
        PHA
        TXA
        ORA VCode.VarType
        TAX
        PLA
    }
    PushNEXT()
    {
        LDX # VOpCode.PushNEXT
        buildTypeX();
        addVCode();
    }
    PopNEXT()
    {
        LDX # VOpCode.PopNEXT
        buildTypeX();
        addVCode();
    }
    PopBYTE()
    {
        LDX # VOpCode.PopBYTE
        addVCode();
    }
    PushTOP()
    {
        LDX # VOpCode.PushTOP
        buildTypeX();
        addVCode();
    }
    PopTOP()
    {
        LDX # VOpCode.PopTOP
        buildTypeX();
        addVCode();
    }
    GetNEXT() // A = BP offset
    {
        LDX # VOpCode.GetNEXT
        buildTypeX();
        addVCode();
    }
    GetTOP() // A = BP offset
    {
        LDX # VOpCode.GetTOP
        buildTypeX();
        addVCode();
    }
    PutNEXT() // A = BP offset
    {
        LDX # VOpCode.PutNEXT
        buildTypeX();
        addVCode();
    }
    PutZERO() // A = BP offset
    {
        LDX # VOpCode.PutZERO
        buildTypeX();
        addVCode();
    }
    PutONE() // A = BP offset
    {
        LDX # VOpCode.PutONE
        buildTypeX();
        addVCode();
    }
    PutTOP() // A = BP offset
    {
        LDX # VOpCode.PutTOP
        buildTypeX();
        addVCode();
    }
    LoadNEXT() // A = offset
    {
        LDX # VOpCode.LoadNEXT
        buildTypeX();
        addVCode();
    }
    StoreNEXT() // A = offset
    {
        LDX # VOpCode.StoreNEXT
        buildTypeX();
        addVCode();
    }
    IncNEXT()
    {
        LDX # VOpCode.IncNEXT
        buildTypeX();
        addVCode();
    }
    DecNEXT()
    {
        LDX # VOpCode.DecNEXT
        buildTypeX();
        addVCode();
    }
    
    
    PushBYTE() // A = char, top 24 bits are zero
    {
        switch (A)
        {
            case 0:
            {
                LDX # (VOpCode.PushZero | VOpCode.Long)
            }
            case 1:
            {
                LDX # (VOpCode.PushOne | VOpCode.Long)
            }
            default:
            {
                LDX # (VOpCode.PushBYTE | VOpCode.Long)
            }
        }
        
        addVCode();
    }
    
    PushZero() // 32 bits are zero
    {
        LDX # (VOpCode.PushZero | VOpCode.Long)
        addVCode();
    }
    PushOne() // 31 bits are zero
    {
        LDX # (VOpCode.PushOne | VOpCode.Long)
        addVCode();
    }
    
    
    
    
    PushWORD() // A = LSB, X = MSB, top 16 bits are zero
    {
        PHX
        PLY

        LDX # (VOpCode.PushWORD | VOpCode.Long)
        addVCode(); // A = LSB, Y = MSB
    }
    const byte[] CtoONERun1 = {
        4,  // length
        OpCode.LDA_IMM,
        0,
        OpCode.ADC_IMM,  // ADC #0 - adds carry flag to 0, giving 0 or 1
        0
    };
    
    CtoONE()
    {
        // Convert carry flag to 0 or 1
        // LDA #0
        LDA #(CtoONERun1 % 256)
        LDX #(CtoONERun1 / 256)
        Gen6502.emitRun();
    }
    const byte[] CtoNEXTRun1 = {
        12,  // length
        OpCode.LDA_IMM,
        0,
        OpCode.ADC_IMM,  // ADC #0 - adds carry flag to 0, giving 0 or 1
        0,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    CtoNEXT()
    {
        // Convert carry flag to 0 or 1
        // LDA #0
        LDA #(CtoNEXTRun1 % 256)
        LDX #(CtoNEXTRun1 / 256)
        Gen6502.emitRun();
    }
    
    const byte[] NEXTtoTOPRun1 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.STA_ZP,
        ZP.TOP0,
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.STA_ZP,
        ZP.TOP1
    };
    const byte[] NEXTtoTOPRun2 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.STA_ZP,
        ZP.TOP2,
        OpCode.LDA_ZP,
        ZP.NEXT3,
        OpCode.STA_ZP,
        ZP.TOP3
    };
    const byte[] NEXTtoTOPRun3 = {
        4,  // length
        OpCode.STZ_ZP,
        ZP.TOP2,
        OpCode.STZ_ZP,
        ZP.TOP3
    };
    
    NEXTtoTOP()
    {
        LDA #(NEXTtoTOPRun1 % 256)
        LDX #(NEXTtoTOPRun1 / 256)
        Gen6502.emitRun();
        
        LDA vOpBits
        switch (A)
        {
            case VOpCode.Long:
            {
                LDA #(NEXTtoTOPRun2 % 256)
                LDX #(NEXTtoTOPRun2 / 256)
            }
            case VOpCode.SInt:
            {
                LDA #(signTOPRun % 256)   // A = NEXT1 after NEXTtoTOPRun1
                LDX #(signTOPRun / 256)
            }
            default:
            {
                LDA #(NEXTtoTOPRun3 % 256)
                LDX #(NEXTtoTOPRun3 / 256)
            }
        }
        Gen6502.emitRun();
    }
    const byte[] TOPtoNEXTRun1 = {
        16,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.LDA_ZP,
        ZP.TOP2,
        OpCode.STA_ZP,
        ZP.NEXT2,
        OpCode.LDA_ZP,
        ZP.TOP3,
        OpCode.STA_ZP,
        ZP.NEXT3
    };
    
    TOPtoNEXT()
    {
        LDA #(TOPtoNEXTRun1 % 256)
        LDX #(TOPtoNEXTRun1 / 256)
        Gen6502.emitRun();
    }
    
    const byte[] BYTEtoNEXTRun1 = {
        7,  // length
        ZP.NEXT0,
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    BYTEtoNEXT() // A = char argument, top 24 bits are zero
    {
        STA vzArgument
        
        LDA vzArgument
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            Gen6502.emitByte();    
        }
        else
        {
            LDA #OpCode.LDA_IMM
            Gen6502.emitByte();
            LDA vzArgument
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
        }
        LDA #(BYTEtoNEXTRun1 % 256)
        LDX #(BYTEtoNEXTRun1 / 256)
        Gen6502.emitRun();
    }
    
    const byte[] BYTEtoTOPRun1 = {
        7,  // length
        ZP.TOP0,
        OpCode.STZ_ZP,
        ZP.TOP1,
        OpCode.STZ_ZP,
        ZP.TOP2,
        OpCode.STZ_ZP,
        ZP.TOP3
    };
    
    BYTEtoTOP() // A = char argument, top 24 bits are zero
    {
        STA vzArgument
        
        LDA vzArgument
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            Gen6502.emitByte();    
        }
        else
        {
            LDA #OpCode.LDA_IMM
            Gen6502.emitByte();
            LDA vzArgument
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
        }
        LDA #(BYTEtoTOPRun1 % 256)
        LDX #(BYTEtoTOPRun1 / 256)
        Gen6502.emitRun();
    }
    
    const byte[] WORDtoTOPRun1 = {
        5,  // length
        ZP.TOP1,
        OpCode.STZ_ZP,
        ZP.TOP2,
        OpCode.STZ_ZP,
        ZP.TOP3
    };
    
    WORDtoTOP() // A = LSB, vzArgument1 = MSB, top 16 bits are zero
    {
        STA vzArgument
               
        LDA vzArgument
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            Gen6502.emitByte();    
        }
        else
        {
            LDA #OpCode.LDA_IMM
            Gen6502.emitByte();
            LDA vzArgument
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
        }
        LDA # ZP.TOP0
        Gen6502.emitByte();
        
        LDA vzArgument1
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            Gen6502.emitByte();    
        }
        else
        {
            LDA #OpCode.LDA_IMM
            Gen6502.emitByte();
            LDA vzArgument1
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
        }
        LDA #(WORDtoTOPRun1 % 256)
        LDX #(WORDtoTOPRun1 / 256)
        Gen6502.emitRun();
    }
    
    const byte[] pushWORDRun1 = {
        3,  // length
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256)
    };
    const byte[] pushWORDRun2 = {
        3,  // length
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256)
    };
    const byte[] pushWORDRun3 = {
        6,  // length
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    pushWORD() // A = LSB, vzArgument1 = MSB
    {
        STA vzArgument
        
        // SP -> X
        LDA #OpCode.TSX  
        Gen6502.emitByte();
        
        LDA #OpCode.LDA_IMM
        Gen6502.emitByte();
        LDA vzArgument
        Gen6502.emitByte();
        LDA #OpCode.PHA
        Gen6502.emitByte();

        LDA vzArgument1
        if (NZ)
        {        
            LDA vzArgument
            CMP vzArgument1
            if (NZ)
            {
                LDA #OpCode.LDA_IMM
                Gen6502.emitByte();
                LDA vzArgument1
                Gen6502.emitByte();
            }
            
            LDA #(pushWORDRun1 % 256)
            LDX #(pushWORDRun1 / 256)
            Gen6502.emitRun();
        }
        else
        {
            LDA #(pushWORDRun2 % 256)
            LDX #(pushWORDRun2 / 256)
            Gen6502.emitRun();
        }
        
        LDA #(pushWORDRun3 % 256)
        LDX #(pushWORDRun3 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] pushCHARRun1 = {
        10,  // length
        OpCode.PHA,
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    pushCHAR() // A = char argument
    {
        STA vzArgument
        
        // SP -> X
        LDA #OpCode.TSX  
        Gen6502.emitByte();
        
        LDA #OpCode.LDA_IMM
        Gen6502.emitByte();
        LDA vzArgument
        Gen6502.emitByte();
        LDA #(pushCHARRun1 % 256)
        LDX #(pushCHARRun1 / 256)
        Gen6502.emitRun();

        SEC
    }
    
    const byte[] pushZeroRun1 = {
        13,  // length
        OpCode.TSX,
        OpCode.LDA_IMM,
        0,
        OpCode.PHA,
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    pushZero()
    {
        // SP -> X
        LDA #(pushZeroRun1 % 256)
        LDX #(pushZeroRun1 / 256)
        Gen6502.emitRun();
        SEC
    }
    
    const byte[] pushOneRun1 = {
        13,  // length
        OpCode.TSX,
        OpCode.LDA_IMM,
        1,
        OpCode.PHA,
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    pushOne()
    {
        // SP -> X
        LDA #(pushOneRun1 % 256)
        LDX #(pushOneRun1 / 256)
        Gen6502.emitRun();
        SEC
    }
    
    
    const byte[] pushNEXTRun1 = {
        19,  // length
        OpCode.TSX,
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.PHA,
        OpCode.LDA_ZP,  // Store NEXT1 to stack via pointer
        ZP.NEXT1,
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.LDA_ZP,  // Store NEXT2 to stack via pointer
        ZP.NEXT2,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ZP,  // Store NEXT3 to stack via pointer
        ZP.NEXT3,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to push 32-bit value from ZP.NEXT onto runtime stack
    pushNEXT()
    {
        // SP -> X
        LDA #(pushNEXTRun1 % 256)
        LDX #(pushNEXTRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] calculateBPOffsetRun1 = {
        3,  // length
        OpCode.LDX_ZP,
        Gen6502.runtimeBP,
        OpCode.INX
    };
    const byte[] calculateBPOffsetRun2 = {
        3,  // length
        OpCode.LDX_ZP,
        Gen6502.runtimeBP,
        OpCode.DEX
    };
    const byte[] calculateBPOffsetRun3 = {
        4,  // length
        OpCode.LDA_ZP,
        Gen6502.runtimeBP,
        OpCode.CLC,  // Add the offset
        OpCode.ADC_IMM
    };
    
    // Generate code to calculate effective X offset from BP
    // Input: A = logical offset (signed)
    // Output: Generated code leaves effective offset in X register
    //    
    //    Higher addresses (0x01FF)
    //    ...
    //    [Parameters]        ; BP+6, BP+7, etc (in caller's frame)
    //    [Return Address Hi] ; BP+2
    //    [Return Address Lo] ; BP+1
    //    [Old BP]            ; BP+0 <- BP points here
    //    [Local var 0-3]     ; BP-4 to BP-1 (first long)
    //    [Local var 4-7]     ; BP-8 to BP-5 (second long)
    //    ...
    //    Lower addresses (grows down)
    calculateBPOffset()
    {
        STA vzOffset  // Save logical offset
        switch (A)
        {
            case 0x00:
            {
                // 2 bytes, 3 cycles
                LDA #OpCode.LDX_ZP
                Gen6502.emitByte();
                LDA # Gen6502.runtimeBP
                Gen6502.emitByte();
            }
            case 0x01:
            {
                // 3 bytes, 5 cycles
                LDA #(calculateBPOffsetRun1 % 256)
                LDX #(calculateBPOffsetRun1 / 256)
                Gen6502.emitRun();
            }
            case 0x02:
            {
                // 4 bytes, 7 cycles
                LDA #(calculateBPOffsetRun1 % 256)
                LDX #(calculateBPOffsetRun1 / 256)
                Gen6502.emitRun();
                Gen6502.emitByte();
            }
            case 0x03:
            {
                // 5 bytes, 9 cycles
                LDA #(calculateBPOffsetRun1 % 256)
                LDX #(calculateBPOffsetRun1 / 256)
                Gen6502.emitRun();
                Gen6502.emitByte();
                Gen6502.emitByte();
            }
            case 0xFF:
            {
                // 3 bytes, 5 cycles
                LDA #(calculateBPOffsetRun2 % 256)
                LDX #(calculateBPOffsetRun2 / 256)
                Gen6502.emitRun();
            }
            case 0xFE:
            {
                // 4 bytes, 7 cycles
                LDA #(calculateBPOffsetRun2 % 256)
                LDX #(calculateBPOffsetRun2 / 256)
                Gen6502.emitRun();
                Gen6502.emitByte();
            }
            case 0xFD:
            {
                // 5 bytes, 9 cycles
                LDA #(calculateBPOffsetRun2 % 256)
                LDX #(calculateBPOffsetRun2 / 256)
                Gen6502.emitRun();
                Gen6502.emitByte();
                Gen6502.emitByte();
            }
            default:
            {
                // 6 bytes, 9 cycles
                
                // Load BP into A
                LDA #(calculateBPOffsetRun3 % 256)
                LDX #(calculateBPOffsetRun3 / 256)
                Gen6502.emitRun();
                
                // Calculate and emit the adjusted offset value
                LDA vzOffset
                // Now A contains either the original negative offset OR the adjusted positive offset
                Gen6502.emitByte();
                
                // Transfer result to X
                LDA # OpCode.TAX
                Gen6502.emitByte();
            }
        }
        
        SEC
    }
    
    const byte[] getNEXTRun1 = {
        10,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ABS_X,  // Load NEXT1 through pointer
        0,
        (StackPage1 / 256),
        OpCode.STA_ZP,
        ZP.NEXT1
    };
    const byte[] getNEXTRun2 = {
        10,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STA_ZP,
        ZP.NEXT2,
        OpCode.LDA_ABS_X,  // Load NEXT3 through pointer
        0,
        (StackPage3 / 256),
        OpCode.STA_ZP,
        ZP.NEXT3
    };
    const byte[] getNEXTRun3 = {
        4,  // length
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    // NEXT2-3 = the sign of NEXT1, which is in A (an int is signed)
    const byte[] signNEXTRun = {
        10,  // length
        OpCode.AND_IMM,
        0x80,
        OpCode.BPL,
        2,
        OpCode.LDA_IMM,
        0xFF,
        OpCode.STA_ZP,
        ZP.NEXT2,
        OpCode.STA_ZP,
        ZP.NEXT3
    };
    
    // Generate code to load ZP.NEXT from BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    getNEXT()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
                       
            // Load NEXT0 through pointer
            LDA #(getNEXTRun1 % 256)
            LDX #(getNEXTRun1 / 256)
            Gen6502.emitRun();
            
            LDA vOpBits
            switch (A)
            {
                case VOpCode.Long:
                {
                    // Load NEXT2 through pointer
                    LDA #(getNEXTRun2 % 256)
                    LDX #(getNEXTRun2 / 256)
                }
                case VOpCode.SInt:
                {
                    LDA #(signNEXTRun % 256)
                    LDX #(signNEXTRun / 256)
                }
                default:
                {
                    LDA #(getNEXTRun3 % 256)
                    LDX #(getNEXTRun3 / 256)
                }
            }
            Gen6502.emitRun();
            SEC
            break;
        } // single exit
    }
    
    const byte[] getBYTERun1 = {
        3,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage0 / 256)
    };
    
    // Generate code to load A from BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    getBYTE()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
                       
            // Load NEXT0 through pointer
            LDA #(getBYTERun1 % 256)
            LDX #(getBYTERun1 / 256)
            Gen6502.emitRun();
            SEC
            break;
        } // single exit
    }
    
    const byte[] getTOPRun1 = {
        20,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.STA_ZP,
        ZP.TOP0,
        OpCode.LDA_ABS_X,  // Load TOP1 through pointer
        0,
        (StackPage1 / 256),
        OpCode.STA_ZP,
        ZP.TOP1,
        OpCode.LDA_ABS_X,  // Load TOP2 through pointer
        0,
        (StackPage2 / 256),
        OpCode.STA_ZP,
        ZP.TOP2,
        OpCode.LDA_ABS_X,  // Load TOP3 through pointer
        0,
        (StackPage3 / 256),
        OpCode.STA_ZP,
        ZP.TOP3
    };
    
    // an int: TOP0-1 through pointer, TOP2-3 = the sign of TOP1
    const byte[] getTOPSIntRun = {
        20,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.STA_ZP,
        ZP.TOP0,
        OpCode.LDA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STA_ZP,
        ZP.TOP1,
        OpCode.AND_IMM,
        0x80,
        OpCode.BPL,
        2,
        OpCode.LDA_IMM,
        0xFF,
        OpCode.STA_ZP,
        ZP.TOP2,
        OpCode.STA_ZP,
        ZP.TOP3
    };
    // TOP2-3 = the sign of TOP1, which is in A (an int is signed)
    const byte[] signTOPRun = {
        10,  // length
        OpCode.AND_IMM,
        0x80,
        OpCode.BPL,
        2,
        OpCode.LDA_IMM,
        0xFF,
        OpCode.STA_ZP,
        ZP.TOP2,
        OpCode.STA_ZP,
        ZP.TOP3
    };
    
    // Generate code to load ZP.TOP from BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    getTOP()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
                       
            LDA vOpBits
            CMP # VOpCode.SInt
            if (Z)
            {
                // TOP0-1 through pointer, TOP2-3 = the sign of TOP1
                LDA #(getTOPSIntRun % 256)
                LDX #(getTOPSIntRun / 256)
                Gen6502.emitRun();
            }
            else
            {
                // Load TOP0 through pointer
                LDA #(getTOPRun1 % 256)
                LDX #(getTOPRun1 / 256)
                Gen6502.emitRun();
            }
            
            SEC
            break;
        } // single exit
    }
    
    
    
    
    const byte[] putNEXTRun1 = {
        9,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.STA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.LDA_ZP,  // Store NEXT1 through pointer
        ZP.NEXT1,
        OpCode.STA_ABS_X,
        0
    };
    const byte[] putNEXTRun2 = {
        10,  // length
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ZP,  // Store NEXT3 through pointer
        ZP.NEXT3,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to store ZP.NEXT at BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    putNEXT()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
            
            // Store NEXT0 through pointer
            LDA #(putNEXTRun1 % 256)
            LDX #(putNEXTRun1 / 256)
            Gen6502.emitRun();
            LDA # (StackPage1/ 256)
            Gen6502.emitByte();
            
            LDA vOpBits
            CMP # VOpCode.Long
            if (Z)
            {
            
                // Store NEXT2 through pointer
                LDA #(putNEXTRun2 % 256)
                LDX #(putNEXTRun2 / 256)
                Gen6502.emitRun();
            }
            else
            {
                LDA #(pushWORDRun3 % 256)
                LDX #(pushWORDRun3 / 256)
                Gen6502.emitRun();
            }
            
            SEC
            break;
        } // single exit
    }
    
    const byte[] putZERORun1 = {
        12,  // length
        OpCode.STZ_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to store 0 at BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    putZERO()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
            
            LDA #(putZERORun1 % 256)
            LDX #(putZERORun1 / 256)
            Gen6502.emitRun();
            
            SEC
            break;
        } // single exit
    }
    
    const byte[] putONERun1 = {
        14,  // length
        OpCode.LDA_IMM,
        1,
        OpCode.STA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.STZ_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to store 1 at BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    putONE()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
            
            LDA #(putONERun1 % 256)
            LDX #(putONERun1 / 256)
            Gen6502.emitRun();
            
            SEC
            break;
        } // single exit
    }
    
    const byte[] putTOPRun1 = {
        20,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,
        OpCode.STA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.LDA_ZP,  // Store TOP1 through pointer
        ZP.TOP1,
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.LDA_ZP,  // Store TOP2 through pointer
        ZP.TOP2,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ZP,  // Store TOP3 through pointer
        ZP.TOP3,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to store ZP.TOP at BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    putTOP()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset();
            if (NC) 
            {
                break;
            }
            
            // Store TOP0 through pointer
            LDA #(putTOPRun1 % 256)
            LDX #(putTOPRun1 / 256)
            Gen6502.emitRun();
            
            SEC
            break;
        } // single exit
    }
    
    const byte[] popTOPRun1 = {
        19,  // length
        OpCode.PLA,
        OpCode.TSX,  // SP points one past to the slot we are interested in // SP -> X
        OpCode.STA_ZP,  // STA ZP.TOP0
        ZP.TOP0,
        OpCode.LDA_ABS_X,  // Load TOP1 from stack via pointer
        0,
        (StackPage1 / 256),
        OpCode.STA_ZP,  // STA ZP.TOP1
        ZP.TOP1,
        OpCode.LDA_ABS_X,  // Load TOP2 from stack via pointer
        0,
        (StackPage2 / 256),
        OpCode.STA_ZP,  // STA ZP.TOP2
        ZP.TOP2,
        OpCode.LDA_ABS_X,  // Load TOP3 from stack via pointer
        0,
        (StackPage3 / 256),
        OpCode.STA_ZP,  // STA ZP.TOP3
        ZP.TOP3
    };
    
    // Generate code to pop 32-bit value from stack into ZP.TOP
    popTOP()
    {
        LDA #(popTOPRun1 % 256)
        LDX #(popTOPRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    
    const byte[] pushTOPRun1 = {
        19,  // length
        OpCode.TSX,
        OpCode.LDA_ZP,  // Store TOP0 to stack via pointer
        ZP.TOP0,
        OpCode.PHA,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.LDA_ZP,  // Store TOP2 to stack via pointer
        ZP.TOP2,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ZP,  // Store TOP3 to stack via pointer
        ZP.TOP3,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to push 32-bit value from ZP.TOP onto runtime stack
    pushTOP()
    {
        // SP -> X
        LDA #(pushTOPRun1 % 256)
        LDX #(pushTOPRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] popNEXTRun1 = {
        19,  // length
        OpCode.PLA,
        OpCode.TSX,  // SP points one past to the slot we are interested in // SP -> X
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ABS_X,  // Load NEXT1 from stack via pointer
        0,
        (StackPage1 / 256),
        OpCode.STA_ZP,  // STA ZP.NEXT1
        ZP.NEXT1,
        OpCode.LDA_ABS_X,  // Load NEXT2 from stack via pointer
        0,
        (StackPage2 / 256),
        OpCode.STA_ZP,  // STA ZP.NEXT2
        ZP.NEXT2,
        OpCode.LDA_ABS_X,  // Load NEXT3 from stack via pointer
        0,
        (StackPage3 / 256),
        OpCode.STA_ZP,  // STA ZP.NEXT3
        ZP.NEXT3
    };
    
    // Generate code to pop 32-bit value from stack into ZP.NEXT
    popNEXT()
    {
        
        LDA #(popNEXTRun1 % 256)
        LDX #(popNEXTRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    // Generate code to pop 8-bit value from stack into A
    popBYTE()
    {
        
        LDA #OpCode.PLA
        Gen6502.emitByte(); 
                
        SEC
    }
    
    const byte[] incNEXTRun1 = {
        25,  // length
        OpCode.CLC,
        OpCode.LDA_ZP,  // LDA ZP.NEXT0
        ZP.NEXT0,
        OpCode.ADC_IMM,  // ADC #1
        1,
        OpCode.STA_ZP,  // STA ZP.NEXT0
        ZP.NEXT0,
        OpCode.LDA_ZP,  // LDA ZP.NEXT1
        ZP.NEXT1,
        OpCode.ADC_IMM,  // ADC #0 (adds carry if any)
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT1
        ZP.NEXT1,
        OpCode.LDA_ZP,  // LDA ZP.NEXT2
        ZP.NEXT2,
        OpCode.ADC_IMM,  // ADC #0
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT2
        ZP.NEXT2,
        OpCode.LDA_ZP,  // LDA ZP.NEXT3
        ZP.NEXT3,
        OpCode.ADC_IMM,  // ADC #0
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT3
        ZP.NEXT3
    };
    
    // Generate code to increment 32-bit value in NEXT0-3
    incNEXT()
    {
        // CLC (clear carry)
        LDA #(incNEXTRun1 % 256)
        LDX #(incNEXTRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] decNEXTRun1 = {
        25,  // length
        OpCode.SEC,
        OpCode.LDA_ZP,  // LDA ZP.NEXT0
        ZP.NEXT0,
        OpCode.SBC_IMM,  // SBC #1
        1,
        OpCode.STA_ZP,  // STA ZP.NEXT0
        ZP.NEXT0,
        OpCode.LDA_ZP,  // LDA ZP.NEXT1
        ZP.NEXT1,
        OpCode.SBC_IMM,  // SBC #0 (subtracts borrow if any)
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT1
        ZP.NEXT1,
        OpCode.LDA_ZP,  // LDA ZP.NEXT2
        ZP.NEXT2,
        OpCode.SBC_IMM,  // SBC #0
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT2
        ZP.NEXT2,
        OpCode.LDA_ZP,  // LDA ZP.NEXT3
        ZP.NEXT3,
        OpCode.SBC_IMM,  // SBC #0
        0,
        OpCode.STA_ZP,  // STA ZP.NEXT3
        ZP.NEXT3
    };
    
    // Generate code to decrement 32-bit value in NEXT0-3
    decNEXT()
    {
        // SEC (set carry for subtraction)
        LDA #(decNEXTRun1 % 256)
        LDX #(decNEXTRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    discard()
    {
        LDA #OpCode.PLA  
        Gen6502.emitByte();
        SEC
    }
    reserveSlot()
    {
        // Allocate stack space for the variable - just push a dummy value
        LDA #OpCode.PHA  
        Gen6502.emitByte();
        SEC
    }
    
    const byte[] pushCRun1 = {
        17,  // length
        OpCode.TSX,
        OpCode.LDA_IMM,  // Convert carry flag to 0 or 1 // LDA #0
        0,
        OpCode.ADC_IMM,  // ADC #0 - adds carry flag to 0, giving 0 or 1
        0,
        OpCode.PHA,
        OpCode.LDA_IMM,
        0,
        OpCode.STA_ABS_X,  // Store 0 to stack via pointer
        0,
        (StackPage1 / 256),
        OpCode.STA_ABS_X,  // Store 0 to stack via pointer
        0,
        (StackPage2 / 256),
        OpCode.STA_ABS_X,  // Store 0 to stack via pointer
        0,
        (StackPage3 / 256)
    };
    
    pushC()
    {
        // SP -> X
        LDA #(pushCRun1 % 256)
        LDX #(pushCRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] longADDRun1 = {
        25,  // length
        OpCode.CLC,
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.ADC_ZP,
        ZP.TOP0,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.ADC_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.ADC_ZP,
        ZP.TOP2,
        OpCode.STA_ZP,
        ZP.NEXT2,
        OpCode.LDA_ZP,
        ZP.NEXT3,
        OpCode.ADC_ZP,
        ZP.TOP3,
        OpCode.STA_ZP,
        ZP.NEXT3
    };
    
    longADD()
    {
        
        // NEXT = NEXT + TOP
        LDA #(longADDRun1 % 256)
        LDX #(longADDRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] longADDPutRun1 = {
        29,  // length
        OpCode.CLC,
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.ADC_ZP,
        ZP.TOP0,
        OpCode.STA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.ADC_ZP,
        ZP.TOP1,
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.ADC_ZP,
        ZP.TOP2,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ZP,
        ZP.NEXT3,
        OpCode.ADC_ZP,
        ZP.TOP3,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    longADDPut()
    {
        // Calculate effective offset into X
        calculateBPOffset(); if (NC) { return; }
        
        // [X] = NEXT + TOP
        LDA #(longADDPutRun1 % 256)
        LDX #(longADDPutRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] longSUBRun1 = {
        25,  // length
        OpCode.SEC,
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.SBC_ZP,
        ZP.TOP0,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.SBC_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.SBC_ZP,
        ZP.TOP2,
        OpCode.STA_ZP,
        ZP.NEXT2,
        OpCode.LDA_ZP,
        ZP.NEXT3,
        OpCode.SBC_ZP,
        ZP.TOP3,
        OpCode.STA_ZP,
        ZP.NEXT3
    };
    
    longSUB()
    {
        
        // NEXT = NEXT - TOP
        LDA #(longSUBRun1 % 256)
        LDX #(longSUBRun1 / 256)
        Gen6502.emitRun();
        
        SEC
    }
    
    const byte[] incRun1 = {
        17,  // length
        OpCode.CLC,
        OpCode.LDA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.ADC_IMM,
        1,
        OpCode.STA_ABS_X,
        0,
        (StackPage0 / 256),
        OpCode.LDA_ABS_X,
        0,
        (StackPage1 / 256),
        OpCode.ADC_IMM,
        0,
        OpCode.STA_ABS_X,
        0,
        (StackPage1 / 256)
    };
    const byte[] incRun2 = {
        16,  // length
        OpCode.LDA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.ADC_IMM,
        0,
        OpCode.STA_ABS_X,
        0,
        (StackPage2 / 256),
        OpCode.LDA_ABS_X,
        0,
        (StackPage3 / 256),
        OpCode.ADC_IMM,
        0,
        OpCode.STA_ABS_X,
        0,
        (StackPage3 / 256)
    };
    
    // Generate code to increment 32 bit value at BP+offset
    // Input: A = signed BP offset (e.g., 0xFF for -1)
    inc()
    {
        loop
        {
            // Calculate effective offset into X
            calculateBPOffset(); if (NC) { break; }
            
            // CLC (clear carry)
            LDA #(incRun1 % 256)
            LDX #(incRun1 / 256)
            Gen6502.emitRun();
            
            LDA vOpBits
            CMP # VOpCode.Long
            if (Z)
            {
                LDA #(incRun2 % 256)
                LDX #(incRun2 / 256)
                Gen6502.emitRun();
            }
                     
            SEC
            break;
        } // single exit
    }
    
    const byte[] nextZeroRun1 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.ORA_ZP,
        ZP.NEXT1,
        OpCode.ORA_ZP,
        ZP.NEXT2,
        OpCode.ORA_ZP,
        ZP.NEXT3
    };
    
    // Test if NEXT is zero (false)
    nextZero()
    {
        loop
        {
            // Test if NEXT is zero (false)
            LDA #(nextZeroRun1 % 256)
            LDX #(nextZeroRun1 / 256)
            Gen6502.emitRun();
            
            SEC
            break;
        }
    }
    
    // Generate code to load from zero page into ZP.NEXT
    loadNEXT()
    {
        STA ZP.TEMP
        loop
        {
            LDA #OpCode.LDA_ZP
            Gen6502.emitByte();
            LDA ZP.TEMP
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
            LDA #ZP.NEXT0
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #OpCode.LDA_ZP
            Gen6502.emitByte();
            LDA ZP.TEMP
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
            LDA #ZP.NEXT1
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #OpCode.LDA_ZP
            Gen6502.emitByte();
            LDA ZP.TEMP
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
            LDA #ZP.NEXT2
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #OpCode.LDA_ZP
            Gen6502.emitByte();
            LDA ZP.TEMP
            Gen6502.emitByte();
            LDA #OpCode.STA_ZP
            Gen6502.emitByte();
            LDA #ZP.NEXT3
            Gen6502.emitByte();
            
            break;
        } // single exit
    }
    
    const byte[] zeroNEXTRun1 = {
        8,  // length
        OpCode.STZ_ZP,
        ZP.NEXT0,
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    zeroNEXT()
    {
        STA ZP.TEMP
        loop
        {
            LDA #(zeroNEXTRun1 % 256)
            LDX #(zeroNEXTRun1 / 256)
            Gen6502.emitRun();
            
            break;
        } // single exit
    }
    
    const byte[] oneNEXTRun1 = {
        10,  // length
        OpCode.LDA_IMM,
        1,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    oneNEXT()
    {
        STA ZP.TEMP
        loop
        {
            LDA #(oneNEXTRun1 % 256)
            LDX #(oneNEXTRun1 / 256)
            Gen6502.emitRun();
            
            break;
        } // single exit
    }
    
    const byte[] oneTOPRun1 = {
        10,  // length
        OpCode.LDA_IMM,
        1,
        OpCode.STA_ZP,
        ZP.TOP0,
        OpCode.STZ_ZP,
        ZP.TOP1,
        OpCode.STZ_ZP,
        ZP.TOP2,
        OpCode.STZ_ZP,
        ZP.TOP3
    };
    
    oneTOP()
    {
        STA ZP.TEMP
        loop
        {
            LDA #(oneTOPRun1 % 256)
            LDX #(oneTOPRun1 / 256)
            Gen6502.emitRun();
            
            break;
        } // single exit
    }
    
    const byte[] storeNEXTRun1 = {
        3,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,
        OpCode.STA_ZP
    };
    const byte[] storeNEXTRun2 = {
        3,  // length
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.STA_ZP
    };
    const byte[] storeNEXTRun3 = {
        3,  // length
        OpCode.LDA_ZP,
        ZP.NEXT2,
        OpCode.STA_ZP
    };
    const byte[] storeNEXTRun4 = {
        3,  // length
        OpCode.LDA_ZP,
        ZP.NEXT3,
        OpCode.STA_ZP
    };
    
    // Generate code to store from ZP.NEXT to zero page
    storeNEXT()  // Input: A = ZP base address
    {
        STA ZP.TEMP
        
        loop
        {
            LDA #(storeNEXTRun1 % 256)
            LDX #(storeNEXTRun1 / 256)
            Gen6502.emitRun();
            LDA ZP.TEMP
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #(storeNEXTRun2 % 256)
            LDX #(storeNEXTRun2 / 256)
            Gen6502.emitRun();
            LDA ZP.TEMP
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #(storeNEXTRun3 % 256)
            LDX #(storeNEXTRun3 / 256)
            Gen6502.emitRun();
            LDA ZP.TEMP
            Gen6502.emitByte();
            
            INC ZP.TEMP
            LDA #(storeNEXTRun4 % 256)
            LDX #(storeNEXTRun4 / 256)
            Gen6502.emitRun();
            LDA ZP.TEMP
            Gen6502.emitByte();
            
            break;
        } // single exit
    }
}
