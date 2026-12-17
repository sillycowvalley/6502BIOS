unit Type
{
    // type's members (Hopper_Library.md s.3.14).

    // The type's name: int, char, ... record; another value's "unknown type 0x.. in Type.ToString()"
    string ToString(type this)
    {
        switch (this)
        {
            case char:       { return "char"; }
            case int:        { return "int"; }
            case byte:       { return "byte"; }
            case uint:       { return "uint"; }
            case bool:       { return "bool"; }
            case enum:       { return "enum"; }
            case flags:      { return "flags"; }
            case delegate:   { return "delegate"; }
            case type:       { return "type"; }
            case float:      { return "float"; }
            case long:       { return "long"; }
            case string:     { return "string"; }
            case pair:       { return "pair"; }
            case array:      { return "array"; }
            case dictionary: { return "dictionary"; }
            case variant:    { return "variant"; }
            case file:       { return "file"; }
            case directory:  { return "directory"; }
            case record:     { return "record"; }
            case list:       { return "list"; }
        }
        byte number = byte(this);
        string text = "unknown type 0x";
        text = text + byte(number >> 4).ToHex() + (number & 15).ToHex();
        return text + " in Type.ToString()";
    }
}
