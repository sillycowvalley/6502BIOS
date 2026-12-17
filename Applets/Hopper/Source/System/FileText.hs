unit FileText
{
    // Whole files at a time (Reggie's File.TryReadAllText, WriteAllText and their kin), in a unit
    // a program names itself so a program without it compiles as it did, called with the unit's
    // name. Each opens, reads or writes and closes the one file a program may have open, so none
    // may be called while a file is open (that faults 0x11, as a second File.Open does).
    uses "/Source/System/File"

    // The file's bytes as text; "" if there is no such file
    string ReadAllText(string path)
    {
        string text;
        if (!File.Exists(path))
        {
            return text;
        }
        file f = File.Open(path);
        loop
        {
            byte b = f.Read();
            if (!f.IsValid())
            {
                break;
            }
            text = text + char(b);
        }
        return text;
    }

    // The file's lines (File.ReadLine's: without their line ends); none if there is no such file
    <string> ReadAllLines(string path)
    {
        <string> lines;
        if (!File.Exists(path))
        {
            return lines;
        }
        file f = File.Open(path);
        loop
        {
            string line = f.ReadLine();
            if (!f.IsValid())
            {
                break;
            }
            lines.Append(line);
        }
        return lines;
    }

    // Reggie's: the file's bytes in content and true; false, content as it was, if there is no such file
    bool TryReadAllText(string path, ref string content)
    {
        if (!File.Exists(path))
        {
            return false;
        }
        content = ReadAllText(path);
        return true;
    }

    // Reggie's: the file's lines in lines and true; false, lines as they were, if there is no such file
    bool TryReadAllLines(string path, ref <string> lines)
    {
        if (!File.Exists(path))
        {
            return false;
        }
        lines = ReadAllLines(path);
        return true;
    }

    // The file made anew with the text in it; false if it could not be made
    bool WriteAllText(string path, string text)
    {
        file f = File.Create(path);
        if (!f.IsValid())
        {
            return false;
        }
        f.Append(text);
        f.Flush();
        return true;
    }

    // The file made anew with each line and a line end (10) after it; false if it could not be made
    bool WriteAllLines(string path, <string> lines)
    {
        file f = File.Create(path);
        if (!f.IsValid())
        {
            return false;
        }
        foreach (var line in lines)
        {
            f.Append(line);
            f.Append(char(10));
        }
        f.Flush();
        return true;
    }
}
