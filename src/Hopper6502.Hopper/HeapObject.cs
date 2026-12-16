namespace Hopper6502.Hopper;

/// <summary>
/// The layout of the VM's objects. Every object is a block from the BIOS's heap, or a finished
/// object in the program's image (a string literal, whose count of 1 stands for the program and
/// never reaches 0):
/// <code>
/// 0 count (2)    how many holders the object has
/// 2 type         <see cref="ObjectType"/>
/// 3 element type an array's <see cref="ElementType"/>; 0 otherwise
/// 4 length (2)   characters or elements
/// 6 ...          a string: its capacity (2), its characters, a 0;
///                an array: its elements
/// </code>
/// </summary>
public static class HeapObject
{
    public const int Count = 0;
    public const int Type = 2;
    public const int ElementType = 3;
    public const int Length = 4;
    public const int StringCapacity = 6;
    public const int StringCharacters = 8;
    public const int ArrayElements = 6;

    /// <summary>A string literal as the image holds it.</summary>
    public static byte[] StringConstant(string text)
    {
        var chars = System.Text.Encoding.Latin1.GetBytes(text);
        var bytes = new byte[StringCharacters + chars.Length + 1];
        bytes[Count] = 1;
        bytes[Type] = (byte)ObjectType.String;
        bytes[Length] = (byte)chars.Length;
        bytes[Length + 1] = (byte)(chars.Length >> 8);
        bytes[StringCapacity] = (byte)chars.Length;
        bytes[StringCapacity + 1] = (byte)(chars.Length >> 8);
        chars.CopyTo(bytes, StringCharacters);
        return bytes;
    }
}

/// <summary>The type byte of an object.</summary>
public enum ObjectType : byte
{
    String = 1,
    Array = 2,
}
