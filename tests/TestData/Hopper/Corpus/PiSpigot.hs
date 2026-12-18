program PiSpigot
{
    #define SERIAL_CONSOLE
    
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Time"

    const uint n = 50; //1000;
    const uint len = 10 * n / 3;

    uint writeUsage = 0;
    
    WriteUInt(uint value)
    {
        switch (writeUsage)
        {
            case 1:  { IO.Write('3'); }
            case 2:  { IO.Write('.'); }
            default: { IO.Write(value.ToString()); }
        }
        writeUsage++;
    }

    Hopper()
    {
        uint i;
        uint j;
        uint k;
        uint q;
        uint x;
        uint nines;
        uint predigit;
        uint[len] a;
        
        IO.WriteLn();
        IO.Write("Pi to ");
        WriteUInt(n);
        IO.WriteLn(" digits:");
        IO.WriteLn();
        long start = Time.Millis;

        // Initialize array
        for (j = 0; j < len; j++) 
        {
            a[j] = 2; // Start with 2s
        }

        nines = 0;
        predigit = 0; // First predigit is 0

        for (j = 1; j <= n; j++)
        {
            q = 0;
            for (i = len; i > 0; i--)
            {
                x = 10 * a[i - 1] + q * i;
                a[i - 1] = x % (2 * i - 1);
                q = x / (2 * i - 1);
            }

            a[0] = q % 10;
            q = q / 10;

            if (q == 9)
            {
                nines++;
            }
            else if (q == 10)
            {    
                WriteUInt(predigit + 1);
                for (k = 1; k <= nines; k++) 
                {
                    WriteUInt(0); // Zeros
                }
                predigit = 0;
                nines = 0;
            }
            else
            {
                WriteUInt(predigit);
                predigit = q;
                if (nines != 0)
                {
                    for (k = 1; k <= nines; k++) 
                    {
                        WriteUInt(9);
                    }
                    nines = 0;
                }
            }
        }
        WriteUInt(predigit);
        long elapsed = (Time.Millis - start); 
        
        IO.WriteLn();
        IO.WriteLn("Done.");
        IO.WriteLn(elapsed.ToString() + " ms");
    }
}

