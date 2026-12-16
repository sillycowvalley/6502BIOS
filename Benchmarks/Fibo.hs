program Fibonacci
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // Fibonacci by its recursion, Fibo(16) = 987: the benchmark of calls, 3193 of them.
    // Reggie-16's listing (TTLSim, usr/src/hopper/fibo.hs), unchanged but for this comment; the
    // IDE's compiler builds it and vm runs it (Benchmarks/README.md).

    uint Fibo(uint n)
    {
        if (n <= 1)
        {
            return n;
        }
        return Fibo(n - 1) + Fibo(n - 2);
    }

    Hopper()
    {
        uint arg = 16;
        uint result = Fibo(arg);
        IO.WriteLn("Fibo (" + arg.ToString() + ") = " + result.ToString());
    }
}
