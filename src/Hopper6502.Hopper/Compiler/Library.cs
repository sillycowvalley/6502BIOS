namespace Hopper6502.Hopper.Compiler;

/// <summary>
/// The library's <c>system;</c> members and the VM code each is (<c>Applets/Hopper/Source/System</c>,
/// <c>Applets/Hopper/VM/Docs/HVM.md</c>'s services). A member is named <c>Unit.Name(types)</c>.
/// </summary>
public static class Library
{
    private static readonly Dictionary<string, (OpCode Op, int Operand)[]> members = new(StringComparer.Ordinal)
    {
        ["IO.Write(string)"] = Sys(Service.WriteString),
        ["IO.Write(char)"] = Sys(Service.WriteChar),
        ["IO.WriteLn()"] = Sys(Service.WriteLn),
        ["IO.Read()"] = Sys(Service.ReadChar),
        ["IO.IsAvailable()"] = Sys(Service.IsAvailable),
        ["IO.IsBreak()"] = Sys(Service.IsBreak),
        ["Int.ToString(int)"] = Sys(Service.IntToString),
        ["UInt.ToString(uint)"] = Sys(Service.UIntToString),
        ["Byte.ToString(byte)"] = Sys(Service.UIntToString),
        ["Long.ToString(long)"] = Sys(Service.LongToString),
        ["Float.ToString(float,byte)"] = Sys(Service.FloatToString),
        ["Time.Millis()"] = Sys(Service.Millis),
        ["Time.Seconds()"] = Sys(Service.Seconds),
        ["Time.Delay(uint)"] = Sys(Service.Delay),
        ["MCU.PinMode(byte,byte)"] = Sys(Service.PinMode),
        ["MCU.DigitalRead(byte)"] = Sys(Service.PinRead),
        ["MCU.DigitalWrite(byte,bool)"] = Sys(Service.PinWrite),
        ["Diagnostics.Die(byte)"] = Sys(Service.Die),
        ["Memory.Available()"] = Sys(Service.MemAvailable),
        ["Memory.ReadByte(uint)"] = new[] { (OpCode.READB, -1) },
        ["Memory.WriteByte(uint,byte)"] = new[] { (OpCode.WRITEB, -1) },
        ["Memory.ReadWord(uint)"] = new[] { (OpCode.READW, -1) },
        ["Memory.WriteWord(uint,uint)"] = new[] { (OpCode.WRITEW, -1) },
        ["System.argCount()"] = Sys(Service.ArgCount),
        ["System.argGet(uint)"] = Sys(Service.ArgGet),
        ["System.currentDirectory()"] = Sys(Service.CurrentDirectory),
        ["Runtime.Chain(string)"] = Sys(Service.Chain),
        ["File.exists(string)"] = Sys(Service.FileExists),
        ["File.delete(string)"] = Sys(Service.FileDelete),
        ["File.GetSize(string)"] = Sys(Service.FileSize),
        ["File.Rename(string,string)"] = Sys(Service.FileRename),
        ["File.Open(string)"] = Sys(Service.FileOpen),
        ["File.Create(string)"] = Sys(Service.FileCreate),
        ["File.Read(file)"] = Sys(Service.FileRead),
        ["File.ReadLine(file)"] = Sys(Service.FileReadLine),
        ["File.Append(file,byte)"] = Sys(Service.FileAppendByte),
        ["File.Append(file,string)"] = Sys(Service.FileAppendString),
        ["File.Flush(file)"] = Sys(Service.FileFlush),
        ["File.IsValid(file)"] = Sys(Service.FileIsValid),
        ["Directory.Exists(string)"] = Sys(Service.DirExists),
        ["Directory.delete(string)"] = Sys(Service.FileDelete),
        ["Directory.Create(string)"] = Sys(Service.DirCreate),
        ["Directory.count(string,bool)"] = Sys(Service.DirCount),
        ["Directory.entry(string,bool,uint)"] = Sys(Service.DirName),
        // a directory is its path, a string: the two convert with no code
        ["Directory.held(string)"] = Array.Empty<(OpCode, int)>(),
        ["Directory.pathOf(directory)"] = Array.Empty<(OpCode, int)>(),
    };

    private static (OpCode, int)[] Sys(Service s) => new[] { (OpCode.SYS, (int)s) };

    /// <summary>Emits the member's code; false when the VM has none for it.</summary>
    public static bool TryEmit(string member, Emitter e)
    {
        if (!members.TryGetValue(member, out var code)) return false;
        foreach (var (op, operand) in code)
        {
            if (operand < 0) e.Op(op);
            else e.Op(op, operand);
        }
        return true;
    }
}
