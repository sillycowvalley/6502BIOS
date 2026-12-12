unit Buffers
{
    // RAM buffers the BIOS adds to Interface/MemoryMap.asm (unit Address).

    const uint NameBuffer       = Address.GeneralBuffer + 32;  // 16 bytes: the current filename, upper case, zero padded
    const uint FATBuffer        = Address.FileSystemBuffers;        // 256 bytes: the allocation table
    const uint SectorBuffer     = Address.FileSystemBuffers;        // v2: 512 bytes: one table, directory or header sector
    const uint DirBuffer        = Address.FileSystemBuffers + 256;  // 256 bytes: one directory sector
    const uint FileDataBuffer   = Address.FileSystemBuffers + 512;  // 256 bytes: one data sector (load / save)

    const uint ChainBuffer      = 0x0680;                           // 64 bytes: the chained command line (Args.Chain)

    const byte HexBufferSize    = Limits.HexBufferSize;
}
