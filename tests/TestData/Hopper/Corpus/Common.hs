unit Common
{
    const string HexeExtension = ".hexe";
    
    uses "/Source/System/Runtime"

    uses "/Source/System/System"
    uses "/Source/System/File"
    uses "/Source/System/Directory"
    uses "/Source/System/Path"
    uses "/Source/System/IO"
    uses "Compat"
    
    
    bool doRecursive;
    bool skipConfirmation;
    
    bool cancelled;
    
    string fileMask;
    string maskStartsWith;
    string maskEndsWith;
    
    string errorMessage;
    
    string destinationFolder;                
    string startFolder;
    string singleFile;
    
    bool starDotStarAdded;
    
    record ShellObject
    {
        string Path;
        bool   IsDirectory; // false by default -> File
        
        // directory members    
        uint FileCount;
        uint DirectoryCount;
        uint Skipped;
    }
    
    string StartFolder { get { return startFolder; } }
    string DestinationFolder { get { return destinationFolder; } }
    string ErrorMessage { get { return errorMessage; } set { errorMessage = value; } }
    
    int CompareShellObjects(<ShellObject> this, uint ai, uint bi)
    {
        ShellObject a = this.GetItem(ai);
        ShellObject b = this.GetItem(bi);
        return Compat.Compare((a.Path).ToLower(), (b.Path).ToLower());
    }
    
    string ResolveCommandPath(string command)
    {
        string extension = Path.GetExtension(command);
        extension = Compat.ToLower(extension);
        if ((extension == ".hexe") || (extension == ".cmd")) 
        {
            if (File.Exists(command)) { } // already good
            else
            {
                string binaryname = Path.Combine(CurrentDirectory, command); // current directory?
                if (File.Exists(binaryname)) { command = binaryname; }
                else
                {
                    binaryname = Path.Combine("/Bin", command); // bin folder?
                    if (File.Exists(binaryname)) { command = binaryname; }
                }
            }
        }
        else if (extension == ".")
        {
            string binaryname = command; // full path?
            if (File.Exists(binaryname + HexeExtension))     { command = binaryname + HexeExtension; }
            else if (File.Exists(binaryname + ".cmd"))       { command = binaryname + ".cmd";        }
            else
            {
                binaryname = Path.Combine(CurrentDirectory, command); // current directory?
                if (File.Exists(binaryname + HexeExtension)) { command = binaryname + HexeExtension; }
                else if (File.Exists(binaryname + ".cmd"))   { command = binaryname + ".cmd";        }
                else
                {
                    binaryname = Path.Combine("/Bin", command); // bin folder?
                    if (File.Exists(binaryname + HexeExtension)) { command = binaryname + HexeExtension; }
                    else if (File.Exists(binaryname + ".cmd"))   { command = binaryname + ".cmd";        }
                }
            }
        }
        return command;        
    }
    
    bool TryDirectoryFromPath(string path, ref ShellObject dirObject)
    {
        directory dir = Directory.Open(path);
        bool valid = dir.IsValid();
        if (valid)
        {
            uint skippedFiles;
            uint skippedDirectories;
            dirObject.Path           = path;
            dirObject.IsDirectory    = true;
            dirObject.FileCount      = dir.GetFileCount();
            dirObject.DirectoryCount = dir.GetDirectoryCount();
            dirObject.Skipped        = skippedFiles + skippedDirectories;
        }
        return valid;
    }
    bool TryFileFromPath(string path, ref ShellObject fileObject)
    {
        file fl = File.Open(path);
        bool valid = fl.IsValid();
        if (valid)
        {
            fileObject.Path = path;
        }
        return valid;
    }
    
    string SwitchAlias(string command)
    {
        switch (Compat.ToLower(command))
        {
            case "ls":                { command = "dir";   }
            case "man":               { command = "help";  }
            case "rm":                { command = "del";   }
            case "chdir":             { command = "cd";    }
            case "rd":                { command = "rmdir"; }
            case "md":                { command = "mkdir"; }
            case "cp":                { command = "copy";  }
            case "cmd":               { command = "shell"; }
            case "clear":             { command = "cls"; }
            case "mv":   case "move": { command = "ren";   }
            case "more": case "type": { command = "show";  }
        }
        return command;
    }
    
    Write(string msg)
    {
        IO.Write(msg);
    }
    WriteLn()
    {
        IO.WriteLn();
    }
    
    WriteLn(string msg)
    {
        Common.Write(msg);
        Common.WriteLn();
    }
    Write(string msg, uint foreColour)
    {
#ifdef SERIAL_CONSOLE
        Common.Write("  " + msg);
#else
        IO.Write("  " + msg);
#endif
    }
    WriteLn(string msg, uint foreColour)
    {
        Write(msg, foreColour);
        Common.WriteLn();
    }
        
    ShowArguments()    
    {   
        IO.WriteLn("Options for " + Command.Name + ":");
        Command.ShowArguments();
        if (Command.SupportsRecursive)
        {
            IO.WriteLn("  -s : source directory and all recursive subdirectories");
        }
        if (Command.SupportsConfirmation)
        {
            IO.WriteLn("  -y : skip confirmation for wildcard operation");
        }
        IO.WriteLn("  -h : show help");
    }
    ShowUsage(bool mask)
    {
        IO.WriteLn(Command.Name + " " + Command.Description + "."); 
        IO.WriteLn("Usage for " + Command.Name + ":");    
        IO.Write  ("  " + Command.Name + " ");
        if (Command.SupportsSource)
        {
            if (Command.SupportsDestination)
            {
                IO.Write("<source directory>");
            }
            else
            {
                IO.Write("<directory>");
            }
        }
        if (Command.SupportsMask)
        {
            IO.Write("<mask>");
        }
        if (Command.SupportsDestination)
        {
            IO.Write(" <destination directory>");
        }
        IO.WriteLn();
        if (mask)
        {
            InvalidMask();
        }
        else if (errorMessage != "")
        {
            IO.WriteLn();   
            Common.WriteLn("  " + errorMessage, Compat.White);
        }
    }
    InvalidMask()
    {
        IO.WriteLn();
        Common.WriteLn("Invalid mask for " +     Command.Name + ":", Compat.White);
        Common.WriteLn("  " + errorMessage + ": '" + fileMask + "'", Compat.White);
        IO.WriteLn("    '*.*' : all");
        IO.WriteLn("    'xxx.*' : all with name 'xxx'");
        IO.WriteLn("    '*.xxx' : all with extension 'xxx'");
        IO.WriteLn("    'xxx*' : all with name.ext starting with 'xxx'");
        IO.WriteLn("    '*xxx' : all with name.ext ending with 'xxx'");
    }
    Walk(ShellObject currentDirectory)
    {
        string currentPath         = currentDirectory.Path;
        uint currentFileCount      = currentDirectory.FileCount;
        uint currentDirectoryCount = currentDirectory.DirectoryCount;
        directory dir = Directory.Open(currentPath);
        if (dir.IsValid())
        {
            uint length;
            <ShellObject> objectList;
            for (uint fi = 0; fi < currentFileCount; fi++)
            {
                string filePath = dir.GetFile(fi);
                string filename = Path.GetFileName(filePath);
                string filenameLower = Compat.ToLower(filename);
                if (maskEndsWith.Length != 0)
                {
                    if (!Compat.EndsWith(filenameLower, maskEndsWith))
                    {
                        continue;
                    }
                }
                if (maskStartsWith.Length != 0)
                {
                    if (!Compat.StartsWith(filenameLower, maskStartsWith))
                    {
                        continue;
                    }
                }
                ShellObject fileObject;
                if (Common.TryFileFromPath(filePath, ref fileObject))
                {
                    objectList.Append(fileObject);
                    if (filePath.Length > length)
                    {
                        length = filePath.Length;
                    }
                }
            }
            for (uint di = 0; di < currentDirectoryCount; di++)
            {
                string subFolder = dir.GetDirectory(di);
                ShellObject directoryDir;
                if (Common.TryDirectoryFromPath(subFolder, ref directoryDir))
                {
                    objectList.Append(directoryDir);
                }
            }
            if (!Command.OnDirectory(currentDirectory))
            {
                cancelled = true;
            }
            if (!cancelled)
            {
                // (the original sorts the list with a delegate: not in this library)
                bool first = true;
                foreach (var shellObject in objectList)
                {
                    if (shellObject.IsDirectory)
                    {
                        if (doRecursive)
                        {
                            Walk(shellObject);
                        }
                        else if (Command.Name == "DIR")
                        {
                            // oh, what a lovely hack .. 
                            // (but what other command is interested in subFolders when not recursive?)
                            shellObject.Skipped = 0;
                            cancelled = !Command.OnDirectory(shellObject);
                        }
                    }
                    else
                    {
                        if (Command.SupportsConfirmation)
                        {
                            if (!skipConfirmation)
                            {
                                bool skip;
                                loop
                                {
                                    bool overwrite;
                                    string commandLine = Command.Name + " " + shellObject.Path;
                                    if (SupportsDestination)
                                    {
                                        string fileName = Path.GetFileName(shellObject.Path);
                                        string destinationPath = Path.Combine(Common.DestinationFolder, fileName);
                                        if (!File.Exists(destinationPath))
                                        {
                                            break;
                                        }
                                        commandLine = commandLine + " " + destinationPath;
                                        overwrite = true;
                                    }
                                    Common.Write(commandLine, Compat.White);
                                    if (overwrite)
                                    {
                                        Common.Write("Overwrite", Compat.White);
                                    }
                                    Common.Write("Y/N?", Compat.White);
                                    char c = (IO.Read()).ToUpper();
                                    IO.WriteLn();
                                    switch (c)
                                    {
                                        case 'Y':        { break; }
                                        case 'N':        { skip = true; break; }
                                        case char(0x03): { cancelled = true; break; }
                                    }
                                }
                                if (skip)      { continue; }
                                if (cancelled) { break; }
                            }
                        }
                        if (!Command.OnFile(shellObject, first, length))
                        {
                            cancelled = true;
                        }
                        first = false;
                    }
                    if (cancelled) { break; }
                }
            }
        } // dir.IsValid()
    }
    Walk()
    {
        ShellObject shellObject;
        if (singleFile.Length != 0)
        {
            if (Common.TryFileFromPath(singleFile, ref shellObject))
            {
                _ = Command.OnFile(shellObject, true, singleFile.Length);
            }
        }
        else
        {
            if (Common.TryDirectoryFromPath(startFolder, ref shellObject))
            {
                Walk(shellObject);
            }
        }
        if (cancelled)
        {
            Common.WriteLn("* cancelled *", Compat.White);
        }
    }
    
    bool ValidateMask(string mask)
    {
        bool good;
        
        uint iWDot;
        bool dotFound;
        uint iLastStar;
        uint iStar;
        bool starFound;
        loop
        {
            //WriteLn("'" + mask + "'", Compat.White);
            if (!SupportsMask && !starDotStarAdded)
            {
                errorMessage = "<mask> not supported: '" + mask + "'";
                break;
            }
            if (mask == "*")
            {
                mask = "*.*"; // all
            }
            if (Compat.IndexOf(mask, '.', ref iWDot))
            {
                dotFound = true;
            }
            if (Compat.IndexOf(mask, '*', ref iStar))
            {
                starFound = true;
                _ = Compat.LastIndexOf(mask, '*', ref iLastStar);
            }
            if (mask == "*.*")
            {
                mask = ""; // all
            }
            else if (starFound && (iStar != iLastStar))
            {
                errorMessage = "only one '*' if not '*.*'";
                break; // only one '*' if not '*.*'
            }
            else if (!dotFound)
            {
                if (mask.Length < 2)
                {
                    errorMessage = "bad mask";
                    break;
                }
                else if (Compat.StartsWith(mask, '*'))
                {
                    // *xxxx
                    maskEndsWith = mask.Substring(1);
                    maskEndsWith = Compat.ToLower(maskEndsWith);
                }
                else if (Compat.EndsWith(mask, '*'))
                {
                    // xxxx*
                    maskStartsWith = mask.Substring(0, iStar);
                    maskStartsWith = Compat.ToLower(maskStartsWith);
                }
                else
                {
                    errorMessage = "no '.', then mask must start or end with '*'";
                    break; // no '.', then must start or end with '*'
                }
            }
            else
            {
                <string> parts = Compat.Split(mask, '.');
                if (parts.Count != 2)
                {
                    errorMessage = "too many parts in mask";
                    break;
                }
                
                string fileprefix = parts[0];
                string extension  = parts[1];
                if (fileprefix == "*")
                {
                    // *.xxx
                     maskEndsWith = "." + extension;
                     maskEndsWith = Compat.ToLower(maskEndsWith);
                }
                else if (extension == "*")
                {
                    // xxx.*
                    maskStartsWith = fileprefix + ".";
                    maskStartsWith = Compat.ToLower(maskStartsWith);
                }
                else
                {
                    errorMessage = "bad mask";
                    break;
                }
            }
            good = true;
            break;
        } // loop
        return good;
    }
    
    bool ReplaceDotDot(ref string folder)
    {
        uint iSlash;
        if (Compat.IndexOf(folder, "/..", ref iSlash))
        {
            string prefix = folder.Substring(0, iSlash);
            string suffix = folder.Substring(iSlash+3);
            if (Compat.LastIndexOf(prefix, '/', ref iSlash))
            {
                prefix = prefix.Substring(0, iSlash);
                folder = prefix + suffix;
                return true;
            }
        }
        return false;
    }
    
    bool Arguments()
    {
        bool success = true;
        bool badMask;
        <string> rawargs = System.Arguments;
        <string> args;
        foreach (var arg in rawargs)
        {
            if ((arg.Length == 2) && Compat.StartsWith(arg, '-'))
            {
                errorMessage = "unsupported argument '" + arg + "'";
                switch (arg)
                {
                    case "-h":
                    {
                        errorMessage = "";
                        success = false;
                        break;
                    }
                    case "-s":
                    {
                        if (Command.SupportsRecursive)
                        {
                            doRecursive = true;
                        }
                        else
                        {
                            errorMessage = "recursive folders not supported";
                            success = false;
                            break;
                        }
                    }
                    case "-y":
                    {
                        if (Command.SupportsConfirmation)
                        {
                            skipConfirmation = true;
                        }
                        else
                        {
                            errorMessage = "confirmation not supported";
                            success = false;
                            break;
                        }
                    }
                    default:
                    {
                        if (!Command.Argument(arg))
                        {
                            errorMessage = "unsupported option '" + arg + "'";
                            success = false;
                            break;
                        }
                    }
                }
            }
            else if (startFolder.Length != 0)
            {
                if (SupportsDestination)
                {
                    if (destinationFolder.Length == 0)
                    {
                        destinationFolder = arg;
                    }
                    else
                    {
                        success = false;
                        break;
                    }
                }
                else
                {
                    errorMessage = "<destination directory> not supported: '" + arg + "'";
                    success = false;
                    break;
                }
            }
            else if (Command.SupportsSource)
            {
                startFolder = arg;
            }
            else
            {
                success = false;
                break;
            }
        } // foreach arg
        
        loop
        {
            if (!success)
            {
                break;
            }
            
            if (Command.RequiresArguments && (rawargs.Count == 0))
            {
                success = false;
                break;
            }
            errorMessage = "";
            
            // validate arguments
            if ((startFolder.Length == 0) && Command.SupportsMask)
            {
                startFolder = "*.*";
                starDotStarAdded = true;
            }
            if (Compat.StartsWith(startFolder, '.') && !Compat.StartsWith(startFolder, ".."))
            {
                startFolder = startFolder.Substring(1);
                startFolder = Path.Combine(System.CurrentDirectory, startFolder);
            }
            if (!Compat.StartsWith(startFolder, '/'))
            {
                startFolder = Path.Combine(System.CurrentDirectory, startFolder);
            }
            while (Compat.Contains(startFolder, "/.."))
            {
                if (!ReplaceDotDot(ref startFolder))
                {
                    errorMessage = "invalid <source directory>";
                    success = false;
                    break;
                }
            }
            if (!success)
            {
                break;
            }
            
            if (Compat.StartsWith(destinationFolder, '.') && !Compat.StartsWith(destinationFolder, ".."))
            {
                destinationFolder = destinationFolder.Substring(1);
                destinationFolder = Path.Combine(System.CurrentDirectory, destinationFolder);
            }
            if (!Compat.StartsWith(destinationFolder, '/'))
            {
                destinationFolder = Path.Combine(System.CurrentDirectory, destinationFolder);
            }
            while (Compat.Contains(destinationFolder, "/.."))
            {
                if (!ReplaceDotDot(ref destinationFolder))
                {
                    errorMessage = "invalid <destination directory>";
                    success = false;
                    break;
                }
            }
            if (!success)
            {
                break;
            }
            
            if (Compat.EndsWith(destinationFolder, "/") && (destinationFolder.Length > 1))
            {
                destinationFolder = destinationFolder.Substring(0, destinationFolder.Length-1);
            }
            if (SupportsDestination && !Directory.Exists(destinationFolder))
            {
                errorMessage = "<destination directory> must exist: '" + destinationFolder + "'";
                success = false;
                break;
            }
            
            uint iDot; uint iStar;
            if (!Compat.IndexOf(startFolder, '.', ref iDot) && !Compat.IndexOf(startFolder, '*', ref iStar))
            {
                if (!Compat.EndsWith(startFolder, '/'))
                {
                    startFolder += "/";
                }
                if (Command.SupportsMask)
                {
                    startFolder += "*.*"; // default mask which is later truncated to "" to mean 'all'
                    starDotStarAdded = true;
                }
            }
            uint iSlash;
            if (Compat.LastIndexOf(startFolder, '/', ref iSlash))
            {
                fileMask    = startFolder.Substring(iSlash+1);
                startFolder = startFolder.Substring(0, iSlash);
                if (startFolder.Length == 0)
                {
                    startFolder = "/";
                }
                if (Compat.IndexOf(startFolder, '*', ref iStar))
                {
                    errorMessage = "invalid character '*' in directory path";
                    success = false;
                    break;
                }
                
                if (Command.Name == "MKDIR")
                {
                    if (fileMask.Length != 0)
                    {
                        if (File.Exists(Path.Combine(startFolder, fileMask)))
                        {
                            errorMessage = "'" + Path.Combine(startFolder, fileMask) + "' already exists";
                            success = false;
                            break;
                        }
                    }
                    else if (Directory.Exists(startFolder))
                    {
                        errorMessage = "'" + startFolder + "' already exists";
                        success = false;
                        break;
                    }
                }
                else
                {
                    if (!Directory.Exists(startFolder))
                    {
                        errorMessage = "<source directory> must exist: '" + startFolder + "'";
                        success = false;
                        break;
                    }
                }
            }
            if (success)
            {
                if (SupportsSourceFile)
                {
                    singleFile = Path.Combine(startFolder, fileMask);
                    if (File.Exists(singleFile))
                    {
                        break; // good singleFile
                    }
                    singleFile = ""; // must be a mask..
                }
                if (SupportsMask || (fileMask.Length != 0))
                {
                    success = ValidateMask(fileMask);
                }
                if (!success && SupportsMask)
                {
                    badMask = true;
                    break;
                }
            }
            if (success && SupportsDestination)
            {
                if ((destinationFolder.Length != 0) && (destinationFolder == startFolder))
                {
                    errorMessage = "<source directory> and <destination directory> may not be the same";
                    success = false;
                    break;
                }
            }
            break;
        } // loop
        if (!success)
        {
            Common.ShowUsage(badMask);
            Common.ShowArguments();
        }
 /*
            WriteLn("fileMask='" + fileMask + "'");
            WriteLn("maskStartsWith='" + maskStartsWith + "'");
            WriteLn("maskEndsWith='" + maskEndsWith + "'");
            WriteLn("destinationFolder='" + destinationFolder + "'");
            WriteLn("startFolder='" + startFolder + "'");
            WriteLn("singleFile='" + singleFile + "'");
 */
        return success;
    }
}
