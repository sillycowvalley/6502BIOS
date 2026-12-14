unit Decimal
{
    // In: STR = digits. Out: C set and ACC = the number (0-65535); C clear if it is not one.
    Parse()
    {
        STZ ZP.ACCL
        STZ ZP.ACCH
        LDY #0
        LDA [ZP.STR]
        if (Z) { CLC return; }
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { SEC return; }
            SEC
            SBC #'0'
            CMP #10
            if (C) { CLC return; }      // not a digit
            PHA
            // ACC = ACC * 10 + digit
            LDA ZP.ACCH
            PHA
            LDA ZP.ACCL
            ASL ZP.ACCL
            ROL ZP.ACCH                 // * 2
            ASL ZP.ACCL
            ROL ZP.ACCH                 // * 4
            CLC
            ADC ZP.ACCL
            STA ZP.ACCL
            PLA
            ADC ZP.ACCH
            STA ZP.ACCH                 // * 5
            ASL ZP.ACCL
            ROL ZP.ACCH                 // * 10
            PLA
            CLC
            ADC ZP.ACCL
            STA ZP.ACCL
            if (C) { INC ZP.ACCH }
            INY
        }
    }
}
