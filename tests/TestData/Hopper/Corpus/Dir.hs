program Command
{
//#define SERIAL_CONSOLE
    uses "Common"
    
    string Name                 { get { return "DIR";  } }
    string Description          { get { return "list files and subdirectories of a directory (alias LS)"; } }
    
    bool   SupportsSource       { get { return true;  } } // directory with or without mask as source
    bool   SupportsSourceFile   { get { return true;  } } // single file as source (never confirm)
    bool   SupportsDestination  { get { return false; } }
    bool   SupportsMask         { get { return true;  } } // *.*
    bool   SupportsRecursive    { get { return true;  } } // -s
    bool   SupportsConfirmation { get { return false; } } // -y
    bool   RequiresArguments    { get { return false;  } }
    
    bool doFullPaths;
    bool doTimeStamp;
    bool doCheckSum;
    
    ShowArguments()
    {
        Common.WriteLn("  -f : show full paths for each file");
        Common.WriteLn("  -t : include time and date stamp");
        Common.WriteLn("  -c : include crc-16 checksums");
    }  
    bool Argument(string arg)
    {
        switch(arg)
        {
            case "-f": { doFullPaths = true; }
            case "-t": { doTimeStamp = true; }
            case "-c": { doCheckSum  = true; }
            default:   { return false;       }
        }
        return true;
    }
    bool OnFile(ShellObject shellObject, bool first, uint maxLength)
    {
        string path = shellObject.Path;
        string filename = path;
        if (!doFullPaths)
        {
            filename  = Path.GetFileName(path);
            maxLength = maxLength + filename.Length - path.Length;
            Common.Write(" ");
        }
        Common.Write(Compat.Pad(filename, ' ', maxLength), Compat.White);
        if (doTimeStamp)
        {
            string time = "";
            string date = "";
            Common.Write("  "  + date + "  " + time, Compat.White);
        }
        if (doCheckSum)
        {
            uint crc = Compat.CRC16(path);
            Common.Write("  0x"  +  Compat.ToHexString(crc, 4), Compat.White);
        }
        Common.WriteLn();
        return true;
    } 
    bool OnDirectory(ShellObject shellObject)
    {
        if (!doFullPaths)
        {
            Common.WriteLn(shellObject.Path, Compat.White);
            if (shellObject.Skipped != 0)
            {
                string plural = (shellObject.Skipped == 1) ? "" : "s";
                Common.WriteLn("  " + (shellObject.Skipped).ToString() + " non Hopper compliant path" + plural + " ignored under " + shellObject.Path, Compat.White);
            }
        }
        return true;
    }
    
    {
        if (Common.Arguments()) { Common.Walk(); }
    }
}
