unit IO
{
    // Standard input and output: the serial console, through the VM's services
    // (Applets/VM/Docs/VM.md).

    Write(string s) system;
    Write(char c) system;
    WriteLn() system;
    char Read() system;
    bool IsAvailable { get system; }
    bool IsBreak() system;

    WriteLn(string s)
    {
        Write(s);
        WriteLn();
    }
}
