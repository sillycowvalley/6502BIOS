unit System
{
    // The System library (Reggie-16's Hopper_Library.md s.3.1): the value types' units (Float's
    // code is compiled only into a program that uses it, which then runs in hvmf),
    // String and Diagnostics, the program's arguments and the current folder. A program starts
    // with uses "/Source/System/System" and brings the rest (IO, Time, MCU, Memory, File,
    // Directory, Path, Runtime) by their own uses.
    uses "/Source/System/Char"
    uses "/Source/System/Bool"
    uses "/Source/System/Int"
    uses "/Source/System/UInt"
    uses "/Source/System/Byte"
    uses "/Source/System/Long"
    uses "/Source/System/Float"
    uses "/Source/System/String"
    uses "/Source/System/Type"
    uses "/Source/System/Variant"
    uses "/Source/System/Diagnostics"

    uint argCount() system;
    string argGet(uint index) system;
    string currentDirectory() system;

    // The program's arguments, its own name not among them: a new list on every read
    <string> Arguments
    {
        get
        {
            <string> arguments;
            uint count = argCount();
            for (uint i = 1; i < count; i++)
            {
                arguments.Append(argGet(i));
            }
            return arguments;
        }
    }

    // The current folder, absolute and ending in '/' ("/" at the root)
    string CurrentDirectory
    {
        get
        {
            string path = currentDirectory();
            if (path.Length > 1)
            {
                path = path + '/';
            }
            return path;
        }
    }
}
