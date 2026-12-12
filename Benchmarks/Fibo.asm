program Fibo
{
    // Fibonacci by its recursion (Hopper's Fibo.hs): Fibo(n) is n for n of 1 or less, and
    // otherwise Fibo(n - 1) + Fibo(n - 2). The argument is 16: Fibo(16) = 987, in 3193 calls
    // (1596 that call twice and 1597 leaves), 16 deep. This times the call.
    //
    //     int fibo(int n)
    //     {
    //         if (n <= 1) {
    //             return n;
    //         }
    //         return fibo(n - 1) + fibo(n - 2);
    //     }
    //
    // Every one of the 3193 calls is a JSR and each returns with RTS. n is in X; the sum is
    // kept in zero page, so each leaf adds its n to it, and a node keeps nothing but X, which
    // it gives back as it found it.
    // Prints "Fibo (16) = 987", then the time.

    #define CPU_65C02S

    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"
    uses "../Applets/System/Time"
    uses "../Applets/System/Long"
    uses "../Applets/System/Shared"
    uses "Stopwatch"

    const byte argument = 16;

    const byte sumL     = 0x60;
    const byte sumH     = 0x61;

    const string fiboText   = "Fibo (16) = ";

    // sum += Fibo(X)
    // Preserves: X
    fibo()
    {
        CPX #2
        if (NC)
        {
            // a leaf: Fibo(n) = n
            TXA
            CLC
            ADC sumL
            STA sumL
            if (C) { INC sumH }
            return;
        }
        DEX
        fibo();         // Fibo(n - 1)
        DEX
        fibo();         // Fibo(n - 2)
        INX
        INX
    }

    Hopper()
    {
        Stopwatch.Start();

        STZ sumL
        STZ sumH
        LDX #argument
        fibo();

        LDA #(fiboText % 256)
        STA ZP.STRL
        LDA #(fiboText / 256)
        STA ZP.STRH
        Print.String();
        LDA sumL
        STA ZP.TOP0
        LDA sumH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        Print.NewLine();
        Stopwatch.Stop();
    }
}
