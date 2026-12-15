program NRLBenchmark
{
    #define CPU_65C02S
    
    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"
    uses "../Applets/System/Long"
    uses "../Applets/System/Serial"
    uses "../Applets/System/Shared"
    
    // Document our zero page usage clearly
    const byte iCounter        = 0x80;  // Outer loop counter (1-10)
    const byte jCounterL       = 0x81;  // Inner loop counter low byte
    const byte jCounterH       = 0x82;  // Inner loop counter high byte (1-1000)
    
    const byte sumL            = 0x83;  // Running sum low byte
    const byte sumH            = 0x84;  // Running sum high byte
    const byte sumU            = 0x85;  // Running sum upper byte
    const byte sumT            = 0x86;  // Running sum top byte (32-bit)
    
    // String constants
    const string titleString = "Noel's RetroLab Benchmark\n";
    
    loadSumToNext()
    {
        LDA sumL
        STA ZP.NEXT0
        LDA sumH
        STA ZP.NEXT1
        LDA sumU
        STA ZP.NEXT2
        LDA sumT
        STA ZP.NEXT3
    }
    
    saveSumFromNext()
    {
        LDA ZP.NEXT0
        STA sumL
        LDA ZP.NEXT1
        STA sumH
        LDA ZP.NEXT2
        STA sumU
        LDA ZP.NEXT3
        STA sumT
    }
    
    loadSumToTop()
    {
        LDA sumL
        STA ZP.TOP0
        LDA sumH
        STA ZP.TOP1
        LDA sumU
        STA ZP.TOP2
        LDA sumT
        STA ZP.TOP3
    }
    
    loadJCounterToTop()
    {
        // Use ACC as intermediate for 16-bit j counter
        LDA jCounterL
        STA ZP.ACCL
        LDA jCounterH
        STA ZP.ACCH
        Shared.MoveAccToTop();  // This zeros TOP2 and TOP3 automatically
    }
    
    Hopper()
    {
        // Print title
        LDA #(titleString % 256)
        STA ZP.STRL
        LDA #(titleString / 256)
        STA ZP.STRH
        Print.String();
        
        // Initialize outer loop counter (i = 1)
        LDA #1
        STA iCounter
        
        // Outer loop: FOR i=1 TO 10
        loop
        {
            // Initialize sum to 0 (s = 0)
            STZ sumL
            STZ sumH
            STZ sumU
            STZ sumT
            
            // Initialize inner loop counter (j = 1)
            LDA #1
            STA jCounterL
            STZ jCounterH
            
            // Inner loop: FOR j=1 TO 1000
            loop
            {
                // s = s + j using BIOS Long.Add
                loadSumToNext();
                loadJCounterToTop();
                
                // NEXT = NEXT + TOP
                Long.Add();
                
                saveSumFromNext();
                
                // j++ (increment 16-bit counter)
                INC jCounterL
                if (Z)
                {
                    INC jCounterH
                }
                
                // Check if j > 1000
                LDA jCounterH
                CMP #(1000 / 256)
                if (Z)
                {
                    LDA jCounterL
                    CMP #((1000 % 256) + 1)
                    if (Z)
                    {
                        // j reached 1001, exit inner loop
                        break;
                    }
                }
                else
                {
                    if (C)
                    {
                        // High byte > expected, exit
                        break;
                    }
                }
            } // inner loop
            
            // Print progress dot
            LDA #'.'
            Print.Char();
            
            // i++
            INC iCounter
            
            // Check if i > 10
            LDA iCounter
            CMP #11
            if (Z)
            {
                // i reached 11, exit outer loop
                break;
            }
        } // outer loop
        
        // Print newline after dots
        Print.NewLine();
        
        // Print final sum value
        loadSumToTop();
        Long.Print();
        Print.NewLine();
    }
}
