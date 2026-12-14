unit Buffers
{
    // RAM buffers the BIOS adds to Interface/MemoryMap.asm (unit Address).

    const uint NameBuffer       = Address.GeneralBuffer + 32;  // 16 bytes: the current filename, upper case, zero padded
    const uint FATBuffer        = Address.FileSystemBuffers;        // 256 bytes: the allocation table
    const uint SectorBuffer     = Address.FileSystemBuffers;        // v2: 512 bytes: one table, directory or header sector
    const uint DirBuffer        = Address.FileSystemBuffers + 256;  // 256 bytes: one directory sector
    const uint FileDataBuffer   = Address.FileSystemBuffers + 512;  // 256 bytes: one data sector (load / save)

    const uint ChainBuffer      = 0x0648;                           // 120 bytes: the queue of chained lines (Args.Chain)
    const byte ChainSize        = 120;
    const uint ChainEnd         = 0x0637;                           // bytes queued in ChainBuffer (0: none)
    const uint ChainIns         = 0x0638;                           // end of the lines the running program queued

    const byte HexBufferSize    = Limits.HexBufferSize;
}
