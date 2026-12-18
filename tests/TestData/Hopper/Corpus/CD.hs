program Command
{
//#define SERIAL_CONSOLE
    uses "Common"
    
    string Name                 { get { return "CD";  } }
    string Description          { get { return "display the name of or change the current directory (alias CHDIR)"; } }
    
    bool   SupportsSource       { get { return true;  } } // directory with or without mask as source
    bool   SupportsSourceFile   { get { return false; } } // single file as source (never confirm)
    bool   SupportsDestination  { get { return false; } }
    bool   SupportsMask         { get { return false; } } // *.*
    bool   SupportsRecursive    { get { return false; } } // -s
    bool   SupportsConfirmation { get { return false; } } // -y
    bool   RequiresArguments    { get { return false;  } }
    
    
    ShowArguments() {}
    bool Argument(string arg) { return false; }
    bool OnFile(ShellObject shellObject, bool first, uint maxLength) { return true; }
    
    bool OnDirectory(ShellObject shellObject) 
    { 
        IO.WriteLn(shellObject.Path);
        return true; 
    }
    
    Hopper()
    {
        <string> args = System.Arguments;
        if (args.Count == 0)
        {
            Common.WriteLn(" " + System.CurrentDirectory, Compat.White);
        }
        else
        {
            if (Common.Arguments()) { Walk(); }
        }
    }
}
