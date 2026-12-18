unit File
{
    // The BIOS's file calls (Docs/API.md#file-system). Every name is a path: '/' separates
    // folders, "." is a folder itself and ".." its parent; a path that does not start with '/'
    // starts at the current folder. Names are case-sensitive: 1-15 characters of 'a'-'z',
    // 'A'-'Z', '0'-'9', '.' and '-'.

    // File System Zero Page Variables (aliases to existing slots)
    const byte SectorSource         = ZP.FS0;                  // for use with LDX [SectorSource], Y for example
    const byte SectorSourceL        = ZP.FS0;                  // Source address for sector ops
    const byte SectorSourceH        = ZP.FS1;

    const byte TransferLength       = ZP.FS2;                  // for use with LDX [TransferLength], Y for example
    const byte TransferLengthL      = ZP.FS2;                  // Bytes to transfer (LSB)
    const byte TransferLengthH      = ZP.FS3;                  // Bytes to transfer (MSB)

    const uint FileDataBuffer       = Address.FileSystemBuffers + 512;  // [512-767]

    // What Exists(), StartLoad(), Load() and Size() look for
    enum FileType
    {
        Any        = 2,  // DirWalkAction.FindFile: any file or folder
        Executable = 3,  // DirWalkAction.FindExecutable: a program
        VM         = 4,  // DirWalkAction.FindVM: a Hopper VM program
        Folder     = 5,  // DirWalkAction.FindFolder: a folder
    }

    // A directory entry's flags (EndSave's A, Entry's A)
    flags Flags
    {
        Data       = 0x00,
        VM         = 0x20,  // a Hopper VM program (the shell runs it through vm)
        Folder     = 0x40,  // a folder: StartSave, then EndSave with this and no data
        Executable = 0x80,  // a program
    }

    // Check if a file exists
    // Input:  ZP.STR = path, A = FileType
    // Output: C set if it exists, clear if not (a bad path sets LastError)
    Exists()
    {
        LDX # SysCall.FileExists
        JMP [ZP.BIOSDISPATCH]
    }

    // Delete a file, or an empty folder that is not the current folder
    // Input:  ZP.STR = path
    // Output: C set on success, clear on error (FileNotFound, DirectoryNotEmpty)
    Delete()
    {
        LDX # SysCall.FileDelete
        JMP [ZP.BIOSDISPATCH]
    }

    // Open a file for writing
    // Input:  ZP.STR = path
    // Output: C set on success, clear on error (IsADirectory: a folder of that name)
    // Note:   Replaces an existing file at EndSave(). Must call EndSave() to finish.
    StartSave()
    {
        LDX # SysCall.FileStartSave
        JMP [ZP.BIOSDISPATCH]
    }

    // Write a data chunk to the file being saved
    // Input:  File.SectorSourceL/H = pointer to data
    //         File.TransferLengthL/H = number of bytes (16-bit)
    // Output: C set on success, clear if the disk is full
    AppendStream()
    {
        LDX # SysCall.FileAppendStream
        JMP [ZP.BIOSDISPATCH]
    }

    // Finish the file being saved
    // Input:  A = Flags (Executable, VM, Data; Folder to make a folder)
    // Output: C set on success, clear on error
    EndSave()
    {
        LDX # SysCall.FileEndSave
        JMP [ZP.BIOSDISPATCH]
    }

    // Open a file for reading
    // Input:  ZP.STR = path, A = FileType
    // Output: C set on success, clear if not found
    // Note:   Prepares the file for NextStream() calls
    StartLoad()
    {
        LDX # SysCall.FileStartLoad
        JMP [ZP.BIOSDISPATCH]
    }

    // Read the next chunk of the open file
    // Input:  None (file must be open via StartLoad())
    // Output: C set if data available, clear if EOF
    //         File.TransferLengthL/H = bytes read (max 256), data in FileDataBuffer
    NextStream()
    {
        LDX # SysCall.FileNextStream
        JMP [ZP.BIOSDISPATCH]
    }

    // Load a whole file
    // Input:  ZP.STR = path, ZP.IDX = destination, ZP.ACC = most bytes, A = FileType
    // Output: C set on success, ZP.ACC = bytes loaded; C clear with LastError
    //         (FileNotFound, OutOfMemory if larger than ACC: nothing loaded)
    Load()
    {
        LDX # SysCall.FileLoad
        JMP [ZP.BIOSDISPATCH]
    }

    // Read from the middle of a file
    // Input:  ZP.STR = path, A = FileType, ZP.TOP = where in the file (24 bits), ZP.IDX = destination,
    //         ZP.ACC = most bytes
    // Output: C set on success, ZP.ACC = bytes read (fewer at the end of the file, 0 past it);
    //         C clear with LastError (FileNotFound). TOP is changed
    ReadAt()
    {
        LDX # SysCall.FileReadAt
        JMP [ZP.BIOSDISPATCH]
    }

    // Length of a file
    // Input:  ZP.STR = path, A = FileType
    // Output: C set on success, ZP.TOP = length (32-bit)
    Size()
    {
        LDX # SysCall.FileSize
        JMP [ZP.BIOSDISPATCH]
    }

    // Format the disk (makes /bin)
    // Input:  None
    // Output: C set on success, clear on error
    // Warning: Erases all files! User confirmation recommended
    Format()
    {
        LDX # SysCall.FileFormat
        JMP [ZP.BIOSDISPATCH]
    }

    // Make a folder the current folder
    // Input:  ZP.STR = path of a folder
    // Output: C set on success, clear with FileNotFound
    DirChange()
    {
        LDX # SysCall.DirChange
        JMP [ZP.BIOSDISPATCH]
    }

    // The current folder's path ("/" for the root)
    // Input:  ZP.IDX = buffer, A = its size
    // Output: C set; clear with FilenameTooLong if it does not fit (the buffer holds "?")
    DirName()
    {
        LDX # SysCall.DirName
        JMP [ZP.BIOSDISPATCH]
    }

    // Rename a file or move it to another folder (folders are not moved)
    // Input:  ZP.STR = path, ZP.IDX = new path
    // Output: C set on success; clear with FileNotFound, FileExists, IsADirectory
    Rename()
    {
        LDX # SysCall.FileRename
        JMP [ZP.BIOSDISPATCH]
    }

    // Free space on the disk
    // Input:  None
    // Output: C set, ZP.TOP = free bytes (32-bit); C clear on a disk error
    Free()
    {
        LDX # SysCall.DiskFree
        JMP [ZP.BIOSDISPATCH]
    }

    // The next entry of a folder
    // Input:  ZP.STR = path of the folder ("" = the current one), ZP.ACC = entry to start at
    // Output: C set: ZP.ACC = its entry number (pass ACC + 1 for the next), ZP.STR = its name,
    //         ZP.TOP = its length, A = its Flags; C clear when there are no more
    Entry()
    {
        LDX # SysCall.FileEntry
        JMP [ZP.BIOSDISPATCH]
    }
}
