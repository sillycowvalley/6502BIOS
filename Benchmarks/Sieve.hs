program Sieve
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // The BYTE sieve: Jim Gilbreath, "A High-Level Language Benchmark", BYTE, September 1981,
    // in Hopper: ten iterations over the flags 0 to size, and 1899 primes is correct. The flags
    // are a global, as the listing's are, named flag since flags is a keyword. Reggie-16's
    // listing (TTLSim, usr/src/hopper/sieve.hs), unchanged but for this comment; the IDE's
    // compiler builds it and vm runs it (Benchmarks/README.md).

    const int size = 8190;

    bool[size + 1] flag;

    Hopper()
    {
        int i;
        int prime;
        int k;
        int count;
        int iter;

        IO.WriteLn("10 iterations");
        for (iter = 1; iter <= 10; iter++)
        {
            count = 0;
            for (i = 0; i <= size; i++)
            {
                flag[i] = true;
            }
            for (i = 0; i <= size; i++)
            {
                if (flag[i])
                {
                    prime = i + i + 3;
                    k = i + prime;
                    while (k <= size)
                    {
                        flag[k] = false;
                        k = k + prime;
                    }
                    count++;
                }
            }
        }
        IO.WriteLn(count.ToString() + " primes");
    }
}
