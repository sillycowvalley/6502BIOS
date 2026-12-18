program Switch
{
    
    uses "/Source/System/System"
    uses "/Source/System/IO"
    
    TestFunction(char switchKey)
    {
        switch (switchKey)
        {
            case 'A':
            {
                IO.WriteLn("A");
            }
            case 'B':
            {
                IO.WriteLn("B");
            }
            case 'C':
            {
                IO.WriteLn("C");
            }
            case 'D':
            {
                IO.WriteLn("D");
            }
            default:
            {
                IO.WriteLn("E");
            }
        }
    }
    
    TestStringFunction(string switchKey)
    {
        switch (switchKey)
        {
            case "A":
            {
                IO.WriteLn("A");
            }
            case "B":
            {
                IO.WriteLn("B");
            }
            case "C":
            {
                IO.WriteLn("C");
            }
            case "D":
            {
                IO.WriteLn("D");
            }
            default:
            {
                IO.WriteLn("E");
            }
        }
    }
    
    {
        TestFunction('A');
        TestFunction('B');
        TestFunction('C');
        TestFunction('D');
        TestFunction('Z');
        
        TestStringFunction("A");
        TestStringFunction("B");
        TestStringFunction("C");
        TestStringFunction("D");
        TestStringFunction("Z");
    }
}