unit Address
{
    const uint SerialInBuffer   = 0x0500;  // 256-byte receive ring buffer
    const uint LineBuffer       = 0x0700;  // 64 bytes: the command line, arguments separated by nulls
    const uint HexBuffer        = 0x0740;  // 128 bytes: one Intel HEX record's data
    const uint GeneralBuffer    = 0x07C0;  // 32 bytes: program names built by the shell
    const uint NameBuffer       = 0x07E0;  // 16 bytes: the current filename, upper case, zero padded
    const uint FATBuffer        = 0x0800;  // 256 bytes: sector 0 of the EEPROM (allocation table)
    const uint DirBuffer        = 0x0900;  // 256 bytes: one directory sector
    const uint FileDataBuffer   = 0x0A00;  // 256 bytes: one data sector (load / save)
    const uint UserMemory       = 0x0B00;  // applets load here; the heap follows them

    const byte LineBufferSize   = 64;
    const byte HexBufferSize    = 128;
}
