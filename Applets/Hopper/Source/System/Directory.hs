unit Directory
{
    // Folders on the card, through the BIOS's calls. A directory value names a folder by its
    // absolute path and holds nothing open; every count and listing reads the folder as it is
    // at that moment, in the order the card holds its entries.
    uses "/Source/System/System"
    uses "/Source/System/Path"

    bool exists(string path) system;

    // Whether the path names a folder ("/" always does: the BIOS's test of a folder does not
    // take the root)
    bool Exists(string path)
    {
        return (path == "/") || exists(path);
    }

    // Makes the folder (its parent must exist); nothing if the BIOS refuses
    Create(string path) system;

    delete(string path) system;
    uint count(string path, bool folders) system;
    string entry(string path, bool folders, uint index) system;
    directory held(string path) system;
    string pathOf(directory this) system;

    // Removes the folder if it is empty and not the current one; otherwise nothing
    Delete(string path)
    {
        if (Exists(path))
        {
            delete(path);
        }
    }

    // A handle on the folder, a relative path taken from the current folder; invalid if the
    // path names no folder
    directory Open(string fullpath)
    {
        directory result;
        if ((fullpath.Length != 0) && Exists(fullpath))
        {
            string path = fullpath;
            if (path[0] != '/')
            {
                path = System.CurrentDirectory + path;
            }
            uint length = path.Length;
            if ((length > 1) && (path[length - 1] == '/'))
            {
                path = path.Substring(0, length - 1);
            }
            result = held(path);
        }
        return result;
    }

    bool IsValid(directory this)
    {
        string path = pathOf(this);
        return (path.Length != 0) && Exists(path);
    }

    uint GetDirectoryCount(directory this)
    {
        string path = pathOf(this);
        if (path.Length == 0)
        {
            return 0;
        }
        return count(path, true);
    }

    uint GetFileCount(directory this)
    {
        string path = pathOf(this);
        if (path.Length == 0)
        {
            return 0;
        }
        return count(path, false);
    }

    // The absolute path of the index-th folder in it, ending in '/'; "" at or past the count
    string GetDirectory(directory this, uint index)
    {
        string path = pathOf(this);
        if (path.Length == 0)
        {
            return "";
        }
        string name = entry(path, true, index);
        if (name.Length == 0)
        {
            return "";
        }
        return Path.Combine(path, name) + '/';
    }

    // The absolute path of the index-th file in it; "" at or past the count
    string GetFile(directory this, uint index)
    {
        string path = pathOf(this);
        if (path.Length == 0)
        {
            return "";
        }
        string name = entry(path, false, index);
        if (name.Length == 0)
        {
            return "";
        }
        return Path.Combine(path, name);
    }
}
