unit Print
{
    // STR = null-terminated string (up to 255 characters)
    String()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            Serial.WriteChar();
            INY
            if (Z) { break; }
        }
        SEC
    }

    // A = low byte, Y = high byte of a null-terminated string
    AY()
    {
        STA ZP.STRL
        STY ZP.STRH
        String();
    }

    // A = byte, printed as two hex digits. Preserves A.
    Hex()
    {
        PHA
        LSR A
        LSR A
        LSR A
        LSR A
        hexDigit();
        PLA
        PHA
        AND #0x0F
        hexDigit();
        PLA
        SEC
    }

    hexDigit()
    {
        CMP #10
        if (C)
        {
            ADC #6                  // C is set: + 7 reaches 'A'
        }
        ADC #'0'
        Serial.WriteChar();
    }

    NewLine()
    {
        LDA #0x0A
        Serial.WriteChar();
        SEC
    }

    Space()
    {
        LDA #' '
        Serial.WriteChar();
        SEC
    }

    // Y = count (0 prints nothing)
    Spaces()
    {
        loop
        {
            CPY #0
            if (Z) { break; }
            Space();
            DEY
        }
        SEC
    }

    // ACC = unsigned 16-bit value, printed in decimal
    Word()
    {
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
    }
}
