program NRL
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // NRL, Noel's Retro Lab's loop test: ten passes, each summing 1 to 1000, a dot for each and
    // the sum last, 500500. An int stops at 32767, so the sum is a long. Reggie-16's listing
    // (TTLSim, usr/src/hopper/nrl.hs), unchanged but for this comment; the IDE's compiler builds
    // it and vm runs it (Benchmarks/README.md).

    Hopper()
    {
        int i;
        int j;
        long s;

        for (i = 1; i <= 10; i++)
        {
            s = 0;
            for (j = 1; j <= 1000; j++)
            {
                s = s + j;
            }
            IO.Write('.');
        }
        IO.WriteLn(s.ToString());
    }
}
