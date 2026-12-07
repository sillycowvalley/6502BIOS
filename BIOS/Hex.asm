unit Hex
{
#ifdef HOPPER_V3
    friend Flash;
#endif
    // HEX name: receives an Intel HEX file on the console and saves it as the executable
    // name.COM. Data records must be contiguous from 0x0B00 and hold at most 128 bytes;
    // every record's checksum is checked. A bad record abandons the file (the EEPROM is
    // unchanged) and the rest of the upload is discarded.
    //
    // State: S0 = record length, S1 = checksum, S2/S3 = record address (high, low),
    // S4/S5 = next expected address, S6 = record type, S7 = scratch.

    Command()
    {
        Shell.nameArgument();
        if (NC) { return; }
        LDA #(Shell.comSuffix % 256)
        LDY #(Shell.comSuffix / 256)
        Shell.setIDY();
        Shell.BuildName();
        LDA # File.DirWalkAction.FindFile
        File.Exists();
        if (C)
        {
            LDA #(Messages.Overwrite % 256)
            LDY #(Messages.Overwrite / 256)
            Shell.confirm();
            if (NC) { return; }
        }
        LDA ZP.LastError
        if (NZ) { return; }             // a bad name
        LDA #(Address.GeneralBuffer % 256)
        STA ZP.STRL                     // the question moved STR
        LDA #(Address.GeneralBuffer / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { return; }
        LDA #(Messages.SendHex % 256)
        LDY #(Messages.SendHex / 256)
        Print.AY();
        records();
        PHP
        PHA
        Print.NewLine();                // ends the line of dots
        PLA
        PLP
        if (C)
        {
            LDA #20
            drainFor();                 // the end of the last line
            return;
        }
        File.Close();                   // nothing is written to the directory
        CMP #0
        if (Z) { return; }              // Ctrl-C
        LDA ZP.LastError
        if (Z)                          // else the EEPROM is full or failed: the shell says so
        {
            LDA #(Messages.BadHex % 256)
            LDY #(Messages.BadHex / 256)
            Print.AY();
        }
        drain();                        // the rest of the upload must not reach the shell
    }

    // Out: C set when the end record has been saved. C clear: A = 0 for Ctrl-C,
    // A = 1 for a bad record or a file error (LastError set for the latter).
    records()
    {
        LDA #(Address.UserMemory % 256)
        STA Slots.S5
        LDA #(Address.UserMemory / 256)
        STA Slots.S4
        loop
        {
            loop
            {
                Serial.WaitForChar();
                CMP #0x03
                if (Z)
                {
                    LDA #0
                    CLC
                    return;
                }
                CMP #':'
                if (Z) { break; }
            }
            STZ Slots.S1
            hexByte();
            if (NC) { return; }
            STA Slots.S0
            CMP #(Buffers.HexBufferSize + 1)
            if (C) { bad(); return; }   // longer than HexBuffer
            hexByte();
            if (NC) { return; }
            STA Slots.S2
            hexByte();
            if (NC) { return; }
            STA Slots.S3
            hexByte();
            if (NC) { return; }
            STA Slots.S6
            LDX #0
            loop
            {
                CPX Slots.S0
                if (Z) { break; }
                hexByte();
                if (NC) { return; }
                STA Address.HexBuffer, X
                INX
            }
            hexByte();                  // checksum: all bytes must add up to 0
            if (NC) { return; }
            LDA Slots.S1
            if (NZ) { bad(); return; }
            LDA Slots.S6
            if (Z)
            {
#ifdef HOPPER_V3
                if (BBS6, ZP.FLAGS)     // Flag.FlashHex: FLASH stages the record in RAM
                {
                    stageRecord();
                    if (NC) { bad(); return; }
                    LDA #'.'
                    Serial.WriteChar();
                    continue;
                }
#endif
                // data: must continue where the last record ended
                LDA Slots.S2
                CMP Slots.S4
                if (NZ) { bad(); return; }
                LDA Slots.S3
                CMP Slots.S5
                if (NZ) { bad(); return; }
                LDA #(Address.HexBuffer % 256)
                STA File.SectorSourceL
                LDA #(Address.HexBuffer / 256)
                STA File.SectorSourceH
                LDA Slots.S0
                STA File.TransferLengthL
                STZ File.TransferLengthH
                File.AppendStream();
                if (NC) { bad(); return; }
                CLC
                LDA Slots.S5
                ADC Slots.S0
                STA Slots.S5
                if (C) { INC Slots.S4 }
                LDA #'.'
                Serial.WriteChar();
                continue;
            }
            CMP #1
            if (Z)
            {
#ifdef HOPPER_V3
                if (BBS6, ZP.FLAGS) { SEC return; }    // FLASH: the image is staged
#endif
                LDA #0x80
                File.EndSave();         // the end record: the file is complete
                if (NC) { bad(); }
                return;
            }
            // other record types are ignored
        }
    }

#ifdef HOPPER_V3
    // v3 FLASH: copies the record (S0 bytes at S2/S3, in HexBuffer) to the staging copy of
    // 0xC000-0xFFFF at 0x2000-0x5FFF. C clear: the record is not inside 0xC000-0xFFFF.
    stageRecord()
    {
        LDA Slots.S2
        CMP #0xC0
        if (NC) { return; }
        CLC
        LDA Slots.S3
        ADC Slots.S0
        STA Slots.S7
        LDA Slots.S2
        ADC #0
        if (C)
        {
            ORA Slots.S7
            if (NZ) { CLC return; }     // runs past 0xFFFF
        }
        LDA Slots.S3
        STA ZP.IDYL
        LDA Slots.S2
        SEC
        SBC #0xA0
        STA ZP.IDYH
        LDY #0
        loop
        {
            CPY Slots.S0
            if (Z) { break; }
            LDA Address.HexBuffer, Y
            STA [ZP.IDY], Y
            INY
        }
        SEC
    }

#endif
    bad()
    {
        LDA #1
        CLC
    }

    // Out: A = byte from two hex digits (added to S1), C set; C clear (A = 1) if a
    // character is not a hex digit.
    hexByte()
    {
        hexDigit();
        if (NC) { return; }
        ASL A
        ASL A
        ASL A
        ASL A
        STA Slots.S7
        hexDigit();
        if (NC) { return; }
        ORA Slots.S7
        PHA
        CLC
        ADC Slots.S1
        STA Slots.S1
        PLA
        SEC
    }

    hexDigit()
    {
        Serial.WaitForChar();
        File.ToUpper();
        SEC
        SBC #'0'
        if (NC) { bad(); return; }
        CMP #10
        if (NC) { SEC return; }         // 0-9
        SBC #7                          // C is set here: 'A' becomes 10
        CMP #10
        if (NC) { bad(); return; }
        CMP #16
        if (C) { bad(); return; }
        SEC
    }

    // Discards input until the line has been quiet for 250 ms.
    drain()
    {
        LDA #250
        drainFor();
    }

    // Discards input until the line has been quiet for A ms.
    drainFor()
    {
        STA Slots.S6
        loop
        {
            LDA ZP.TICK0
            STA Slots.S7
            loop
            {
                Serial.IsAvailable();
                if (C)
                {
                    Serial.WaitForChar();
                    break;
                }
                SEC
                LDA ZP.TICK0
                SBC Slots.S7
                CMP Slots.S6
                if (C) { return; }
            }
        }
    }
}
