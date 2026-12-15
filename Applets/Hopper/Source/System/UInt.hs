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

    uint Max(uint a, uint b)
    {
        if (a > b)
        {
            return a;
        }
        return b;
    }
}
