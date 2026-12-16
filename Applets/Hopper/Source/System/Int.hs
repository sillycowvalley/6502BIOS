unit Int
{
    // int's members.

    string ToString(int this) system;

    long ToLong(int this)
    {
        return this;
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
