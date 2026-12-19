program Mandelbrot
{
    // The integer Mandelbrot of Gordon's TinyBasic: the Mandelbrot set in
    // characters, 79 columns by 25 rows, in whole numbers. A number is held in
    // fiftieths, 50 being 1. Column x (-49 to 29) and row y (-12 to 12) are
    // the point c = x*229/100 + y*416/100 i, and z = z*z + c from z = c until
    // z is outside the circle of radius about 2, or 16 times; the character is
    // the count, ".,'~=+:;*%&$OXB#", and a point that stays inside is a blank.
    // 1975 points, 13396 steps. This times arithmetic. The C listing, which
    // this follows:
    //
    //     for (y = -12; y <= 12; y++) {
    //         for (x = -49; x <= 29; x++) {
    //             c = x * 229 / 100;
    //             d = y * 416 / 100;
    //             a = c;
    //             b = d;
    //             n = 0;
    //             while (n < 16) {
    //                 q = b / 50;
    //                 s = b - q * 50;
    //                 t = (a * a - b * b) / 50 + c;
    //                 b = 2 * (a * q + a * s / 50) + d;
    //                 a = t;
    //                 p = a / 50;
    //                 q = b / 50;
    //                 if (p * p + q * q >= 5) {
    //                     break;
    //                 }
    //                 n++;
    //             }
    //             putchar(n < 16 ? glyphs[n] : ' ');
    //         }
    //         putchar('\n');
    //     }
    //
    // Every multiplication and division the listing writes is made. q * 50 and
    // 2 * are shifts and adds, as a compiler makes them; the rest go through
    // multiply() and divide(). Every quotient is truncated toward zero, as
    // TinyBasic's / truncates.

    #define CPU_65C02S

    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"

    // the listing's variables, signed 16 bit, low byte first
    const byte xL = 0x60;
    const byte xH = 0x61;
    const byte yL = 0x62;
    const byte yH = 0x63;
    const byte aL = 0x64;
    const byte aH = 0x65;
    const byte bL = 0x66;
    const byte bH = 0x67;
    const byte cL = 0x68;
    const byte cH = 0x69;
    const byte dL = 0x6A;
    const byte dH = 0x6B;
    const byte pL = 0x6C;
    const byte pH = 0x6D;
    const byte qL = 0x6E;
    const byte qH = 0x6F;
    const byte sL = 0x70;
    const byte sH = 0x71;
    const byte tL = 0x72;
    const byte tH = 0x73;
    const byte n  = 0x74;
    const byte wL = 0x75;   // a partial result
    const byte wH = 0x76;

    // multiply(): mR = mA * mB
    const byte mAL = 0x78;
    const byte mAH = 0x79;
    const byte mBL = 0x7A;
    const byte mBH = 0x7B;
    const byte mRL = 0x7C;
    const byte mRH = 0x7D;

    // divide(): dN = dN / A
    const byte dNL  = 0x7E;
    const byte dNH  = 0x7F;
    const byte dD   = 0x80;
    const byte dRem = 0x81;
    const byte dNeg = 0x82;

    const string glyphs = ".,'~=+:;*%&$OXB#";

    // mR = mA * mB, the low 16 bits (the same for signed and unsigned
    // operands). Both are made positive (the sign kept for the end) and the
    // smaller is the multiplier. Both under 256 (nearly every product here): 8
    // passes, the product built in A and mRL; else a pass for each bit of the
    // multiplier, stopping when none is left.
    // Munts: A, X, Y, mA, mB, dNeg
    multiply()
    {
        STZ dNeg
        LDA mAH
        if (MI)
        {
            DEC dNeg
            SEC
            LDA #0
            SBC mAL
            STA mAL
            LDA #0
            SBC mAH
            STA mAH
        }
        LDA mBH
        if (MI)
        {
            LDA dNeg
            EOR #0xFF
            STA dNeg
            SEC
            LDA #0
            SBC mBL
            STA mBL
            LDA #0
            SBC mBH
            STA mBH
        }
        // the smaller as the multiplier, mB
        LDA mBH
        CMP mAH
        if (Z)
        {
            LDA mBL
            CMP mAL
        }
        if (C)
        {
            LDX mAL
            LDY mAH
            LDA mBL
            STA mAL
            LDA mBH
            STA mAH
            STX mBL
            STY mBH
        }
        LDA mAH
        ORA mBH
        if (Z)
        {
            // 8 x 8 bits: the product's high byte in A, its low byte shifted
            // into mRL
            LDA mBL
            STA mRL
            LDA #0
            LDX #8
            LSR mRL
            loop
            {
                if (C)
                {
                    CLC
                    ADC mAL
                }
                ROR A
                ROR mRL
                DEX
                if (Z) { break; }
            }
            STA mRH
        }
        else
        {
            STZ mRL
            STZ mRH
            loop
            {
                LDA mBL
                ORA mBH
                if (Z) { break; }
                LSR mBH
                ROR mBL
                if (C)
                {
                    CLC
                    LDA mRL
                    ADC mAL
                    STA mRL
                    LDA mRH
                    ADC mAH
                    STA mRH
                }
                ASL mAL
                ROL mAH
            }
        }
        LDA dNeg
        if (NZ)
        {
            SEC
            LDA #0
            SBC mRL
            STA mRL
            LDA #0
            SBC mRH
            STA mRH
        }
    }

    // dN = dN / A, truncated toward zero; A is the divisor, 1 to 127 (here 50
    // or 100). A negative dividend is divided as its magnitude and the
    // quotient negated. The remainder stays in A (under 128, so shifting it
    // never carries out); when the dividend's high byte is under the divisor
    // the quotient's high byte is 0 and the remainder starts as that byte: 8
    // passes, else 16.
    // Munts: A, X, dD, dNeg
    divide()
    {
        STA dD
        STZ dNeg
        LDA dNH
        if (MI)
        {
            DEC dNeg
            SEC
            LDA #0
            SBC dNL
            STA dNL
            LDA #0
            SBC dNH
            STA dNH
        }
        LDA dNH
        CMP dD
        if (C)
        {
            // the quotient's high byte first
            LDX #8
            LDA #0
            loop
            {
                ASL dNH
                ROL A
                CMP dD
                if (C)
                {
                    SBC dD
                    INC dNH
                }
                DEX
                if (Z) { break; }
            }
        }
        else
        {
            STZ dNH
        }
        LDX #8
        loop
        {
            ASL dNL
            ROL A
            CMP dD
            if (C)
            {
                SBC dD
                INC dNL
            }
            DEX
            if (Z) { break; }
        }
        LDA dNeg
        if (NZ)
        {
            SEC
            LDA #0
            SBC dNL
            STA dNL
            LDA #0
            SBC dNH
            STA dNH
        }
    }

    // one point: n = the steps before z leaves the circle, 16 if it stays
    point()
    {
        // c = x * 229 / 100
        LDA xL
        STA mAL
        LDA xH
        STA mAH
        LDA #229
        STA mBL
        STZ mBH
        multiply();
        LDA mRL
        STA dNL
        LDA mRH
        STA dNH
        LDA #100
        divide();
        LDA dNL
        STA cL
        STA aL
        LDA dNH
        STA cH
        STA aH

        // d = y * 416 / 100
        LDA yL
        STA mAL
        LDA yH
        STA mAH
        LDA #(416 % 256)
        STA mBL
        LDA #(416 / 256)
        STA mBH
        multiply();
        LDA mRL
        STA dNL
        LDA mRH
        STA dNH
        LDA #100
        divide();
        LDA dNL
        STA dL
        STA bL
        LDA dNH
        STA dH
        STA bH

        STZ n
        loop
        {
            // q = b / 50
            LDA bL
            STA dNL
            LDA bH
            STA dNH
            LDA #50
            divide();
            LDA dNL
            STA qL
            LDA dNH
            STA qH

            // s = b - q * 50, q * 50 = 32q + 16q + 2q
            LDA qL
            ASL A
            STA wL
            LDA qH
            ROL A
            STA wH              // w = 2q
            LDA wL
            STA sL
            LDA wH
            STA sH              // s = 2q
            ASL wL
            ROL wH
            ASL wL
            ROL wH
            ASL wL
            ROL wH              // w = 16q
            CLC
            LDA sL
            ADC wL
            STA sL
            LDA sH
            ADC wH
            STA sH              // s = 18q
            ASL wL
            ROL wH              // w = 32q
            CLC
            LDA sL
            ADC wL
            STA sL
            LDA sH
            ADC wH
            STA sH              // s = 50q
            SEC
            LDA bL
            SBC sL
            STA sL
            LDA bH
            SBC sH
            STA sH              // s = b - 50q

            // t = (a * a - b * b) / 50 + c
            LDA aL
            STA mAL
            STA mBL
            LDA aH
            STA mAH
            STA mBH
            multiply();
            LDA mRL
            STA wL
            LDA mRH
            STA wH              // w = a * a
            LDA bL
            STA mAL
            STA mBL
            LDA bH
            STA mAH
            STA mBH
            multiply();
            SEC
            LDA wL
            SBC mRL
            STA dNL
            LDA wH
            SBC mRH
            STA dNH
            LDA #50
            divide();
            CLC
            LDA dNL
            ADC cL
            STA tL
            LDA dNH
            ADC cH
            STA tH

            // b = 2 * (a * q + a * s / 50) + d
            LDA aL
            STA mAL
            LDA aH
            STA mAH
            LDA qL
            STA mBL
            LDA qH
            STA mBH
            multiply();
            LDA mRL
            STA wL
            LDA mRH
            STA wH              // w = a * q
            LDA aL
            STA mAL
            LDA aH
            STA mAH
            LDA sL
            STA mBL
            LDA sH
            STA mBH
            multiply();
            LDA mRL
            STA dNL
            LDA mRH
            STA dNH
            LDA #50
            divide();           // a * s / 50
            CLC
            LDA dNL
            ADC wL
            STA wL
            LDA dNH
            ADC wH
            STA wH
            ASL wL
            ROL wH              // 2 * (...)
            CLC
            LDA wL
            ADC dL
            STA bL
            LDA wH
            ADC dH
            STA bH

            // a = t
            LDA tL
            STA aL
            LDA tH
            STA aH

            // p = a / 50
            LDA aL
            STA dNL
            LDA aH
            STA dNH
            LDA #50
            divide();
            LDA dNL
            STA pL
            LDA dNH
            STA pH

            // q = b / 50
            LDA bL
            STA dNL
            LDA bH
            STA dNH
            LDA #50
            divide();
            LDA dNL
            STA qL
            LDA dNH
            STA qH

            // if (p * p + q * q >= 5) break
            LDA pL
            STA mAL
            STA mBL
            LDA pH
            STA mAH
            STA mBH
            multiply();
            LDA mRL
            STA wL
            LDA mRH
            STA wH
            LDA qL
            STA mAL
            STA mBL
            LDA qH
            STA mAH
            STA mBH
            multiply();
            CLC
            LDA wL
            ADC mRL
            STA wL
            LDA wH
            ADC mRH
            // the sum is never negative: a high byte means >= 256
            if (NZ) { break; }
            LDA wL
            CMP #5
            if (C) { break; }

            INC n
            LDA n
            CMP #16
            if (Z) { break; }
        }
    }

    Hopper()
    {
        LDA #0xF4              // y = -12
        STA yL
        LDA #0xFF
        STA yH
        loop
        {
            LDA #0xCF          // x = -49
            STA xL
            LDA #0xFF
            STA xH
            loop
            {
                point();
                LDX n
                CPX #16
                if (Z)
                {
                    LDA #' '
                }
                else
                {
                    LDA glyphs, X
                }
                Print.Char();

                // x++ to 29
                LDA xL
                CMP #29
                if (Z) { break; }
                INC xL
                if (Z) { INC xH }
            }
            Print.NewLine();

            // y++ to 12
            LDA yL
            CMP #12
            if (Z) { break; }
            INC yL
            if (Z) { INC yH }
        }
    }
}
