unit SysCalls
{
    // System call dispatch. An applet loads the call ID into X and jumps through
    // ZP.BIOSDISPATCH, which the reset code points at SystemCallDispatcher.
    //
    // Every call returns with Y as it was on entry (the dispatcher saves it) and with
    // N and Z reflecting A (so PinRead's "Z set when low" holds). X is destroyed.

    const byte idLimit = 0x86;         // 0x43 calls; their IDs are 0, 2, 4 ... 0x84 (Interface/BIOSInterface.asm)

    // handler for each call ID, in ID order (Docs/API.md); X (the ID, even) indexes it directly
    const uint[] handlers = {
        Heap.Allocate, Heap.Free, Heap.Available, Heap.Maximum,                     // 0x00
        File.Exists, File.Delete, SysCalls.invalid, File.StartSave, File.AppendStream, // 0x08 (0x0C: no FileDir)
        File.EndSave, File.StartLoad, File.NextStream, File.Format,                 // 0x12
        Serial.WriteChar, Serial.WaitForChar, Serial.IsAvailable, Serial.IsBreak,   // 0x1A
        Print.String, Serial.WriteChar, Print.Hex, Print.NewLine, Print.Space,      // 0x22
        Print.Spaces,                                                               // 0x2C
        Time.Delay, Time.Millis, Time.Seconds,                                      // 0x2E
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,     // 0x34: integer maths
        SysCalls.invalid, Long.Print,                                               // is Applets/System/Long.asm
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,     // 0x40
        SysCalls.invalid, SysCalls.invalid,
        GPIO.PinMode, GPIO.PinRead, GPIO.PinWrite,                                  // 0x4C
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,     // 0x52: floats are
        SysCalls.invalid, SysCalls.invalid, SysCalls.invalid,                       // Applets/System/Float.asm
        CFile.Open, CFile.Close, CFile.GetC, CFile.Read, CFile.PutC, CFile.Write,   // 0x60
        Args.Count, Args.Get,                                                       // 0x6C
        File.Load, File.Size, SysCalls.invalid, SysCalls.invalid,                   // 0x70 (0x74, 0x76: v3's flash calls)
        File.DirChange, File.DirName, File.Rename, File.Entry,                      // 0x78
        File.FreeSpace, Heap.AllocateRaw, Args.Chain                                // 0x80
    };

    // X = call ID (even), other inputs as the call needs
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
        BIT Buffers.BreakPending
        if (MI)                         // a break came during the call: the program's handler gets it now
        {
            LDX Address.BreakVector+1
            if (NZ) { toHandler(); }
        }
        TAX                 // N and Z from A, C kept
    }

    // X = the program's break handler's high byte (Address.BreakVector): the call returns to the
    // handler instead, as an interrupt from the program would (BIOS.deliver): with interrupts on
    // and binary mode, the break flag still set, the handler spent. The stack under the frame is
    // left: the handler puts back its own.
    toHandler()
    {
        PHX
        LDA Address.BreakVector
        PHA
        STZ Address.BreakVector+1
        STZ Buffers.BreakPending
        LDA #0
        PHA
        RTI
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
