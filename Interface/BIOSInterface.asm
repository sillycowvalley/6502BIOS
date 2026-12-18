unit BIOSInterface
{
    const uint StackPage0           = 0x0100;
    const uint StackPage1           = 0x0200;
    const uint StackPage2           = 0x0300;
    const uint StackPage3           = 0x0400;
    
    const uint SerialInBuffer       = 0x0500;  // 256-byte buffer 0x0500-0x05FF
    const uint WorkSpace            = 0x0700;  // 256 byte general workspace
    const uint LineBuffer           = WorkSpace; // first 64 bytes (of the 256) for the command line parser
    const uint EntryPoint           = 0x0B00;

    // A LastError value for a program to leave when it fails and has said why itself: the shell
    // prints nothing for it, and it becomes the exit status (Address.ExitStatus, v2).
    const byte Failed               = 0x02;
    
    // System Call IDs - shared enum for client compilation
    // Calling convention: X = SysCall ID, additional params vary by call. IDs are even (twice the
    // call's number) so the BIOS can index its handler table with X directly; an odd ID is not a call.
    // Returns: C set on success, clear on error (unless noted)
    
    enum SysCall
    {
        // Memory Management
        MemAllocate = 0x00,      // In: ZP.ACC = size (16-bit) | Out: ZP.IDX = address, C = success | Allocates memory block
        MemFree = 0x02,          // In: ZP.IDX = address | Out: C = success | Frees memory block  
        MemAvailable = 0x04,     // In: None | Out: ZP.ACC = free bytes | Returns available memory
        MemMaximum = 0x06,       // In: None | Out: ZP.ACC = largest block size | Returns largest contiguous block
        
        // File Operations (requires a disk)
        FileExists = 0x08,       // In: ZP.STR = filename, A = DirWalkAction | Out: C = exists | Checks if file exists
        FileDelete = 0x0A,       // In: ZP.STR = filename | Out: C = success | Deletes file from the disk
        FileDir = 0x0C,          // v2: not in the BIOS (InvalidSystemCall): /bin/ls lists folders with FileEntry
        FileStartSave = 0x0E,    // In: ZP.STR = filename | Out: C = success | Opens file for writing
        FileAppendStream = 0x10, // In: SectorSource = data ptr, TransferLength = bytes | Out: C = success | Writes data chunk
        FileEndSave = 0x12,      // In: A = 0x80 (executable) or 0x00 (data) | Out: C = success | Closes and finalizes file
        FileStartLoad = 0x14,    // In: ZP.STR = filename, A = DirWalkAction | Out: C = success | Opens file for reading
        FileNextStream = 0x16,   // In: None | Out: C = data available, TransferLength = bytes, data in FileDataBuffer | Reads next chunk
        FileFormat = 0x18,       // In: None | Out: C = success | Formats the disk's file system
        
        // Serial I/O
        SerialWriteChar = 0x1A,  // In: A = character | Out: None | Writes character to serial port
        SerialWaitForChar = 0x1C,// In: None | Out: A = character | Blocks until character available
        SerialIsAvailable = 0x1E,// In: None | Out: C = available | Checks if serial input available
        
        IsBreak = 0x20,          // In: None | Out: C = break detected | Checks for Ctrl+C/NMI break
        
        // Print/Console
        PrintString = 0x22,      // In: ZP.STR = string pointer | Out: None | Prints null-terminated string
        PrintChar = 0x24,        // In: A = character | Out: None | Prints single character
        PrintHex = 0x26,         // In: A = byte value | Out: None | Prints byte as 2 hex digits
        PrintNewLine = 0x28,     // In: None | Out: None | Prints newline character
        PrintSpace = 0x2A,       // In: None | Out: None | Prints single space
        PrintSpaces = 0x2C,      // In: Y = count | Out: None | Prints Y spaces
        
        // Timer Services
        TimeDelay = 0x2E,        // In: ZP.TOP = milliseconds (32-bit) | Out: None | Delays execution
        TimeMillis = 0x30,       // In: None | Out: ZP.TOP = ms since boot (32-bit) | Returns millisecond counter
        TimeSeconds = 0x32,      // In: None | Out: ZP.TOP = seconds (32-bit) | Returns seconds since boot
        
        // Long Math (32-bit integer operations): only LongPrint is in the v2 BIOS. The others answer
        // InvalidSystemCall; applets use Applets/System/Long.asm, which carries the code. The IDs stay reserved.
        LongAdd = 0x34,          // In: ZP.NEXT, ZP.TOP | Out: ZP.NEXT = NEXT + TOP | 32-bit addition
        LongSub = 0x36,          // In: ZP.NEXT, ZP.TOP | Out: ZP.NEXT = NEXT - TOP | 32-bit subtraction
        LongMul = 0x38,          // In: ZP.NEXT, ZP.TOP | Out: ZP.NEXT = NEXT * TOP | 32-bit multiplication
        LongDiv = 0x3A,          // In: ZP.NEXT, ZP.TOP | Out: ZP.NEXT = NEXT / TOP | 32-bit division
        LongMod = 0x3C,          // In: ZP.NEXT, ZP.TOP | Out: ZP.NEXT = NEXT % TOP | 32-bit modulo
        LongPrint = 0x3E,        // In: ZP.TOP = value | Out: None (prints to serial) | Prints 32-bit decimal
        LongLT = 0x40,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT < TOP) | Less than comparison
        LongGT = 0x42,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT > TOP) | Greater than comparison
        LongEQ = 0x44,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT == TOP) | Equality comparison
        LongNE = 0x46,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT != TOP) | Not equal comparison
        LongLE = 0x48,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT <= TOP) | Less or equal comparison
        LongGE = 0x4A,           // In: ZP.NEXT, ZP.TOP | Out: C = (NEXT >= TOP) | Greater or equal comparison
        
        // GPIO (uses VIA 65C22 ports A and B)
        PinMode = 0x4C,          // In: A = pin (0-15), Y = mode (0=INPUT, 1=OUTPUT) | Out: None | Configure pin direction
        PinRead = 0x4E,          // In: A = pin (0-15) | Out: A = value (0/1), Z = LOW | Read digital pin state
        PinWrite = 0x50,         // In: A = pin (0-15), Y = value (0/1) | Out: None | Write digital pin state
        
        // Optionals last:
        
        // Float Math (IEEE 754 single precision): not in the v2 BIOS (InvalidSystemCall); applets use
        // Applets/System/Float.asm, which carries the code. The IDs stay reserved.
        FloatAdd = 0x52,         // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: ZP.NEXT = NEXT + TOP | Float addition
        FloatSub = 0x54,         // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: ZP.NEXT = NEXT - TOP | Float subtraction
        FloatMul = 0x56,         // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: ZP.NEXT = NEXT * TOP | Float multiplication
        FloatDiv = 0x58,         // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: ZP.NEXT = NEXT / TOP | Float division
        FloatToLong = 0x5A,      // In: ZP.NEXT (IEEE float) | Out: ZP.NEXT = (long)NEXT | Convert float to long
        FloatLT = 0x5C,          // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: C = (NEXT < TOP) | Float less than
        FloatEQ = 0x5E,          // In: ZP.NEXT, ZP.TOP (IEEE floats) | Out: C = (NEXT == TOP) | Float equality
        
        FOpen = 0x60,            // In: STR=filename, NEXT=mode("w"/"r") | Out: TOP=FILE*/NULL
        FClose = 0x62,           // In: NEXT=FILE* | Out: TOP=0/-1
        FGetC = 0x64,            // In: NEXT=FILE* | Out: TOP=char(0-255)/-1
        FRead = 0x66,            // In: IDX=buffer, IDY = element size, ACC= element count, NEXT=FILE* | Out: TOP=bytes read/-1 (not elements read)
        FPutC = 0x68,            // In: ACC=char(0-255), NEXT=FILE* | Out: TOP=char written/-1
        FWrite = 0x6A,           // In: IDX=buffer, IDY=element size, ACC=element count, NEXT=FILE* | Out: TOP=bytes written/-1 (not elements written)
        
        ArgCount = 0x6C,         // Out: A = number of arguments (including command name)
        ArgGet = 0x6E,           // In:  A = argument index | Out: ZP.STR argument pointer

        // v2 board (CompactFlash); the original BIOS answers InvalidSystemCall
        FileLoad = 0x70,         // In: ZP.STR = filename, ZP.IDX = destination, ZP.ACC = most bytes, A = DirWalkAction | Out: ZP.ACC = bytes loaded, C = success
        FileSize = 0x72,         // In: ZP.STR = filename, A = DirWalkAction | Out: ZP.TOP = length (32-bit), C = success

        // v3 board (flash) only; v1 and v2 answer InvalidSystemCall
        FlashErase = 0x74,       // In: ZP.TOP = flash address (19 bits) in a 4K sector | Out: C = success | Erases the sector
        FlashWrite = 0x76,       // In: ZP.TOP = flash address, ZP.IDX = source (not 0xC000-0xDFFF), ZP.ACC = bytes | Out: C = success, ZP.TOP past the last byte

        // v2 board: folders (paths use '/'; Docs/API.md)
        DirChange = 0x78,        // In: ZP.STR = path of a folder | Out: C = success | Makes it the current folder
        DirName = 0x7A,          // In: ZP.IDX = buffer, A = its size | Out: C = success | The current folder's path ("/" for the root)
        FileRename = 0x7C,       // In: ZP.STR = path, ZP.IDX = new path | Out: C = success | Renames or moves a file or folder (STR changed)
        FileEntry = 0x7E,        // In: ZP.STR = path of a folder, ZP.ACC = entry to start at | Out: C = found, ACC = entry, STR = name, TOP = length, A = flags
        DiskFree = 0x80,         // In: None | Out: C = success, ZP.TOP = free bytes on the disk (32-bit)
        MemAllocateRaw = 0x82,   // In: ZP.ACC = size (16-bit) | Out: ZP.IDX = address, C = success | As MemAllocate, but not cleared
        Chain = 0x84,            // In: ZP.STR = command line (at most 63 characters) | Out: C = accepted | The shell runs it when the program returns
        FileReadAt = 0x86,       // In: ZP.STR = path, A = DirWalkAction, ZP.TOP = offset (24-bit), ZP.IDX = destination, ZP.ACC = most bytes | Out: C = success, ZP.ACC = bytes read (fewer at the end) | Reads from the middle of a file

        // TODO:
        // - I2C
    }
}
