unit Variant
{
    // variant's members (Hopper_Library.md s.3.15). A variant is unboxed by a cast to the type it
    // holds (another faults 0x09); typeof gives that type.

    // What the variant holds as text: a value type's ToString, a string itself; for anything else
    // "Variant.ToString(..) not implemented for " and its type's name. A float's is not here (its
    // text would bring the float part, hvmf, into every program that writes a variant).
    string ToString(variant this)
    {
        type t = typeof(this);
        switch (t)
        {
            case int:    { return int(this).ToString(); }
            case uint:   { return uint(this).ToString(); }
            case byte:   { return byte(this).ToString(); }
            case char:   { return char(this).ToString(); }
            case bool:   { return bool(this).ToString(); }
            case long:   { return long(this).ToString(); }
            case type:   { return type(this).ToString(); }
            case string: { return string(this); }
        }
        return "Variant.ToString(..) not implemented for " + t.ToString();
    }

    // An int, uint, byte or long as a long; anything else faults 0x09
    long ToLong(variant this)
    {
        switch (typeof(this))
        {
            case int:  { return int(this); }
            case uint: { return uint(this); }
            case byte: { return byte(this); }
        }
        return long(this);
    }
}
