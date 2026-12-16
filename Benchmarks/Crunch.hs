program Cruncher
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // Interface Age's benchmark program, June 1980: the Prime Number Cruncher. For each n to 1000
    // the k from 2 to 500, l = n / k: l of 0 is a prime, printed; l of 1 goes on; n not l times k
    // goes on; and n that is l times k is not a prime. Reggie-16's listing (TTLSim,
    // usr/src/hopper/crunch.hs), unchanged but for this comment; the IDE's compiler builds it and
    // vm runs it (Benchmarks/README.md).

    Hopper()
    {
        int n;
        int k;
        int l;
        bool composite;

        IO.WriteLn("Starting:");
        for (n = 1; n <= 1000; n++)
        {
            composite = false;
            for (k = 2; k <= 500; k++)
            {
                l = n / k;
                if (l == 0)
                {
                    break;
                }
                if (l != 1)
                {
                    if (l * k == n)
                    {
                        composite = true;
                        break;
                    }
                }
            }
            if (!composite)
            {
                IO.Write(n.ToString() + " ");
            }
        }
        IO.Write(char(7));
        IO.WriteLn();
        IO.WriteLn("Finished.");
    }
}
