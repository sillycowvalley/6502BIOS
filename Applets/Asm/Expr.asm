unit Expr
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt, Exports;

    // Constant expressions (32-bit, signed), as the IDE's ExpressionParser and NameResolver:
    // + - * / % << >> & | ^ && || == != < > <= >=, unary - ~ ! +, parentheses, numbers and names.
    // Values go through a stack (AZ.vstack0-3, AZ.vsp). A name of a method or of data (a string
    // or array) is an address: it marks the method or data used, and sets bit 0 of AZ.vflags
    // (such a value is not known while sizing, and an operand that uses one is always absolute).

    const string msgUnknown = "unknown name: ";
    const string msgItself  = "a constant refers to itself\n";

    // The operators' precedence levels (0 lowest), by token (Store.Tk.OrOr ... Percent)
    const byte[] levels = {
        0,  // OrOr
        1,  // AndAnd
        2,  // Or
        3,  // Xor
        4,  // And
        5, 5,  // Eq Ne
        6, 6, 6, 6,  // Lt Gt Le Ge
        7, 7,  // Shl Shr
        8, 8,  // Plus Minus
        9, 9, 9,  // Star Slash Percent
    };

    // Evaluates the expression at AZ.tok. Out: AZ.val, AZ.vflags; AZ.tok after it.
    Eval()
    {
#ifdef MKU
        Writer.Eval();                        // where it starts (an operand may be evaluated again)
#endif
        STZ AZ.eval
        STZ AZ.vflags
        level0();
        pop();
    }

    // Moves past the expression at AZ.tok without evaluating it: no name is looked up, so only
    // AZ.tok, the line, AZ.val, AZ.t0 and the value stack change (AZ.decl, AZ.r, AZ.s are kept).
    Skip()
    {
        LDA #1
        STA AZ.eval
        level0();
        STZ AZ.eval
        pop();
    }

    level0()
    {
        LDA #0
        level();
    }

    // A = the lowest level to take: parses an operand and the operators of that level or
    // higher after it (precedence climbing), leaving the value on the stack.
    level()
    {
        PHA                                  // the lowest level
        unary();
        loop
        {
            // an operator at or above the lowest level?
            LDA [AZ.tok]
            CMP # Store.Tk.OrOr
            if (NC) { break; }
            CMP #(Store.Tk.Percent + 1)
            if (C) { break; }
            PHA                              // the operator
            TAX
            LDA levels - Store.Tk.OrOr, X
            TSX
            CMP 0x0102, X                    // the lowest level
            if (NC) { PLA break; }
            INC A
            STA AZ.t0
            PLA
            PHA
            LDA AZ.t0
            PHA                              // its level + 1
            Store.Advance();
            PLA
            level();                         // the right operand: the levels above it
            PLA
            apply();
        }
        PLA
    }

    unary()
    {
        LDA [AZ.tok]
        CMP # Store.Tk.Minus
        if (Z)
        {
            prefixed();
            negate();
            push();
            return;
        }
        CMP # Store.Tk.Plus
        if (Z)
        {
            Store.Advance();
            unary();
            return;
        }
        CMP # Store.Tk.Tilde
        if (Z)
        {
            prefixed();
            LDX #3
            loop
            {
                LDA AZ.val0, X
                EOR #0xFF
                STA AZ.val0, X
                DEX
                if (MI) { break; }
            }
            push();
            return;
        }
        CMP # Store.Tk.Bang
        if (Z)
        {
            prefixed();
            isZero();                        // A = 1 if zero
            setBool();
            push();
            return;
        }
        CMP # Store.Tk.LParen
        if (Z)
        {
            Store.Advance();
            level0();
            LDA # Store.Tk.RParen
            Store.Expect();
            return;
        }
        CMP # Store.Tk.Byte
        if (Z)
        {
            LDY #1
            LDA [AZ.tok], Y
            setBool();                       // (any byte)
            Store.Advance();
            push();
            return;
        }
        CMP # Store.Tk.Num
        if (Z)
        {
            LDY #4
            loop
            {
                LDA [AZ.tok], Y
                STA AZ.val0-1, Y
                DEY
                if (Z) { break; }
            }
            Store.Advance();
            push();
            return;
        }
        CMP # Store.Tk.Id
        if (C)
        {
            LDA AZ.eval
            if (Z)
            {
                Resolve();                   // AZ.val
            }
            Store.Advance();
            push();
            return;
        }
        Driver.Syntax();
    }

    // At a unary operator: past it, its operand into AZ.val.
    prefixed()
    {
        Store.Advance();
        unary();
        pop();
    }

    // ---- the value stack ----

    push()
    {
        LDX AZ.vsp
        LDA AZ.val0
        STA AZ.vstack0, X
        LDA AZ.val1
        STA AZ.vstack1, X
        LDA AZ.val2
        STA AZ.vstack2, X
        LDA AZ.val3
        STA AZ.vstack3, X
        INC AZ.vsp
    }

    pop()
    {
        DEC AZ.vsp
        LDX AZ.vsp
        LDA AZ.vstack0, X
        STA AZ.val0
        LDA AZ.vstack1, X
        STA AZ.val1
        LDA AZ.vstack2, X
        STA AZ.val2
        LDA AZ.vstack3, X
        STA AZ.val3
    }

    // AZ.val = -AZ.val
    negate()
    {
        LDX # AZ.val0
        negateAt();
    }

    // Out: A = 1 if AZ.val is 0, else 0.
    isZero()
    {
        LDA AZ.val0
        ORA AZ.val1
        ORA AZ.val2
        ORA AZ.val3
        if (Z) { LDA #1 return; }
        LDA #0
    }

    // AZ.val = A (0 or 1, or any byte)
    setBool()
    {
        STA AZ.val0
        STZ AZ.val1
        STZ AZ.val2
        STZ AZ.val3
    }

    // A = the operator: the top two values become one.
    apply()
    {
        STA AZ.t0
        LDA AZ.eval
        if (NZ) { pop(); return; }           // skipping: drop one, keep one
        pop();                               // the right operand -> ZP.TOP
        LDX #3
        loop
        {
            LDA AZ.val0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        pop();                               // the left -> ZP.NEXT
        LDX #3
        loop
        {
            LDA AZ.val0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        LDA AZ.t0
        CMP # Store.Tk.Minus
        if (Z)
        {
            LDX # ZP.TOP0                     // NEXT - TOP = NEXT + -TOP
            negateAt();
            LDA # Store.Tk.Plus
        }
        CMP # Store.Tk.Plus
        if (Z)
        {
            CLC
            LDX #0xFC                         // -4 up to 0 (zero page wraps), so C carries
            loop
            {
                LDA ZP.NEXT0+4, X
                ADC ZP.TOP0+4, X
                STA ZP.NEXT0+4, X
                INX
                if (Z) { break; }
            }
            result();
            return;
        }
        CMP # Store.Tk.Star
        if (Z) { mul(); result(); return; }
        CMP # Store.Tk.Slash
        if (Z) { div(); result(); return; }
        CMP # Store.Tk.Percent
        if (Z) { mod(); result(); return; }
        CMP # Store.Tk.Or                     // | ^ & (Or, Xor, And)
        if (C)
        {
            CMP #(Store.Tk.And + 1)
            if (NC)
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    LDY AZ.t0
                    CPY # Store.Tk.Or
                    if (Z) { ORA ZP.TOP0, X }
                    else
                    {
                        CPY # Store.Tk.Xor
                        if (Z) { EOR ZP.TOP0, X } else { AND ZP.TOP0, X }
                    }
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
                result();
                return;
            }
        }
        CMP # Store.Tk.Shl
        if (Z)
        {
            LDX ZP.TOP0
            loop
            {
                CPX #0
                if (Z) { break; }
                ASL ZP.NEXT0
                ROL ZP.NEXT1
                ROL ZP.NEXT2
                ROL ZP.NEXT3
                DEX
            }
            result();
            return;
        }
        CMP # Store.Tk.Shr
        if (Z)
        {
            LDX ZP.TOP0
            loop
            {
                CPX #0
                if (Z) { break; }
                LDA ZP.NEXT3
                ASL A                        // the sign into C: an arithmetic shift
                ROR ZP.NEXT3
                ROR ZP.NEXT2
                ROR ZP.NEXT1
                ROR ZP.NEXT0
                DEX
            }
            result();
            return;
        }
        CMP #(Store.Tk.AndAnd + 1)            // && or ||
        if (NC)
        {
            nextNonZero();
            STA AZ.t1
            topNonZero();
            LDX AZ.t0
            CPX # Store.Tk.AndAnd
            if (Z) { AND AZ.t1 } else { ORA AZ.t1 }
            setBool();
            push();
            return;
        }
        // == != < > <= >=: from one signed compare (C: NEXT < TOP, Z: NEXT == TOP)
        Long.Compare();
        PHP
        PLA
        AND #3                                // bit 0: <, bit 1: ==
        LDX AZ.t0
        AND compareMask - Store.Tk.Eq, X
        if (NZ) { LDA #1 }
        EOR compareNot - Store.Tk.Eq, X
        setBool();
        push();
    }

    // by token (Store.Tk.Eq ... Ge): which of <, == make it true, and whether that is inverted
    const byte[] compareMask = { 2, 2, 1, 3, 3, 1 };
    const byte[] compareNot  = { 0, 1, 0, 1, 0, 1 };

    // ZP.NEXT is the result
    result()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA AZ.val0, X
            DEX
            if (MI) { break; }
        }
        push();
    }

    nextNonZero()
    {
        LDA ZP.NEXT0
        ORA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (NZ) { LDA #1 }
    }

    topNonZero()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (NZ) { LDA #1 }
    }

    // ---- * / % (signed 32-bit, as System/Long's Mul, Div and Mod; small rather than quick) ----

    // ZP.NEXT = NEXT * TOP (the low 32 bits). TOP is kept.
    mul()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA AZ.w0, X                     // the multiplier
            LDA ZP.TOP0, X
            STA AZ.w4, X                     // the multiplicand, shifted up a bit at a time
            STZ ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        loop
        {
            LDA AZ.w0
            ORA AZ.w0+1
            ORA AZ.w0+2
            ORA AZ.w0+3
            if (Z) { break; }                // no multiplier bits left
            LSR AZ.w0+3
            ROR AZ.w0+2
            ROR AZ.w0+1
            ROR AZ.w0
            if (C)
            {
                CLC
                LDX #0xFC                    // -4 up to 0 (zero page wraps), so C carries
                loop
                {
                    LDA ZP.NEXT0+4, X
                    ADC AZ.w4+4, X
                    STA ZP.NEXT0+4, X
                    INX
                    if (Z) { break; }
                }
            }
            ASL AZ.w4
            ROL AZ.w4+1
            ROL AZ.w4+2
            ROL AZ.w4+3
        }
    }

    // ZP.NEXT = NEXT / TOP, truncated toward zero (-2147483648 / -1 = -2147483648); NEXT is
    // kept if TOP is 0.
    div()
    {
        divide();
        if (NC) { return; }
        LDX # AZ.w0
        LDA AZ.wQSign                        // the quotient's sign
        signed();
    }

    // ZP.NEXT = NEXT % TOP, with the sign of NEXT; NEXT is kept if TOP is 0.
    mod()
    {
        divide();
        if (NC) { return; }
        LDX # AZ.w8
        LDA AZ.wSign                         // NEXT's sign
        signed();
    }

    // X = a 32-bit magnitude in zero page, A bit 7 = its sign: ZP.NEXT = it.
    signed()
    {
        if (MI) { negateAt(); }
        LDY #0
        loop
        {
            LDA 0x00, X
            STA ZP.NEXT0, Y
            INX
            INY
            CPY #4
            if (Z) { break; }
        }
    }

    // AZ.w0 = |NEXT| / |TOP|, AZ.w8 = the remainder, AZ.wSign bit 7 = NEXT's sign, AZ.wQSign =
    // the quotient's sign. C clear (and ZP.LastError DivisionByZero) if TOP = 0.
    divide()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (Z)
        {
            LDA #0x30                        // ErrorID.DivisionByZero
            STA ZP.LastError
            CLC
            return;
        }
        LDA ZP.NEXT3
        STA AZ.wSign
        EOR ZP.TOP3
        STA AZ.wQSign
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA AZ.w0, X                     // the dividend, then the quotient
            LDA ZP.TOP0, X
            STA AZ.w4, X                     // the divisor
            STZ AZ.w8, X                     // the remainder
            DEX
            if (MI) { break; }
        }
        LDX # AZ.w0
        LDA AZ.w0+3
        if (MI) { negateAt(); }
        LDX # AZ.w4
        LDA AZ.w4+3
        if (MI) { negateAt(); }
        LDY #32                              // the dividend's bits
        loop                                 // a leading zero byte gives no quotient bits
        {
            LDA AZ.w0+3
            if (NZ) { break; }
            LDA AZ.w0+2
            STA AZ.w0+3
            LDA AZ.w0+1
            STA AZ.w0+2
            LDA AZ.w0
            STA AZ.w0+1
            STZ AZ.w0
            TYA
            SEC
            SBC #8
            TAY
            if (Z) { break; }                // a zero dividend
        }
        CPY #0
        if (NZ)
        {
            loop
            {
                ASL AZ.w0
                ROL AZ.w0+1
                ROL AZ.w0+2
                ROL AZ.w0+3
                ROL AZ.w8
                ROL AZ.w8+1
                ROL AZ.w8+2
                ROL AZ.w8+3
                // the remainder - the divisor, kept (and a quotient bit) if it is not negative
                SEC
                LDX #0xFC                        // -4 up to 0 (zero page wraps), so C borrows
                loop
                {
                    LDA AZ.w8+4, X
                    SBC AZ.w4+4, X
                    STA AZ.w12+4, X
                    INX
                    if (Z) { break; }
                }
                if (C)
                {
                    LDX #3
                    loop
                    {
                        LDA AZ.w12, X
                        STA AZ.w8, X
                        DEX
                        if (MI) { break; }
                    }
                    INC AZ.w0
                }
                DEY
                if (Z) { break; }
            }
        }
        SEC
    }

    // negates the 32-bit value at zero page address X (X is kept)
    negateAt()
    {
        SEC
        LDY #4
        loop
        {
            LDA #0
            SBC 0x00, X
            STA 0x00, X
            INX
            DEY
            if (Z) { break; }
        }
        DEX
        DEX
        DEX
        DEX
    }

    // ---- names ----

    // The current token is an Id: Out: AZ.val = its value (AZ.vflags bit 0 set for an address).
    Resolve()
    {
        Find();
        if (NC) { unknown(); }
        ValueOf();
    }

    // AZ.decl = a declaration Find gave: Out: AZ.val = its value.
    ValueOf()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Const
        if (Z) { constant(); return; }
        CMP # Names.Kind.Member
        if (Z) { member(); return; }
        CMP # Names.Kind.Method
        if (Z)
        {
            Gen.MethodUsed();
            address();
            return;
        }
        Gen.DataUsed();                       // a String or Array (Find gives no other kind)
        address();
    }

    // a method's or data's address (0 until it is laid out)
    address()
    {
#ifdef MKU
        Writer.Address();                     // which method or data
#endif
        known();
        STZ AZ.val2
        STZ AZ.val3
        LDA AZ.vflags
        ORA #1
        STA AZ.vflags
    }

    // the cached value
    known()
    {
        LDY # Names.dValue
        LDA [AZ.decl], Y
        STA AZ.val0
        INY
        LDA [AZ.decl], Y
        STA AZ.val1
        INY
        LDA [AZ.decl], Y
        STA AZ.val2
        INY
        LDA [AZ.decl], Y
        STA AZ.val3
    }

    remember()
    {
        LDY # Names.dValue
        LDA AZ.val0
        STA [AZ.decl], Y
        INY
        LDA AZ.val1
        STA [AZ.decl], Y
        INY
        LDA AZ.val2
        STA [AZ.decl], Y
        INY
        LDA AZ.val3
        STA [AZ.decl], Y
    }

    // a constant: its expression evaluated in its own unit (and kept unless it uses an address)
    constant()
    {
#ifdef MKU
        Writer.Folded();                      // mku: the image depends on its unit
#endif
        LDY # Names.dState
        LDA [AZ.decl], Y
        CMP # Names.State.Known
        if (Z) { known(); return; }
        CMP # Names.State.Evaluating
        if (Z) { itself(); }
        LDA # Names.State.Evaluating
        STA [AZ.decl], Y
        evaluateAt();                         // AZ.val, and A = its own address flag
        LDY # Names.dState
        CMP #0
        if (Z)
        {
            LDA # Names.State.Known
            STA [AZ.decl], Y
            remember();
        }
        else
        {
            LDA # Names.State.New
            STA [AZ.decl], Y
        }
    }

    // an enum member: its expression, or the member before it plus one (the first: 0). Walks
    // back (not recursively: an enum can have many members) to a member whose value is known or
    // has an expression, and counts the steps.
    member()
    {
#ifdef MKU
        Writer.Folded();
#endif
        LDY # Names.dState
        LDA [AZ.decl], Y
        CMP # Names.State.Known
        if (Z) { known(); return; }
        CMP # Names.State.Evaluating
        if (Z) { itself(); }
        LDA # Names.State.Evaluating
        STA [AZ.decl], Y
        LDA AZ.declL
        PHA
        LDA AZ.declH
        PHA
        STZ AZ.t2                             // steps back
        STZ AZ.t3
        loop
        {
            LDA AZ.t2
            ORA AZ.t3
            if (NZ)
            {
                LDY # Names.dState
                LDA [AZ.decl], Y
                CMP # Names.State.Known
                if (Z) { known(); break; }
            }
            LDY #(Names.dTok + 1)             // an expression (tokens are never below 0x0100)
            LDA [AZ.decl], Y
            if (NZ)
            {
                LDA AZ.t2
                PHA
                LDA AZ.t3
                PHA
                evaluateAt();
                PLA
                STA AZ.t3
                PLA
                STA AZ.t2
                break;
            }
            LDY # Names.dExtra                // the member before it
            LDA [AZ.decl], Y
            TAX
            INY
            LDA [AZ.decl], Y
            if (Z)
            {
                setBool();                    // A = 0: the first member is 0
                break;
            }
            STA AZ.declH
            STX AZ.declL
            INC AZ.t2
            if (Z) { INC AZ.t3 }
        }
        PLA
        STA AZ.declH
        PLA
        STA AZ.declL
        // + the steps
        CLC
        LDA AZ.val0
        ADC AZ.t2
        STA AZ.val0
        LDA AZ.val1
        ADC AZ.t3
        STA AZ.val1
        LDA AZ.val2
        ADC #0
        STA AZ.val2
        LDA AZ.val3
        ADC #0
        STA AZ.val3
        LDY # Names.dState
        LDA # Names.State.Known
        STA [AZ.decl], Y
        remember();
    }

    itself()
    {
        LDA #(msgItself % 256)
        LDY #(msgItself / 256)
        Driver.FailAY();
    }

    // Pushes the cursor (AZ.tok, unit, line, file) under the caller's return address.
    // RestoreCursor takes it back; it must not be a tail call (an instruction must follow it).
    SaveCursor() noopt
    {
        PLX
        PLY
        LDA AZ.tokL
        PHA
        LDA AZ.tokH
        PHA
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        LDA AZ.lineL
        PHA
        LDA AZ.lineH
        PHA
        LDA AZ.file
        PHA
        PHY
        PHX
    }

    RestoreCursor() noopt
    {
        PLX
        PLY
        PLA
        STA AZ.file
        PLA
        STA AZ.lineH
        PLA
        STA AZ.lineL
        PLA
        STA AZ.unitH
        PLA
        STA AZ.unitL
        PLA
        STA AZ.tokH
        PLA
        STA AZ.tokL
        PHY
        PHX
    }

    // AZ.decl = a declaration: the cursor goes to its tokens, in its unit, file and line.
    Enter()
    {
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.tokL
        INY
        LDA [AZ.decl], Y
        STA AZ.tokH
        LDY # Names.dFile                     // its file, and that file's unit
        LDA [AZ.decl], Y
        STA AZ.file
        TAX
        LDA AZ.fileUnitLo, X
        STA AZ.unitL
        LDA AZ.fileUnitHi, X
        STA AZ.unitH
        INY
        LDA [AZ.decl], Y
        STA AZ.lineL
        INY
        LDA [AZ.decl], Y
        STA AZ.lineH
    }

    // Evaluates AZ.decl's expression in its own unit, keeping the cursor, unit, line, file and
    // the value stack. Out: AZ.val, A = 1 if it used an address (AZ.vflags gets that too).
    evaluateAt()
    {
        SaveCursor();
        LDA AZ.vflags
        PHA
        LDA AZ.declL
        PHA
        LDA AZ.declH
        PHA
        Enter();
        STZ AZ.vflags
        Store.Skip();
        level0();
        pop();
        PLA
        STA AZ.declH
        PLA
        STA AZ.declL
        PLA
        STA AZ.t1                             // the caller's flags
        LDA AZ.vflags
        AND #1
        STA AZ.t0
        ORA AZ.t1
        STA AZ.vflags
        RestoreCursor();
        LDA AZ.t0
    }

    unknown()
    {
        LDA #(msgUnknown % 256)
        LDY #(msgUnknown / 256)
        Driver.FailIdAY();
    }

    // Prints the current Id token (its parts joined by '.').
    printId()
    {
        Store.IdFirst();                     // A = parts
        STA AZ.t2
        STZ AZ.t3
        loop
        {
            LDA AZ.t3
            Store.IdPart();
            Names.PrintName();
            INC AZ.t3
            LDA AZ.t3
            CMP AZ.t2
            if (Z) { break; }
            LDA #'.'
            Print.Char();
        }
    }

    // The current token is an Id: finds its declaration the way the IDE's NameResolver does
    // (in the current unit first; Unit.Name; Enum.Member; Unit.Enum.Member).
    // Out: C set and AZ.decl, or C clear.
    Find()
    {
#ifdef MKU
        Writer.Pcl();
#endif
        Store.IdFirst();                     // A = parts
        CMP #1
        if (Z)
        {
            // this unit's own, then any unit's (not members, not units)
            unitToR();
            LDA #0
            inR();
            if (C) { return; }
            firstDecl();
            loop
            {
                LDA AZ.declH
                if (Z) { CLC return; }
                plainKind();
#ifdef MKU
                if (C) { Writer.Foreign(); return; }   // another unit's, without its name
#else
                if (C) { return; }
#endif
                nextDecl();
            }
        }
        CMP #2
        if (Z)
        {
            // Unit.Name
            unitOf();                         // AZ.r = the unit named by the first part, or 0
            LDA AZ.rH
            if (NZ)
            {
                LDA #1
                Store.IdPart();
                LDA #0
                inR();
                if (C) { return; }
            }
            // Enum.Member: this unit's enum first
            LDA #0
            enumMember();
            unitToR();
            LDA #1
            inR();
            if (C) { return; }
            firstDecl();
            loop
            {
                LDA AZ.declH
                if (Z) { CLC return; }
                memberOfS();
                if (C) { return; }
                nextDecl();
            }
        }
        CMP #3
        if (Z)
        {
            unitOf();
            LDA AZ.rH
            if (Z) { CLC return; }
            LDA #1
            enumMember();
            LDA #1
            inR();
            return;
        }
        CLC
    }

    // A = the enum's part: AZ.s = its name entry, AZ.name = the member's (the part after it).
    enumMember()
    {
        PHA
        Store.IdPart();
        LDA AZ.nameL
        STA AZ.sL
        LDA AZ.nameH
        STA AZ.sH
        PLA
        INC A
        Store.IdPart();
    }

    // AZ.r = the current unit
    unitToR()
    {
        LDA AZ.unitL
        STA AZ.rL
        LDA AZ.unitH
        STA AZ.rH
    }

    // A = 0: AZ.name's first constant, method, string or array in unit AZ.r; A = 1: its first
    // member of enum AZ.s there. Out: C set and AZ.decl, or C clear.
    inR()
    {
        STA AZ.kind
        firstDecl();
        loop
        {
            LDA AZ.declH
            if (Z) { CLC return; }
            LDA AZ.kind
            if (Z) { plainKind(); } else { memberOfS(); }
            if (C)
            {
                unitIsR();
                if (Z) { SEC return; }
            }
            nextDecl();
        }
    }

    // AZ.decl = AZ.name's first declaration
    firstDecl()
    {
        LDY # Names.oDecls
        LDA [AZ.name], Y
        STA AZ.declL
        INY
        LDA [AZ.name], Y
        STA AZ.declH
    }

    nextDecl()
    {
        LDY # Names.dNext
        LDA [AZ.decl], Y
        TAX
        INY
        LDA [AZ.decl], Y
        STA AZ.declH
        STX AZ.declL
    }

    // Out: C set if AZ.decl is a constant, method, string or array.
    plainKind()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Const
        if (Z) { SEC return; }
        CMP # Names.Kind.Method
        if (C) { SEC return; }                // Method, String, Array
        CLC
    }

    // Out: Z set if AZ.decl belongs to the unit AZ.r.
    unitIsR()
    {
        LDY # Names.dFile                     // its file's unit
        LDA [AZ.decl], Y
        TAX
        LDA AZ.fileUnitLo, X
        CMP AZ.rL
        if (NZ) { return; }
        LDA AZ.fileUnitHi, X
        CMP AZ.rH
    }

    // Out: C set if AZ.decl is a member of an enum named by the name entry AZ.s.
    memberOfS()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Member
        if (NZ) { CLC return; }
        LDY # Names.dName
        LDA [AZ.decl], Y
        CMP AZ.sL
        if (NZ) { CLC return; }
        INY
        LDA [AZ.decl], Y
        CMP AZ.sH
        if (NZ) { CLC return; }
        SEC
    }

    // The current Id's first part names a unit: Out: AZ.r = its declaration (0 if it is not one).
    // AZ.name is left at the first part.
    unitOf()
    {
        LDA #0
        Store.IdPart();
        unitNamed();
    }

    // AZ.name = a name: Out: AZ.r = the unit's declaration of that name (0 if none).
    unitNamed()
    {
        STZ AZ.rL
        STZ AZ.rH
        firstDecl();
        loop
        {
            LDA AZ.declH
            if (Z) { return; }
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Unit
            if (Z)
            {
                LDA AZ.declL
                STA AZ.rL
                LDA AZ.declH
                STA AZ.rH
                return;
            }
            nextDecl();
        }
    }
}
