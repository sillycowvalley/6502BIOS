unit IO
{
    // Standard input and output: the serial console, through the VM's services
    // (Applets/VM/Docs/VM.md).

    Write(string s) system;
    Write(char c) system;
    WriteLn() system;
    char Read() system;
    bool IsAvailable { get system; }
    bool IsBreak() system;

    WriteLn(string s)
    {
        Write(s);
        WriteLn();
    }

    // A line typed at the console, echoed as it comes: Enter ends it (not in it), Backspace takes
    // the last character back; other control characters are left out.
    string ReadLn()
    {
        string line;
        loop
        {
            char c = Read();
            if ((c == char(13)) || (c == char(10)))
            {
                WriteLn();
                break;
            }
            if ((c == char(8)) || (c == char(127)))
            {
                uint length = line.Length;
                if (length > 0)
                {
                    string shorter;
                    for (uint i = 0; i + 1 < length; i++)
                    {
                        shorter = shorter + line[i];
                    }
                    line = shorter;
                    Write(char(8));
                    Write(' ');
                    Write(char(8));
                }
                continue;
            }
            if (c >= ' ')
            {
                line = line + c;
                Write(c);
            }
        }
        return line;
    }
}
