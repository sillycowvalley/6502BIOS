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

    // A 16-bit xorshift (7, 9, 8), as Reggie-16's: the state starts at 1, so an unseeded program
    // draws the same sequence every run. Answers the state less its top bit.
    uint randomState;     // 0 stands for 1 (a zero state would stay zero): no initialiser, no code in every program

    uint Random()
    {
        uint s = randomState;
        if (s == 0) { s = 1; }
        s = s ^ (s << 7);
        s = s ^ (s >> 9);
        s = s ^ (s << 8);
        randomState = s;
        return s & 0x7FFF;
    }

    // The state set to seed, or to 1 for 0
    Seed(uint seed)
    {
        randomState = seed;
    }
}
