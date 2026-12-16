unit Emit
{
    // hc3's emitter (src/Hopper6502.Hopper/Compiler/Emitter.cs): each function's instructions, labels
    // and jumps as items, the two fusions (PUSHL PUSHL is PUSHL2; PUSHL then ADDI, ADDUI, SUBI or
    // SUBUI is PADDI, PADDUI, PSUBI or PSUBUI), each jump short or long as its reach needs (Relax),
    // and the function as hasm source (Write). Every function's items are kept until the end: the
    // program's strings go before its code.
    //
    // An item, 12 bytes:
    //   0  what: ILabel, IOp, IJump or IRelease
    //   label:   1-2 its number
    //   op:      1 the opcode's byte, 2 1 for an EXT opcode; 3 the first part's kind (Part...), 4-5
    //            its value; 6 the second part's kind, 7-8 its value; 9 its size once sizeOf has
    //            worked it out (0 before: Relax asks for it again and again); 10 ASETGLB's byte
    //   jump:    1 its kind (Jump...), 2 the compare (an opcode byte), 4-5 the label, 6 1 when long,
    //            7 the local's part kind, 8-9 its value, 10-11 the constant, 3 1 when it is
    //            negative (JumpLocal)
    //   release: every object slot let go (the RELLs Finish puts there)
    //   place:   (-g only) 1 the file, 2-3 the line the next instructions come from (Emitter's
    //            Place); made just before an instruction, jump or release when the place changed
    // A part's kind: PNumber (a number), PSlot ("@k": an argument, k past the locals), PGlobal (a
    // global: its declaration), PFunction (a method: its declaration), PString ("Str.n"),
    // PDescriptor ("Desc.T": a record's declaration), PConstructor ("New.T"), PLabel ("Ln").

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte ILabel   = 1;
    const byte IOp      = 2;
    const byte IJump    = 3;
    const byte IRelease = 4;
    const byte IPlace   = 5;

    const byte[] place  = { 0xFF, 0, 0 };   // the place the next items come from (file 0xFF: none)
    const byte[] marked = { 0xFE, 0, 0 };   // the place last marked in the function

    const byte JAlways       = 0;
    const byte JIfZero       = 1;
    const byte JIfNotZero    = 2;
    const byte JCompare      = 3;
    const byte JCompareLocal = 4;

    const byte PNone        = 0;
    const byte PNumber      = 1;
    const byte PSlot        = 2;
    const byte PGlobal      = 3;
    const byte PFunction    = 4;
    const byte PString      = 5;
    const byte PDescriptor  = 6;
    const byte PConstructor = 7;
    const byte PLabel       = 8;

    const byte ItemSize = 12;

    const byte emitSlots = 0x80;            // 0x80-0x9F
    const uint item      = emitSlots+0;     // an item being made or looked at
    const byte itemL     = emitSlots+0;
    const byte itemH     = emitSlots+1;
    const byte freeL     = emitSlots+2;     // where the next item goes
    const byte freeH     = emitSlots+3;
    const byte limitL    = emitSlots+4;
    const byte limitH    = emitSlots+5;
    const byte firstL    = emitSlots+6;     // the current function's first item
    const byte firstH    = emitSlots+7;
    const byte LabelsL   = emitSlots+8;     // the current function's labels so far
    const byte LabelsH   = emitSlots+9;
    // an instruction's parts (Op's input)
    const byte OpByte    = emitSlots+10;
    const byte OpExt     = emitSlots+11;
    const byte Part1     = emitSlots+12;
    const byte Value1L   = emitSlots+13;
    const byte Value1H   = emitSlots+14;
    const byte Part2     = emitSlots+15;
    const byte Value2L   = emitSlots+16;
    const byte Value2H   = emitSlots+17;
    // a jump's (Jump's input; JumpLocal's too, with Part1 and Value1 the local, Value2 the constant)
    const byte JumpKind  = emitSlots+18;
    const byte Compare   = emitSlots+19;
    const byte LabelL    = emitSlots+20;
    const byte LabelH    = emitSlots+21;
    const byte LocalsN   = emitSlots+22;    // Relax and Write: the function's locals (slots)
    const byte ReleaseN  = emitSlots+23;    // Relax: its object slots (each RELL 2 bytes)
    const byte changed   = emitSlots+24;
    const byte pcL       = emitSlots+25;
    const byte pcH       = emitSlots+26;
    const uint scan      = emitSlots+27;
    const byte scanL     = emitSlots+27;
    const byte scanH     = emitSlots+28;
    const byte lastL     = emitSlots+29;    // the current function's end (Relax, Write)
    const byte lastH     = emitSlots+30;
    const byte t         = emitSlots+31;

    // Items go in the area at IDX, ACC bytes long.
    Init()
    {
        LDA ZP.IDXL
        STA freeL
        LDA ZP.IDXH
        STA freeH
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        STA limitL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA limitH
    }

    // The next items come from line X (low), Y (high) of file A (0xFF: none).
    Place()
    {
        STA place
        STX place+1
        STY place+2
    }

    // A new function: its items from here, its labels from L1, no place yet.
    Start()
    {
        LDA #0xFF
        STA place
        LDA #0xFE
        STA marked
        LDA freeL
        STA firstL
        LDA freeH
        STA firstH
        STZ LabelsL
        STZ LabelsH
    }

    // The next label's number: LabelL/H (and ACC)
    NewLabel()
    {
        INC LabelsL
        if (Z) { INC LabelsH }
        LDA LabelsL
        STA LabelL
        STA ZP.ACCL
        LDA LabelsH
        STA LabelH
        STA ZP.ACCH
    }

    // A bytes taken from the area: IDX them (hc3 stops when there is no room)
    Reserve()
    {
        PHA
        LDA freeL
        STA ZP.IDXL
        LDA freeH
        STA ZP.IDXH
        PLA
        CLC
        ADC freeL
        STA freeL
        LDA freeH
        ADC #0
        STA freeH
        CMP limitH
        if (Z)
        {
            LDA freeL
            CMP limitL
        }
        if (C)
        {
            if (NZ) { Pass.OutOfMemory(); }
        }
    }

    // a new item: item, every byte 0 but its first (A); with -g a place item before it when the
    // place changed (not before a label)
    newItem()
    {
        PHA
        LDA Pass.debugIt
        if (NZ)
        {
            PLA
            PHA
            CMP #ILabel
            if (NZ) { mark(); }
        }
        LDA #ItemSize
        Reserve();
        LDA ZP.IDXL
        STA itemL
        LDA ZP.IDXH
        STA itemH
        LDY #(ItemSize - 1)
        LDA #0
        loop
        {
            STA [item], Y
            DEY
            if (Z) { break; }
        }
        PLA
        STA [item]
    }

    // a place item when the place is not the one last marked
    mark()
    {
        LDX #2
        loop
        {
            LDA place, X
            CMP marked, X
            if (NZ) { break; }
            DEX
            if (MI) { return; }     // the same
        }
        LDA #ItemSize
        Reserve();
        LDA #IPlace
        STA [ZP.IDX]
        LDX #0
        LDY #1
        loop
        {
            LDA place, X
            STA marked, X
            STA [ZP.IDX], Y
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
    }

    // The label LabelL/H here.
    Label()
    {
        LDA #ILabel
        newItem();
        LDY #1
        LDA LabelL
        STA [item], Y
        INY
        LDA LabelH
        STA [item], Y
    }

    // The item before the newest (the function's last), at scan; C clear if the function has none.
    lastItem()
    {
        SEC
        LDA freeL
        SBC #ItemSize
        STA scanL
        LDA freeH
        SBC #0
        STA scanH
        // before the function's first?
        CMP firstH
        if (Z)
        {
            LDA scanL
            CMP firstL
        }
    }

    // The instruction OpByte/OpExt with its parts (Part1, Value1, Part2, Value2: PNone for none),
    // fused with the PUSHL before it where Emitter.Op fuses.
    Op()
    {
        LDA OpExt
        if (Z)
        {
            LDA OpByte
            CMP #OpCodes.OpCode.ASETGL
            if (Z) { setConstant(); if (C) { return; } }
            LDA OpByte
            CMP #OpCodes.OpCode.PUSHL
            if (Z) { LDA #OpCodes.OpCode.PUSHL2 fuse(); if (C) { return; } }
            else
            {
                CMP #OpCodes.OpCode.ADDI
                if (Z) { LDA #OpCodes.OpCode.PADDI fuse(); if (C) { return; } }
                else
                {
                    CMP #OpCodes.OpCode.ADDUI
                    if (Z) { LDA #OpCodes.OpCode.PADDUI fuse(); if (C) { return; } }
                    else
                    {
                        CMP #OpCodes.OpCode.SUBI
                        if (Z) { LDA #OpCodes.OpCode.PSUBI fuse(); if (C) { return; } }
                        else
                        {
                            CMP #OpCodes.OpCode.SUBUI
                            if (Z) { LDA #OpCodes.OpCode.PSUBUI fuse(); if (C) { return; } }
                            else
                            {
                                CMP #OpCodes.OpCode.MUL
                                if (Z)
                                {
                                    LDX #OpCodes.OpCode.PUSHL2
                                    LDA #OpCodes.OpCode.MULLL
                                    replace(); if (C) { return; }
                                }
                                else
                                {
                                    CMP #OpCodes.OpCode.DIV
                                    if (Z)
                                    {
                                        LDX #OpCodes.OpCode.PUSHL2
                                        LDA #OpCodes.OpCode.DIVLL
                                        replace(); if (C) { return; }
                                        LDX #OpCodes.OpCode.PUSHIB
                                        LDA #OpCodes.OpCode.DIVIB
                                        replace(); if (C) { return; }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        LDA #IOp
        newItem();
        LDY #1
        LDA OpByte
        STA [item], Y
        INY
        LDA OpExt
        STA [item], Y
        INY
        LDA Part1
        STA [item], Y
        INY
        LDA Value1L
        STA [item], Y
        INY
        LDA Value1H
        STA [item], Y
        INY
        LDA Part2
        STA [item], Y
        INY
        LDA Value2L
        STA [item], Y
        INY
        LDA Value2H
        STA [item], Y
    }

    // ASETGL after PUSHI0, PUSHI1 or PUSHIB n: that item becomes ASETGLB with ASETGL's parts and
    // the byte (item byte 10). C set if fused.
    setConstant()
    {
        lastItem();
        if (NC) { return; }
        LDA [scan]
        CMP #IOp
        if (NZ) { CLC return; }
        LDY #2
        LDA [scan], Y
        if (NZ) { CLC return; }     // EXT
        DEY
        LDA [scan], Y
        LDX #0
        CMP #OpCodes.OpCode.PUSHI0
        if (NZ)
        {
            INX
            CMP #OpCodes.OpCode.PUSHI1
            if (NZ)
            {
                CMP #OpCodes.OpCode.PUSHIB
                if (NZ) { CLC return; }
                LDY #4
                LDA [scan], Y
                TAX
            }
        }
        TXA
        LDY #10
        STA [scan], Y
        LDY #1
        LDA #OpCodes.OpCode.ASETGLB
        STA [scan], Y
        LDY #3
        LDA Part1
        STA [scan], Y
        INY
        LDA Value1L
        STA [scan], Y
        INY
        LDA Value1H
        STA [scan], Y
        INY
        LDA Part2
        STA [scan], Y
        INY
        LDA Value2L
        STA [scan], Y
        INY
        LDA Value2H
        STA [scan], Y
        INY
        LDA #0                      // another instruction: its size again
        STA [scan], Y
        SEC
    }

    // When the function's last item is the instruction X (not EXT): it becomes A, its operand as
    // it is (MULLL, DIVLL, DIVIB). C set if replaced.
    replace()
    {
        STA t
        STX Compare                 // (free while an instruction is made)
        lastItem();
        if (NC) { return; }
        LDA [scan]
        CMP #IOp
        if (NZ) { CLC return; }
        LDY #2
        LDA [scan], Y
        if (NZ) { CLC return; }     // EXT
        DEY
        LDA [scan], Y
        CMP Compare
        if (NZ) { CLC return; }
        LDA t
        STA [scan], Y
        LDY #9                      // another instruction: its size again
        LDA #0
        STA [scan], Y
        SEC
    }

    // When the function's last item is a PUSHL: it becomes A (PUSHL2, PADDI, ...) with this
    // instruction's operand as its second part. C set if fused.
    fuse()
    {
        STA t
        lastItem();
        if (NC) { return; }          // (C clear: before the first)
        LDA [scan]
        CMP #IOp
        if (NZ) { CLC return; }
        LDY #1
        LDA [scan], Y
        CMP #OpCodes.OpCode.PUSHL
        if (NZ) { CLC return; }
        INY
        LDA [scan], Y
        if (NZ) { CLC return; }      // (an EXT opcode with the same byte)
        LDY #1
        LDA t
        STA [scan], Y
        LDY #9                      // another instruction: its size again
        LDA #0
        STA [scan], Y
        LDY #6
        LDA Part1
        STA [scan], Y
        INY
        LDA Value1L
        STA [scan], Y
        INY
        LDA Value1H
        STA [scan], Y
        SEC
    }

    // Emitter.FuseLoopStep: a for loop (LabelL/H its test, Value1L/H its end) whose last items are
    // INCL x, the test's label and JLELI x: the entry's Always jump to the test becomes JGTLI x to
    // the end, and INCL, the label and JLELI one INCJLELI (a JCompareLocal with that compare). The
    // place items between them go; the next instruction marks its place again.
    FuseLoopStep()
    {
        lastItem();
        if (NC) { return; }
        LDA [scan]
        CMP #IJump
        if (NZ) { return; }
        LDY #1
        LDA [scan], Y
        CMP #JCompareLocal
        if (NZ) { return; }
        INY
        LDA [scan], Y
        CMP #OpCodes.OpCode.JLELI
        if (NZ) { return; }
        LDA scanL
        STA ZP.TOP0                 // the test
        LDA scanH
        STA ZP.TOP1
        priorItem();
        if (NC) { return; }
        CMP #ILabel
        if (NZ) { return; }
        LDY #1
        LDA [scan], Y
        CMP LabelL
        if (NZ) { return; }
        INY
        LDA [scan], Y
        CMP LabelH
        if (NZ) { return; }
        priorItem();
        if (NC) { return; }
        CMP #IOp
        if (NZ) { return; }
        LDY #1
        LDA [scan], Y
        CMP #OpCodes.OpCode.INCL
        if (NZ) { return; }
        INY
        LDA [scan], Y
        if (NZ) { return; }         // (an EXT opcode with the same byte)
        LDY #3                      // the same local: the op's part 1 is the jump's local
        LDA [scan], Y
        LDY #7
        CMP [ZP.TOP0], Y
        if (NZ) { return; }
        LDY #4
        LDA [scan], Y
        LDY #8
        CMP [ZP.TOP0], Y
        if (NZ) { return; }
        LDY #5
        LDA [scan], Y
        LDY #9
        CMP [ZP.TOP0], Y
        if (NZ) { return; }
        LDA scanL
        STA ZP.TOP2                 // the step
        LDA scanH
        STA ZP.TOP3
        LDA firstL                  // the entry: the Always jump to the test
        STA scanL
        LDA firstH
        STA scanH
        loop
        {
            atEnd();
            if (C) { return; }
            LDA [scan]
            CMP #IJump
            if (Z)
            {
                LDY #1
                LDA [scan], Y
                if (Z)
                {
                    LDY #4
                    LDA [scan], Y
                    CMP LabelL
                    if (Z)
                    {
                        INY
                        LDA [scan], Y
                        CMP LabelH
                        if (Z) { break; }
                    }
                }
            }
            nextItem();
        }
        LDY #11                     // the entry: the test's local and constant, JGTLI to the end
        loop
        {
            LDA [ZP.TOP0], Y
            STA [scan], Y
            DEY
            if (Z) { break; }
        }
        LDY #2
        LDA #OpCodes.OpCode.JGTLI
        STA [scan], Y
        LDY #4
        LDA Value1L
        STA [scan], Y
        INY
        LDA Value1H
        STA [scan], Y
        LDY #11                     // the step: the test, as INCJLELI
        loop
        {
            LDA [ZP.TOP0], Y
            STA [ZP.TOP2], Y
            DEY
            if (MI) { break; }
        }
        LDY #2
        LDA #OpCodes.OpCode.INCJLELI
        STA [ZP.TOP2], Y
        CLC                         // the label and the test go
        LDA ZP.TOP2
        ADC #ItemSize
        STA freeL
        LDA ZP.TOP3
        ADC #0
        STA freeH
        LDA #0xFE
        STA marked
    }

    // scan one item back, past place items; A = its kind, C clear if before the function's first
    priorItem()
    {
        loop
        {
            SEC
            LDA scanL
            SBC #ItemSize
            STA scanL
            if (NC) { DEC scanH }
            LDA scanH
            CMP firstH
            if (Z)
            {
                LDA scanL
                CMP firstL
            }
            if (NC) { return; }
            LDA [scan]
            CMP #IPlace
            if (NZ) { SEC return; }
        }
    }

    // A jump: JumpKind, Compare (for JCompare), LabelL/H.
    Jump()
    {
        LDA #IJump
        newItem();
        LDY #1
        LDA JumpKind
        STA [item], Y
        INY
        LDA Compare
        STA [item], Y
        LDY #4
        LDA LabelL
        STA [item], Y
        INY
        LDA LabelH
        STA [item], Y
        CMP #0                      // (keep A tidy)
        LDA JumpKind
        CMP #JCompareLocal
        if (Z)
        {
            LDY #3
            LDA Part2                   // 1: the constant is negative (written with its sign)
            STA [item], Y
            LDY #7
            LDA Part1
            STA [item], Y
            INY
            LDA Value1L
            STA [item], Y
            INY
            LDA Value1H
            STA [item], Y
            INY
            LDA Value2L
            STA [item], Y
            INY
            LDA Value2H
            STA [item], Y
        }
    }

    // Every object slot let go here (Finish puts the RELLs).
    ReleaseAll()
    {
        LDA #IRelease
        newItem();
    }

    // C set if the function's last item ends its flow: RET, RET1, RET2, HALT or an Always jump.
    EndsFlow()
    {
        lastItem();
        if (NC) { CLC return; }
        LDA [scan]
        CMP #IJump
        if (Z)
        {
            LDY #1
            LDA [scan], Y
            if (Z) { SEC return; }  // JAlways
            CLC
            return;
        }
        CMP #IOp
        if (NZ) { CLC return; }
        LDY #2
        LDA [scan], Y
        if (NZ) { CLC return; }     // EXT
        DEY
        LDA [scan], Y
        CMP #OpCodes.OpCode.RET
        if (Z) { SEC return; }
        CMP #OpCodes.OpCode.RET1
        if (Z) { SEC return; }
        CMP #OpCodes.OpCode.RET2
        if (Z) { SEC return; }
        CMP #OpCodes.OpCode.HALT
        if (Z) { SEC return; }
        CLC
    }

    // ---- sizes, Relax ----

    // A = the size of the item at scan (with ReleaseN object slots)
    sizeOf()
    {
        LDA [scan]
        CMP #ILabel
        if (Z) { LDA #0 return; }
        CMP #IPlace
        if (Z) { LDA #0 return; }
        CMP #IRelease
        if (Z)
        {
            LDA ReleaseN
            ASL A
            return;
        }
        CMP #IJump
        if (Z)
        {
            LDY #6
            LDA [scan], Y           // long?
            TAX
            LDY #1
            LDA [scan], Y
            CMP #JCompareLocal
            if (Z)
            {
                TXA
                if (Z) { LDA #5 return; }
                LDY #2
                LDA [scan], Y
                CMP #OpCodes.OpCode.INCJLELI
                if (Z) { LDA #11 return; }  // INCL first
                LDA #9              // PUSHL, PUSHI, the compare, JNZ
                return;
            }
            TXA
            if (Z) { LDA #2 return; }
            LDY #1
            LDA [scan], Y
            CMP #JCompare
            if (Z) { LDA #4 return; }   // the compare, JNZ
            LDA #3
            return;
        }
        // an instruction: its size, worked out once
        LDY #9
        LDA [scan], Y
        if (NZ) { return; }
        LDY #2
        LDA [scan], Y
        TAX                         // EXT
        DEY
        LDA [scan], Y
        Pass.OpSize();               // A = its size
        LDY #9
        STA [scan], Y
    }

    // Chooses each jump's form in the function from first to free (Emitter.Relax).
    Relax()
    {
        loop
        {
            STZ changed
            // each jump that is short: is its label in reach?
            LDA firstL
            STA scanL
            LDA firstH
            STA scanH
            STZ pcL
            STZ pcH
            loop
            {
                atEnd();
                if (C) { break; }
                LDA [scan]
                CMP #IJump
                if (Z)
                {
                    LDY #6
                    LDA [scan], Y
                    if (Z) { checkReach(); }
                }
                sizeOf();
                CLC
                ADC pcL
                STA pcL
                if (C) { INC pcH }
                nextItem();
            }
            LDA changed
            if (Z) { break; }
        }
    }

    // C set when scan has reached free
    atEnd()
    {
        LDA scanH
        CMP freeH
        if (Z)
        {
            LDA scanL
            CMP freeL
        }
    }

    nextItem()
    {
        CLC
        LDA scanL
        ADC #ItemSize
        STA scanL
        if (C) { INC scanH }
    }

    // the short jump at scan (at pc): long if its label is out of reach
    checkReach()
    {
        // the offset: label - (pc + size)
        sizeOf();
        CLC
        ADC pcL
        STA ZP.TOP0
        LDA pcH
        ADC #0
        STA ZP.TOP1
        LDY #4
        LDA [scan], Y
        STA LabelL
        INY
        LDA [scan], Y
        STA LabelH
        LDA scanL
        PHA
        LDA scanH
        PHA
        labelAt();                  // ZP.ACC = the label's place
        PLA
        STA scanH
        PLA
        STA scanL
        SEC
        LDA ZP.ACCL
        SBC ZP.TOP0
        STA ZP.TOP0
        LDA ZP.ACCH
        SBC ZP.TOP1
        // -128..127: the high byte all the low byte's sign
        STA ZP.TOP1
        LDA ZP.TOP0
        BPL positive
        LDA ZP.TOP1
        CMP #0xFF
        if (Z) { return; }
        BRA far
    positive:
        LDA ZP.TOP1
        if (Z) { return; }
    far:
        LDY #6
        LDA #1
        STA [scan], Y
        STA changed
    }

    // ACC = the place of label LabelL/H in the function (its jumps as they now are)
    labelAt()
    {
        LDA firstL
        STA scanL
        LDA firstH
        STA scanH
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            atEnd();
            if (C) { return; }      // (not found: 0)
            LDA [scan]
            CMP #ILabel
            if (Z)
            {
                LDY #1
                LDA [scan], Y
                CMP LabelL
                if (Z)
                {
                    INY
                    LDA [scan], Y
                    CMP LabelH
                    if (Z) { return; }
                }
            }
            sizeOf();
            CLC
            ADC ZP.ACCL
            STA ZP.ACCL
            if (C) { INC ZP.ACCH }
            nextItem();
        }
    }
}
