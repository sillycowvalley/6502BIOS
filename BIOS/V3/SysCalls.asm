unit SysCalls
{
    // System call dispatch. An applet loads the call ID into X and jumps through
    // ZP.BIOSDISPATCH, which the reset code points at SystemCallDispatcher.
    //
    // Every call returns with Y as it was on entry (the dispatcher saves it) and with
    // N and Z reflecting A (so PinRead's "Z set when low" holds). X is destroyed.

#ifdef HOPPER_V3
    const byte idLimit = 0x78;          // v3: 0x3C calls (FileLoad, FileSize, FlashErase and FlashWrite too); IDs 0, 2 ...
#else
    const byte idLimit = 0x74;          // v2: 0x3A calls (FileLoad and FileSize too); IDs 0, 2 ...
#endif

    // handler for each call ID, in ID order (Docs/API.md)
#ifdef HOPPER_V3
    const uint[] handlers = {
        Heap.Allocate, Heap.Free, Heap.Available, Heap.Maximum,                     // 0x00
        File.Exists, File.Delete, File.Dir, File.StartSave, File.AppendStream,      // 0x04
        File.EndSave, File.StartLoad, File.NextStream, File.Format,                 // 0x09
        Serial.WriteChar, Serial.WaitForChar, Serial.IsAvailable, Serial.IsBreak,   // 0x0D
        Print.String, Serial.WriteChar, Print.Hex, Print.NewLine, Print.Space,      // 0x11
        Print.Spaces,                                                               // 0x16
        Time.Delay, Time.Millis, Time.Seconds,                                      // 0x17
        Long.Add, Long.Sub, Long.Mul, Long.Div, Long.Mod, Long.Print,               // 0x1A
        Long.LT, Long.GT, Long.EQ, Long.NE, Long.LE, Long.GE,                       // 0x20
        GPIO.PinMode, GPIO.PinRead, GPIO.PinWrite,                                  // 0x26
        Float.Add, Float.Sub, Float.Mul, Float.Div, Float.ToLong, Float.LT, Float.EQ, // 0x29
        CFile.Open, CFile.Close, CFile.GetC, CFile.Read, CFile.PutC, CFile.Write,   // 0x30
        Args.Count, Args.Get,                                                       // 0x36
        File.Load, File.Size, Flash.Erase, Flash.Write                              // 0x38
    };
#else
    const uint[] handlers = {
        Heap.Allocate, Heap.Free, Heap.Available, Heap.Maximum,                     // 0x00
        File.Exists, File.Delete, File.Dir, File.StartSave, File.AppendStream,      // 0x04
        File.EndSave, File.StartLoad, File.NextStream, File.Format,                 // 0x09
        Serial.WriteChar, Serial.WaitForChar, Serial.IsAvailable, Serial.IsBreak,   // 0x0D
        Print.String, Serial.WriteChar, Print.Hex, Print.NewLine, Print.Space,      // 0x11
        Print.Spaces,                                                               // 0x16
        Time.Delay, Time.Millis, Time.Seconds,                                      // 0x17
        Long.Add, Long.Sub, Long.Mul, Long.Div, Long.Mod, Long.Print,               // 0x1A
        Long.LT, Long.GT, Long.EQ, Long.NE, Long.LE, Long.GE,                       // 0x20
        GPIO.PinMode, GPIO.PinRead, GPIO.PinWrite,                                  // 0x26
        Float.Add, Float.Sub, Float.Mul, Float.Div, Float.ToLong, Float.LT, Float.EQ, // 0x29
        CFile.Open, CFile.Close, CFile.GetC, CFile.Read, CFile.PutC, CFile.Write,   // 0x30
        Args.Count, Args.Get,                                                       // 0x36
        File.Load, File.Size                                                        // 0x38
    };
#endif

    // X = call ID (even: twice the call's number, as the applets' Interface/ defines them),
    // other inputs as the call needs
    SystemCallDispatcher()
    {
        CPX # idLimit
        if (C)
        {
            invalid();
            return;
        }
        PHY
        callHandler();
        PLY
        TAX                 // N and Z from A, C kept
    }

    callHandler()
    {
        JMP [handlers, X]
    }

    invalid()
    {
        LDA # ErrorID.InvalidSystemCall
        Error();
    }

    // Records the error code in A and returns with C clear.
    Error()
    {
        STA ZP.LastError
        CLC
    }
}
