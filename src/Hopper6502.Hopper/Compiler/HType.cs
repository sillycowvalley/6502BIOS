namespace Hopper6502.Hopper.Compiler;

/// <summary>The kinds of value stage 1 compiles (Reggie-16's Hopper_Language.md §3.1).</summary>
public enum TypeKind { Void, Bool, Byte, Char, UInt, Int, Long, String, Array, Enum, Flags, Record, List, Delegate, File, Directory, Float, Dictionary, Pair, Type, Variant }

/// <summary>
/// A type: a kind; for an array its element type and its size (0 for <c>T[]</c>); for a list its
/// element type; for a dictionary (and a pair, what foreach over one yields) its key's type and its
/// value's (the element); for an enum or flags type its name, <c>Unit.Name</c>.
/// </summary>
public sealed record HType(TypeKind Kind, HType? Element = null, int Size = 0, string? Name = null, HType? Key = null)
{
    public static readonly HType Void = new(TypeKind.Void);
    public static readonly HType Bool = new(TypeKind.Bool);
    public static readonly HType Byte = new(TypeKind.Byte);
    public static readonly HType Char = new(TypeKind.Char);
    public static readonly HType UInt = new(TypeKind.UInt);
    public static readonly HType Int = new(TypeKind.Int);
    public static readonly HType Long = new(TypeKind.Long);
    public static readonly HType String = new(TypeKind.String);
    public static readonly HType Float = new(TypeKind.Float);
    public static readonly HType File = new(TypeKind.File);
    public static readonly HType Directory = new(TypeKind.Directory);
    public static readonly HType TypeT = new(TypeKind.Type);
    public static readonly HType Variant = new(TypeKind.Variant);

    public static HType ArrayOf(HType element, int size) => new(TypeKind.Array, element, size);

    public static HType ListOf(HType element) => new(TypeKind.List, element);

    public static HType DictionaryOf(HType key, HType value) => new(TypeKind.Dictionary, value, Key: key);

    public static HType PairOf(HType dictionary) => dictionary with { Kind = TypeKind.Pair };

    /// <summary>An enum or flags type: <paramref name="unit"/>.<paramref name="name"/>.</summary>
    public static HType Named(TypeKind kind, string unit, string name) => new(kind, Name: unit + "." + name);

    /// <summary>A list's elements' kind for the VM: 1 a word, 2 a long, 3 an object.</summary>
    public int ListKind => KindOf(Element!);

    /// <summary>A dictionary's kinds for the VM: its values' (as a list's) | its keys' (1 a word, 3 a string) &lt;&lt; 4.</summary>
    public int DictionaryKinds => KindOf(Element!) | KindOf(Key!) << 4;

    public static int KindOf(HType t) => t.Slots == 2 ? 2 : t.IsObject ? 3 : 1;

    /// <summary>An enum or flags type.</summary>
    public bool IsEnum => Kind is TypeKind.Enum or TypeKind.Flags;

    /// <summary>The value stack slots a value takes: two for a long or a float.</summary>
    public int Slots => Kind is TypeKind.Long or TypeKind.Float ? 2 : Kind == TypeKind.Void ? 0 : 1;

    /// <summary>A heap object: the variable holds it and lets it go (a directory is its path, a string).</summary>
    public bool IsObject => Kind is TypeKind.String or TypeKind.Array or TypeKind.Record or TypeKind.List or TypeKind.Directory or TypeKind.Dictionary or TypeKind.Variant;

    /// <summary>An integer type (a float is not: see <see cref="IsNumber"/>).</summary>
    public bool IsNumeric => Kind is TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long;

    /// <summary>An integer type or float: arithmetic and ordering are defined on it.</summary>
    public bool IsNumber => IsNumeric || Kind == TypeKind.Float;

    /// <summary>One word, compared without a sign.</summary>
    public bool IsUnsignedWord => Kind is TypeKind.Byte or TypeKind.UInt or TypeKind.Char or TypeKind.Bool or TypeKind.Enum or TypeKind.Flags or TypeKind.Delegate or TypeKind.File or TypeKind.Type;

    /// <summary>The unit a dot call on this type goes to (§6.7).</summary>
    public string UnitName => Kind switch
    {
        TypeKind.Bool => "Bool",
        TypeKind.Byte => "Byte",
        TypeKind.Char => "Char",
        TypeKind.UInt => "UInt",
        TypeKind.Int => "Int",
        TypeKind.Long => "Long",
        TypeKind.Float => "Float",
        TypeKind.String => "String",
        TypeKind.Array => "Array",
        TypeKind.List => "List",
        TypeKind.Dictionary => "Dictionary",
        TypeKind.Type => "Type",
        TypeKind.Variant => "Variant",
        TypeKind.File => "File",
        TypeKind.Directory => "Directory",
        TypeKind.Enum or TypeKind.Flags or TypeKind.Record or TypeKind.Delegate => Name![..Name!.IndexOf('.')],
        _ => "",
    };

