program HexDump
{
    uses "/Source/System/System"
    uses "Compat"
    uses "/Source/System/File"
    uses "/Source/System/Directory"
    uses "/Source/System/Path"
    uses "/Source/System/IO"
    uses "/Source/System/Time"
    
    
    {
        
        <string> arguments = System.Arguments;
        
        string filePath;
        bool showHelp;
        
        foreach (var argument in arguments)
        {
            if (filePath.Length != 0)
            {
                showHelp = true;
                break;
            }
            else
            {
                filePath = argument;
            }
        }
        
        if (filePath.Length == 0)
        {
            showHelp = true;
        }
        
        loop
        {
            if (!showHelp)
            {
                // check the file
                if (!File.Exists(filePath))
                {
                    string fullPath = Path.Combine(System.CurrentDirectory, filePath);
                    if (!File.Exists(fullPath))
                    {
                        IO.WriteLn(fullPath);
                        IO.WriteLn("File '" + filePath + "' not found.");
                        showHelp = true;
                    }
                    else
                    {
                        filePath = fullPath;
                    }
                }
            }
            
            if (showHelp)
            {
                IO.WriteLn("HEXDUMP <filepath>");
                break;
            }
            file binFile = File.Open(filePath);
            if (!binFile.IsValid())
            {
                IO.WriteLn("Error attempting to open file '" + filePath +"'");
                break;
            }
            
            uint address = 0;
            loop
            {
                byte b = binFile.Read();
                if (!binFile.IsValid())
                {
                    break;
                }
                if (address % 16 == 0)
                {
                    IO.WriteLn();
                    IO.Write("0x" + Compat.ToHexString(address, 4));
                }
                IO.Write(' ');
                if (address % 8 == 0)
                {
                    IO.Write(' ');
                }
                IO.Write(Compat.ToHexString(b, 2));
                address++;
            }
            IO.WriteLn();
            break;
        }
    }
}
