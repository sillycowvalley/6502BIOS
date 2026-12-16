unit Input
{
    // Reading what is typed (Reggie's IO.ReadLn and the value types' TryParse): a unit a program
    // names itself, so a program that does not read input compiles as it did (the board's compiler
    // reads every unit a program uses on every compile). TryParse's four are named for their type:
    // decimal digits, an int's and a long's with an optional '+' or '-'; false, and the ref left as
    // it was, for anything else or a number out of range. A float's is FloatInput's.
    uses "/Source/System/IO"

    // A line typed at the console, echoed as it comes: Enter ends it (not in it), Backspace takes
    // the last character back; other control characters are left out.
    string ReadLn()
    {
        string line;
        loop
        {
            char c = IO.Read();
            if ((c == char(13)) || (c == char(10)))
            {
                IO.WriteLn();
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
                    IO.Write(char(8));
                    IO.Write(' ');
                    IO.Write(char(8));
                }
                continue;
            }
            if (c >= ' ')
            {
                line = line + c;
                IO.Write(c);
            }
        }
        return line;
    }

    bool TryParseUInt(string content, ref uint returnValue)
    {
        uint length = content.Length;
        if (length == 0)
        {
            return false;
        }
        uint value = 0;
        for (uint i = 0; i < length; i++)
        {
            char c = content[i];
            if ((c < '0') || (c > '9'))
            {
                return false;
            }
            uint digit = uint(c) - 48;
            if ((value > 6553) || ((value == 6553) && (digit > 5)))
            {
                return false;
            }
            value = value * 10 + digit;
        }
        returnValue = value;
        return true;
    }

    bool TryParseInt(string content, ref int returnValue)
    {
        uint length = content.Length;
        uint start = 0;
        bool negative = false;
        if ((length > 0) && ((content[0] == '-') || (content[0] == '+')))
        {
            negative = content[0] == '-';
            start = 1;
        }
        string digits;
        for (uint i = start; i < length; i++)
        {
            digits = digits + content[i];
        }
        uint magnitude;
        if (!TryParseUInt(digits, ref magnitude))
        {
            return false;
        }
        if (negative)
        {
            if (magnitude > 32768)
            {
                return false;
            }
            if (magnitude == 32768)
            {
                returnValue = -32767 - 1;
                return true;
            }
            returnValue = -int(magnitude);
            return true;
        }
        if (magnitude > 32767)
        {
            return false;
        }
        returnValue = int(magnitude);
        return true;
    }

    bool TryParseByte(string content, ref byte returnValue)
    {
        uint value;
        if (!TryParseUInt(content, ref value) || (value > 255))
        {
            return false;
        }
        returnValue = byte(value);
        return true;
    }

    bool TryParseLong(string content, ref long returnValue)
    {
        uint length = content.Length;
        uint start = 0;
        bool negative = false;
        if ((length > 0) && ((content[0] == '-') || (content[0] == '+')))
        {
            negative = content[0] == '-';
            start = 1;
        }
        if (start == length)
        {
            return false;
        }
        long value = 0;         // the number negated, so -2147483648 fits
        for (uint i = start; i < length; i++)
        {
            char c = content[i];
            if ((c < '0') || (c > '9'))
            {
                return false;
            }
            long digit = uint(c) - 48;
            if ((value < -214748364) || ((value == -214748364) && (digit > 8)))
            {
                return false;
            }
            value = value * 10 - digit;
        }
        if (!negative)
        {
            if (value == -2147483647 - 1)
            {
                return false;
            }
            value = -value;
        }
        returnValue = value;
        return true;
    }
}
