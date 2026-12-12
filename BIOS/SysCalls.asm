unit SysCalls
{
    // System call dispatch. An applet loads the call ID into X and jumps through
    // ZP.BIOSDISPATCH, which the reset code points at SystemCallDispatcher.
    //
    // Every call returns with Y as it was on entry (the dispatcher saves it) and with
    // N and Z reflecting A (so PinRead's "Z set when low" holds). X is destroyed.

    const byte callCount = 0x41;

    // handler for each call ID, in ID order (Docs/API.md)
    const uint[] handlers = {
        Heap.Allocate, Heap.Free, Heap.Available, Heap.Maximum,                     // 0x00
        File.Exists, File.Delete, SysCalls.invalid, File.StartSave, File.AppendStream, // 0x04 (0x06: no FileDir)
        File.EndSave, File.StartLoad, File.NextStream, File.Format,                 // 0x09
        Serial.WriteChar, Serial.WaitForChar, Serial.IsAvailable, Serial.IsBreak,   // 0x0D
        Print.String, Serial.WriteChar, Print.Hex, Print.NewLine, Print.Space,      // 0x11
        Print.Spaces,                                                               // 0x16
        Time.Delay, Time.Millis, Time.Seconds,                                      // 0x17
        Long.Add, Long.Sub, Long.Mul, Long.Div, Long.Mod, Long.Print,               // 0x1A
        Long.LT, Long.GT, Long.EQ, Long.NE, Long.LE, Long.GE,                       // 0x20
        GPIO.PinMode, GPIO.PinRead, GPIO.PinWrite,                                  // 0x26
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,     // 0x29: floats are
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,                       // Applets/System/Float.asm
        CFile.Open, CFile.Close, CFile.GetC, CFile.Read, CFile.PutC, CFile.Write,   // 0x30
        Args.Count, Args.Get,                                                       // 0x36
        File.Load, File.Size, SysCalls.invalid, SysCalls.invalid,                   // 0x38 (0x3A, 0x3B: v3's flash calls)
        File.DirChange, File.DirName, File.Rename, File.Entry,                      // 0x3C
        File.FreeSpace                                                              // 0x40
    };

    // X = call ID, other inputs as the call needs
    SystemCallDispatcher()
    {
        CPX # callCount
        if (C)
        {
            invalid();
            return;
        }
        PHY
        PHA
        TXA
        ASL A
        TAX
        PLA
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
