unit Path
{
    // Paths: '/' separates names; one starting with '/' is absolute, any other is taken from the
    // current folder. All Hopper code (Reggie-16's Hopper_Library.md s.3.18).

    // What follows the last '/': the whole path if there is none, "" for a path ending in '/'
    string GetFileName(string path)
    {
        uint start = path.Length;
        while ((start > 0) && (path[start - 1] != '/'))
        {
            start--;
        }
        return path.Substring(start);
    }

    // Ignoring one final '/', the text up to and including the '/' before it, else "":
    // "/a/b.txt" gives "/a/", "/a/b/" gives "/a/", "/x" gives "/", "b.txt" and "/" give ""
    string GetDirectoryName(string fullPath)
    {
        uint length = fullPath.Length;
        if ((length > 0) && (fullPath[length - 1] == '/'))
        {
            length--;
        }
        while ((length > 0) && (fullPath[length - 1] != '/'))
        {
            length--;
        }
        return fullPath.Substring(0, length);
    }

    // partOne ending in one '/' (an empty one becomes "/"), then partTwo less one leading '/'
    string Combine(string partOne, string partTwo)
    {
        string result = partOne;
        uint length = result.Length;
        if ((length == 0) || (result[length - 1] != '/'))
        {
            result = result + '/';
        }
        if ((partTwo.Length > 0) && (partTwo[0] == '/'))
        {
            return result + partTwo.Substring(1);
        }
        return result + partTwo;
    }

    // From the last '.' after the last '/', the dot included (".txt"); "." when there is none
    string GetExtension(string path)
    {
        uint i = path.Length;
        while (i > 0)
        {
            i--;
            char c = path[i];
            if (c == '/')
            {
                break;
            }
            if (c == '.')
            {
                return path.Substring(i);
            }
        }
        return ".";
    }
}
