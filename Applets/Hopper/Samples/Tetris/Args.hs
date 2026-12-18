unit Args
{
    uses "/Source/System/System"

    // tetris's arguments (tetris.hs), read as the C reads them
    // (stage_g_user\tetris.c, main): each option a word of its own, -d
    // alone and -s and -l each with a number after it, a seed 0 to 32,767
    // and a level 0 to 9; anything else is the usage line.

    // A number of digits alone, 0 to 32,767, or -1.
    int readnum(string s)
    {
        if (s.Length == 0)
        {
            return -1;
        }
        long n = 0;
        uint i;
        for (i = 0; i < s.Length; i++)
        {
            char c = s[i];
            if ((c < '0') || (c > '9'))
            {
                return -1;
            }
            n = n * 10 + long(uint(c) - uint('0'));
            if (n > 32767)
            {
                return -1;
            }
        }
        return int(n);
    }

    // -d, -s seed and -l level, or false for anything else.
    bool Read(ref int seed, ref int level, ref bool demo)
    {
        <string> args = System.Arguments;
        uint i = 0;
        while (i < args.Count)
        {
            string s = args[i];
            if ((s.Length != 2) || (s[0] != '-'))
            {
                return false;
            }
            if (s[1] == 'd')
            {
                demo = true;
                i++;
                continue;
            }
            if (i + 1 >= args.Count)
            {
                return false;
            }
            int n = readnum(args[i + 1]);
            if (s[1] == 's')
            {
                if (n < 0)
                {
                    return false;
                }
                seed = n;
            }
            else if (s[1] == 'l')
            {
                if ((n < 0) || (n > 9))
                {
                    return false;
                }
                level = n;
            }
            else
            {
                return false;
            }
            i = i + 2;
        }
        return true;
    }
}
