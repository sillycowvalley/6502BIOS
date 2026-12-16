unit File
{
    // Files on the card, through the BIOS's calls (Applets/VM/Docs/VM.md's services). A file
    // is a sequence of bytes. A file value is a handle: Open gives a reading one, Create a
    // writing one (the file made at once in place of any old one). ONE FILE IS OPEN AT A TIME:
    // opening a second while one is open faults 0x11. A reader closes at its end; a writer at
    // Flush, or when the program ends however it ends. A handle used for the other kind of
    // operation, or once its file is closed, is invalid.
    uses "/Source/System/Directory"

    bool exists(string path) system;
    delete(string path) system;

    // Whether the path names a file (not a folder)
    bool Exists(string path)
    {
        return exists(path) && !Directory.Exists(path);
    }

    // Deletes the file if the path names one; otherwise nothing
    Delete(string path)
    {
        if (Exists(path))
        {
            delete(path);
        }
    }

    // The file's size in bytes; 0 if there is none
    long GetSize(string path) system;

    // The file given the name newPath, or moved; false, nothing changed, if the BIOS refuses
    bool Rename(string path, string newPath) system;

    // A reading handle; invalid if the path names no file
    file Open(string fullpath) system;

    // A writing handle on a new, empty file; invalid if the path cannot be made
    file Create(string fullpath) system;

    bool IsValid(file this) system;

    // The next byte; at the end, or on a handle that is not reading, 0 and the handle invalid
    byte Read(file this) system;

    // The bytes up to the next 10, which is not returned; every 13 dropped. A last line without
    // 10 comes back whole; the call after the last line answers "" and makes the handle invalid
    string ReadLine(file this) system;

    Append(file this, byte content) system;
    Append(file this, string content) system;
    Append(file this, char content)
    {
        Append(this, byte(content));
    }

    // Writes what was appended and closes the file: the handle is invalid afterwards
    Flush(file this) system;
}
