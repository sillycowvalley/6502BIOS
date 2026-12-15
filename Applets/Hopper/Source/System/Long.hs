unit Long
{
    // long's members.

    string ToString(long this) system;

    long Abs(long value)
    {
        if (value < 0)
        {
            return -value;
        }
        return value;
    }

    long Min(long a, long b)
    {
        if (a < b)
        {
            return a;
        }
        return b;
    }

    long Max(long a, long b)
    {
        if (a > b)
        {
            return a;
        }
        return b;
    }
}
