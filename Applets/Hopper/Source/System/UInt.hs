unit UInt
{
    // uint's members.

    string ToString(uint this) system;

    long ToLong(uint this)
    {
        return this;
    }

    uint Min(uint a, uint b)
    {
        if (a < b)
        {
            return a;
        }
        return b;
    }

    // The decimal digits of content (nothing else) as a uint: false, and returnValue as it was, if
    // there are none, or anything else, or the number is past 65535.
    bool TryParse(string content, ref uint returnValue)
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

    uint Max(uint a, uint b)
    {
        if (a > b)
        {
            return a;
        }
        return b;
    }
}
