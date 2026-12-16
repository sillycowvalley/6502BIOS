unit Int
{
    // int's members.

    string ToString(int this) system;

    long ToLong(int this)
    {
        return this;
    }

    // content as an int: decimal digits after an optional '+' or '-'. False, and returnValue as it
    // was, if anything else is there or the number is outside -32768..32767.
    bool TryParse(string content, ref int returnValue)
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
        if (!UInt.TryParse(digits, ref magnitude))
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

    int Abs(int value)
    {
        if (value < 0)
        {
            return -value;
        }
        return value;
    }

    int Min(int a, int b)
    {
        if (a < b)
        {
            return a;
        }
        return b;
    }

    int Max(int a, int b)
    {
        if (a > b)
        {
            return a;
        }
        return b;
    }
}