    /// <summary>Two types are the same type; an array's size counts only when both have one.</summary>
    public bool SameAs(HType other)
    {
        if (Kind != other.Kind) return false;
        if (IsEnum || Kind is TypeKind.Record or TypeKind.Delegate) return Name == other.Name;
        if (Kind == TypeKind.List) return Element!.SameAs(other.Element!);
        if (Kind is TypeKind.Dictionary or TypeKind.Pair) return Key!.SameAs(other.Key!) && Element!.SameAs(other.Element!);
        if (Kind != TypeKind.Array) return true;
        return Element!.SameAs(other.Element!) && (Size == other.Size || Size == 0 || other.Size == 0);
    }

    public override string ToString() => Kind switch
    {
        TypeKind.Array => Element + "[" + (Size > 0 ? Size.ToString() : "") + "]",
        TypeKind.List => "<" + Element + ">",
        TypeKind.Dictionary => "<" + Key + "," + Element + ">",
        TypeKind.Pair => "pair",
        TypeKind.Enum or TypeKind.Flags or TypeKind.Record or TypeKind.Delegate => Name!,
        _ => Kind.ToString().ToLowerInvariant(),
    };

    /// <summary>Whether an integer value fits the type.</summary>
    public bool Holds(long value) => Kind switch
    {
        TypeKind.Byte or TypeKind.Char => value is >= 0 and <= 255,
        TypeKind.UInt => value is >= 0 and <= 65535,
        TypeKind.Int => value is >= -32768 and <= 32767,
        TypeKind.Long => value is >= int.MinValue and <= int.MaxValue,
        _ => false,
    };

    /// <summary>The first type an integer literal with no expected type fits (§6.1).</summary>
    public static HType OfLiteral(long value) =>
        value is >= 0 and <= 255 ? Byte : value is >= 256 and <= 65535 ? UInt : value is >= -32768 and < 0 ? Int : Long;

    /// <summary>
    /// Whether a value of <paramref name="from"/> converts to <paramref name="to"/> implicitly (§5.1).
    /// </summary>
    public static bool Widens(HType from, HType to)
    {
        if (from.SameAs(to)) return true;
        // any value boxes into a variant; a variant unboxes into any type, checked as it runs (§5.4)
        if (to.Kind == TypeKind.Variant || from.Kind == TypeKind.Variant)
            return from.Kind is not (TypeKind.Void or TypeKind.Pair) && to.Kind is not (TypeKind.Void or TypeKind.Pair);
        return (from.Kind, to.Kind) switch
        {
            (TypeKind.Byte, TypeKind.UInt or TypeKind.Int or TypeKind.Long) => true,
            (TypeKind.UInt or TypeKind.Int, TypeKind.Long) => true,
            (TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long, TypeKind.Float) => true,
            _ => false,
        };
    }

    /// <summary>The type's number (Hopper_Language.md §3.9), which typeof gives and a variant holds.</summary>
    public int Number => Kind switch
    {
        TypeKind.Char => 0x01, TypeKind.Int => 0x02, TypeKind.Byte => 0x03, TypeKind.UInt => 0x04, TypeKind.Bool => 0x06,
        TypeKind.Enum => 0x07, TypeKind.Flags => 0x08, TypeKind.Delegate => 0x0B, TypeKind.Type => 0x0C, TypeKind.Float => 0x0D,
        TypeKind.Long => 0x0E, TypeKind.String => 0x0F, TypeKind.Pair => 0x10, TypeKind.Array => 0x12, TypeKind.Dictionary => 0x13,
        TypeKind.Variant => 0x14, TypeKind.File => 0x15, TypeKind.Directory => 0x16, TypeKind.Record => 0x17, TypeKind.List => 0x19,
        _ => 0x00,
    };

    /// <summary>The type numbers' names (Type.ToString's), and the type keywords used as values.</summary>
    public static readonly Dictionary<string, int> Numbers = new(StringComparer.Ordinal)
    {
        ["char"] = 0x01, ["int"] = 0x02, ["byte"] = 0x03, ["uint"] = 0x04, ["bool"] = 0x06, ["enum"] = 0x07, ["flags"] = 0x08,
        ["delegate"] = 0x0B, ["type"] = 0x0C, ["float"] = 0x0D, ["long"] = 0x0E, ["string"] = 0x0F, ["pair"] = 0x10,
        ["array"] = 0x12, ["dictionary"] = 0x13, ["variant"] = 0x14, ["file"] = 0x15, ["directory"] = 0x16, ["record"] = 0x17,
        ["list"] = 0x19,
    };

    /// <summary>The type two numeric operands meet in (§5.1); bytes meet in uint.</summary>
    public static HType? Meet(HType a, HType b)
    {
        if (!a.IsNumeric || !b.IsNumeric) return null;
        if (a.Kind == TypeKind.Long || b.Kind == TypeKind.Long) return Long;
        if (a.Kind == TypeKind.Int && b.Kind == TypeKind.Int) return Int;
        if (a.Kind == TypeKind.Int || b.Kind == TypeKind.Int)
        {
            var other = a.Kind == TypeKind.Int ? b : a;
            return other.Kind == TypeKind.Byte ? Int : Long;
        }
        return UInt;
    }
}
