program Help
{
//#define SERIAL_CONSOLE
    uses "Common"
    
    {
        <string> args = System.Arguments;
        if (args.Count == 0)
        {
            // Inspiration:
            // https://static-bcrf.biochem.wisc.edu/tutorials/unix/basic_unix/dos_and_unix_commands.html
            Common.WriteLn("For more information about a specific command, type HELP <command name>");
            Common.WriteLn("  Command:   Alias:");
            Common.WriteLn("    CD         CHDIR    Displays the name of or changes the current directory.");
            Common.WriteLn("    CLS        CLEAR    Clears the screen.");
            Common.WriteLn("    CMD        SHELL    Starts a new instance of the Hopper Shell.");
            Common.WriteLn("    CP         COPY     Copies on or more files between directories.");
            Common.WriteLn("    DEL        RM       Deletes on or more files.");
            Common.WriteLn("    DIR        LS       Lists files and subdirectories of a directory.");
            Common.WriteLn("    HELP       MAN      Provides help information for Hopper Shell commands.");
#ifdef SERIAL_CONSOLE
            Common.WriteLn("    MORE       TYPE     Echos file content to console.");
#else
            Common.WriteLn("    MORE       TYPE     Displays syntax highlighted file one screen at a time.");
#endif
            Common.WriteLn("    MD         MKDIR    Create new directory.");
            Common.WriteLn("    RD         RMDIR    Remove empty directory.");
            Common.WriteLn("    PORT                Select the current COM port (for DEBUG and HM).");
            Common.WriteLn("    BAUD                Select the baud rate for COM ports (for DEBUG and HM).");
            Common.WriteLn("    SHELL               Launch a nested Hopper Shell within the current one.");
            Common.WriteLn("    EXIT                Quit the current Hopper Shell.");
            // TODO
            //           MEM        FREE
            //           DATE
            //           TIME
            //           REN        MV
        }
        
        else if (args.Count == 1)
        {
            string command = Compat.ToLower(args[0]);
            command = SwitchAlias(command);
            switch (command)
            {
                case "cd":
                case "cls":
                case "copy":
                case "del":
                case "dir":
                case "mkdir":
                case "rmdir":
                case "show":
                {
                    args.Clear();
                    args.Append("-h");
                    
                    command = Common.ResolveCommandPath(command);
                    IO.WriteLn(command);
                }
                default: { Common.WriteLn("no help for command '" + command +"'", Compat.White); }
            }
            
        }
        else
        {
            Common.WriteLn("unsupported arguments", Compat.White);
        }
    }
}
