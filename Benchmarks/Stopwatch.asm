unit Stopwatch
{
    // The benchmarks' timing: Start() reads the BIOS millisecond clock (TimeMillis), Stop()
    // reads it again and prints the difference as "<n> ms" on a line of its own.
    // The program that uses this unit also uses Definitions, Print, Time, Long and Shared.

    const byte startMs  = 0xDC;   // 0xDC-0xDF: the clock at Start()

    const string msText = " ms\n";

    // Remembers the time now.
    // Munts: A, X, Y, ZP.TOP, M0-M7
    Start()
    {
        Time.Millis();
        LDA ZP.TOP0
        STA startMs+0
        LDA ZP.TOP1
        STA startMs+1
        LDA ZP.TOP2
        STA startMs+2
        LDA ZP.TOP3
        STA startMs+3
    }

    // Prints the milliseconds since Start(): "<n> ms" and a new line.
    // Munts: A, X, Y, ZP.TOP, ZP.NEXT, M0-M7
    Stop()
    {
        Time.Millis();
        Shared.MoveTopToNext();
        LDA startMs+0
        STA ZP.TOP0
        LDA startMs+1
        STA ZP.TOP1
        LDA startMs+2
        STA ZP.TOP2
        LDA startMs+3
        STA ZP.TOP3
        Long.Sub();
        Shared.MoveNextToTop();
        Long.Print();
        LDA #(msText % 256)
        STA ZP.STRL
        LDA #(msText / 256)
        STA ZP.STRH
        Print.String();
    }
}
