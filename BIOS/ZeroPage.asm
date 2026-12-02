unit ZP
{
    // Zero page layout. Addresses 0x00-0x58 belong to the BIOS; applets use 0x59-0xEB.
    // The names and addresses applets compile against (Kernel/Definitions/ZeroPage.asm)
    // are unchanged; the BIOS-internal names below reuse slots applets never touch.

    const byte FLAGS                = 0x00;  // see the Flag enum below
    const byte LastError            = 0x01;  // last ErrorID (applets read / clear it)

    // Heap
    const byte FREELIST             = 0x02;  // first free block, 0 = none
    const byte FREELISTL            = 0x02;
    const byte FREELISTH            = 0x03;
    const byte HEAPSTART            = 0x04;  // first page of the heap
    const byte HEAPSIZE             = 0x05;  // heap size in pages

    // Serial receive ring buffer indexes: the ISR writes, the main line reads
    const byte SerialInWritePointer = 0x06;
    const byte SerialInReadPointer  = 0x07;

    // Shell scratch (0x08-0x09 were the I2C buffer indexes; the BIOS has no I2C buffer calls)
    const byte S0                   = 0x08;
    const byte S1                   = 0x09;

    // I2C bit-bang state
    const byte OutB                 = 0x0A;  // byte being shifted out
    const byte InB                  = 0x0B;  // byte being shifted in
    const byte LastAck              = 0x0C;  // retry counter for EEPROM ACK polling

    const byte TEMP                 = 0x0D;  // very short-lived scratch (leaf code only)

    const byte S2                   = 0x0E;  // shell scratch
    const byte S3                   = 0x0F;

    // 0x10 - 0x1F : parameter registers
    const byte ACC                  = 0x10;
    const byte ACCL                 = 0x10;
    const byte ACCH                 = 0x11;

    const byte TOP                  = 0x12;
    const byte TOP0                 = 0x12;
    const byte TOP1                 = 0x13;
    const byte TOP2                 = 0x14;
    const byte TOP3                 = 0x15;

    const byte NEXT                 = 0x16;
    const byte NEXT0                = 0x16;
    const byte NEXT1                = 0x17;
    const byte NEXT2                = 0x18;
    const byte NEXT3                = 0x19;

    const byte IDX                  = 0x1A;
    const byte IDXL                 = 0x1A;
    const byte IDXH                 = 0x1B;

    const byte IDY                  = 0x1C;
    const byte IDYL                 = 0x1C;
    const byte IDYH                 = 0x1D;

    const byte STR                  = 0x1E;
    const byte STRL                 = 0x1E;
    const byte STRH                 = 0x1F;

    // 0x20 - 0x29 : fixed by the toolchain and the emulator
    const byte JumpTable            = 0x20;
    const byte JumpTableLSB         = 0x20;
    const byte JumpTableMSB         = 0x21;

    const byte BIOSDISPATCH         = 0x22;  // system call vector (set by the reset code)
    const byte BIOSDISPATCHL        = 0x22;
    const byte BIOSDISPATCHH        = 0x23;

    const byte TICK0                = 0x24;  // millisecond counter, LSB first
    const byte TICK1                = 0x25;
    const byte TICK2                = 0x26;
    const byte TICK3                = 0x27;

    const byte EmulatorPCL          = 0x28;
    const byte EmulatorPCH          = 0x29;

    // 0x2A - 0x2F : BIOS state
    const byte ArgLength            = 0x2A;  // bytes of LineBuffer holding the command line
    const byte RamTop               = 0x2B;  // first page above RAM (0x80, 0xC0 or 0xE0)
    const byte S4                   = 0x2C;  // shell scratch
    const byte S5                   = 0x2D;
    const byte S6                   = 0x2E;
    const byte S7                   = 0x2F;

    // 0x30 - 0x41 : shared scratch for leaf services (heap, time, Long, Float)
    const byte M0                   = 0x30;
    const byte M1                   = 0x31;
    const byte M2                   = 0x32;
    const byte M3                   = 0x33;
    const byte M4                   = 0x34;
    const byte M5                   = 0x35;
    const byte M6                   = 0x36;
    const byte M7                   = 0x37;
    const byte M8                   = 0x38;
    const byte M9                   = 0x39;
    const byte M10                  = 0x3A;
    const byte M11                  = 0x3B;
    const byte M12                  = 0x3C;
    const byte M13                  = 0x3D;
    const byte M14                  = 0x3E;
    const byte M15                  = 0x3F;
    const byte M16                  = 0x40;
    const byte M17                  = 0x41;

    // 0x42 - 0x58 : file system
    const byte FS0                  = 0x42;  // File.SectorSource (API)
    const byte FS1                  = 0x43;
    const byte FS2                  = 0x44;  // File.TransferLength (API)
    const byte FS3                  = 0x45;
    const byte FS4                  = 0x46;
    const byte FS5                  = 0x47;
    const byte FS6                  = 0x48;
    const byte FS7                  = 0x49;
    const byte FS8                  = 0x4A;
    const byte FS9                  = 0x4B;
    const byte FS10                 = 0x4C;
    const byte FS11                 = 0x4D;
    const byte FS12                 = 0x4E;
    const byte FS13                 = 0x4F;
    const byte FS14                 = 0x50;
    const byte FS15                 = 0x51;
    const byte FS16                 = 0x52;
    const byte FSOURCEADDRESS       = 0x53;
    const byte FSOURCEADDRESSL      = 0x53;
    const byte FSOURCEADDRESSH      = 0x54;
    const byte FDESTINATIONADDRESS  = 0x55;
    const byte FDESTINATIONADDRESSL = 0x55;
    const byte FDESTINATIONADDRESSH = 0x56;
    const byte FLENGTH              = 0x57;
    const byte FLENGTHL             = 0x57;
    const byte FLENGTHH             = 0x58;

    // Hardware (ZEROPAGE_IO)
    const byte ACIACONTROL          = 0xEC;
    const byte ACIASTATUS           = 0xEC;
    const byte ACIADATA             = 0xED;

    const byte PORTB                = 0xF0;
    const byte PORTA                = 0xF1;
    const byte DDRB                 = 0xF2;
    const byte DDRA                 = 0xF3;
    const byte T1CL                 = 0xF4;
    const byte T1CH                 = 0xF5;
    const byte T1LL                 = 0xF6;
    const byte T1LH                 = 0xF7;
    const byte T2CL                 = 0xF8;
    const byte T2CH                 = 0xF9;
    const byte SR                   = 0xFA;
    const byte ACR                  = 0xFB;
    const byte PCR                  = 0xFC;
    const byte IFR                  = 0xFD;
    const byte IER                  = 0xFE;
    const byte ORA_NO_HANDSHAKE     = 0xFF;

    // Bits of ZP.FLAGS. Bits shared with the IRQ / NMI handlers (Break, XOff) are only
    // changed with TSB / TRB, which cannot be interrupted half way.
    flags Flag
    {
        Break      = 0x01,   // Ctrl-C or NMI seen (set by the ISRs)
        EEPROM     = 0x02,   // the 24AA512 answered at reset
        XOff       = 0x04,   // XOFF sent, XON not yet (set by the ISR, cleared by the main line)
        Formatted  = 0x08,   // the EEPROM holds a valid file system
        Exiting    = 0x80,   // EXIT typed: the shell is leaving
    }

    enum ErrorID
    {
        None              = 0x00,
        InvalidSystemCall = 0x01,
        FileNotFound      = 0x10,
        FilenameExpected  = 0x11,
        FilenameTooLong   = 0x12,
        IllegalFilename   = 0x13,
        DirectoryFull     = 0x14,
        EEPROMFull        = 0x15,
        EEPROMError       = 0x16,
        OutOfMemory       = 0x20,
        HeapCorrupt       = 0x21,
        DivisionByZero    = 0x30,
        NumericOverflow   = 0x31,
    }
}
