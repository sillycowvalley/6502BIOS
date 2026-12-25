namespace Hopper6502.Asm;

/// <summary>A <c>program</c> or <c>unit</c>.</summary>
public sealed class UnitInfo
{
    /// <summary>The unit's name.</summary>
    public required string Name { get; init; }

    /// <summary>True for the <c>program</c>.</summary>
    public bool IsProgram { get; init; }

    /// <summary>The file it is in.</summary>
    public required SourceFile File { get; init; }

    /// <summary>Units named in <c>friend</c> declarations.</summary>
    public List<string> Friends { get; } = new();
}

/// <summary>A <c>const</c> declaration.</summary>
public sealed class ConstInfo
{
    /// <summary>The full name, <c>Unit.Name</c>.</summary>
    public required string FullName { get; init; }

    /// <summary>The unit it belongs to.</summary>
    public required UnitInfo Unit { get; init; }

    /// <summary>The declared type, without <c>[]</c>.</summary>
    public required string Type { get; init; }

    /// <summary>The name token, for messages.</summary>
    public required Token Token { get; init; }

    /// <summary>The value of a simple constant.</summary>
    public Expr? Value { get; init; }

    /// <summary>True for <c>string</c> constants and arrays: these are data in memory and their value is their address.</summary>
    public bool IsData { get; init; }

    /// <summary>For data: the bytes of a string (with its terminating zero).</summary>
    public byte[]? StringBytes { get; init; }

    /// <summary>For arrays: the element expressions.</summary>
    public List<Expr>? Elements { get; init; }

    /// <summary>For arrays: bytes per element (1 for byte/char, 2 for uint).</summary>
    public int ElementSize { get; init; } = 1;

    /// <summary>For a table of methods that only a jump by RTS uses (<see cref="TableJumpNode"/>): it holds each address less 1.</summary>
    internal bool LessOne { get; set; }

    /// <summary>For a string: the overlay it is in (<c>overlay N;</c>), or 0 for the program.</summary>
    public int Overlay { get; init; }

    /// <summary>For an enum-typed array with no initialiser: the enum, whose members name labels.</summary>
    public EnumInfo? LabelTableEnum { get; set; }

    /// <summary>For a label table: the enum's name as written, resolved after all files are read.</summary>
    public Token? LabelTableType { get; init; }

    /// <summary>Cached value while evaluating (guards against cycles).</summary>
    internal long? Cached { get; set; }

    internal bool Evaluating { get; set; }

    /// <summary>The size of the data in bytes.</summary>
    public int DataSize =>
        StringBytes?.Length
        ?? (LabelTableType != null ? (LabelTableEnum?.LabelTableSize ?? 0)
        : (Elements?.Count ?? 0) * ElementSize);
}

/// <summary>An <c>enum</c> or <c>flags</c> declaration.</summary>
public sealed class EnumInfo
{
    /// <summary>The full name, <c>Unit.Enum</c>.</summary>
    public required string FullName { get; init; }

    /// <summary>The short name.</summary>
    public required string Name { get; init; }

    /// <summary>The unit it belongs to.</summary>
    public required UnitInfo Unit { get; init; }

    /// <summary>Members in declaration order with their value expressions (null = previous + 1).</summary>
    public List<(Token name, Expr? value)> Members { get; } = new();

    /// <summary>Evaluated member values.</summary>
    public Dictionary<string, long> Values { get; } = new(StringComparer.Ordinal);

    /// <summary>The size of a label table indexed by these members (2 bytes per entry, entry at byte offset = value).</summary>
    public int LabelTableSize => Values.Count == 0 ? 0 : (int)Values.Values.Max() + 2;
}

/// <summary>A method.</summary>
public sealed class MethodInfo
{
    /// <summary>The full name, <c>Unit.Name</c>.</summary>
    public required string FullName { get; init; }

    /// <summary>The short name.</summary>
    public required string Name { get; init; }

    /// <summary>The unit it belongs to.</summary>
    public required UnitInfo Unit { get; init; }

    /// <summary>The name token.</summary>
    public required Token Token { get; init; }

    /// <summary>The file's tokens.</summary>
    public required List<Token> Tokens { get; init; }

    /// <summary>Index of the body's opening brace.</summary>
    public int BodyStart { get; init; }

    /// <summary>True for <c>inline</c> methods.</summary>
    public bool IsInline { get; init; }

    /// <summary>True for <c>noopt</c> methods.</summary>
    public bool NoOptimise { get; init; }

    /// <summary>True for <c>fast</c> methods: the packer (SMALLCODE) takes no code out of them into a method of its own.</summary>
    public bool IsFast { get; init; }

    /// <summary>Index of the body's closing brace.</summary>
    public int BodyEnd { get; init; }

    /// <summary>The overlay it is in (<c>overlay N;</c>), or 0 for the program.</summary>
    public int Overlay { get; init; }

    /// <summary>The method's address once laid out.</summary>
    public int Address { get; set; } = -1;

    /// <summary>The method's code once compiled.</summary>
    internal List<Node>? Code { get; set; }

    /// <summary>The size in bytes once laid out.</summary>
    public int Size { get; set; }
}

/// <summary>Everything declared in the program and its units.</summary>
public sealed class Model
{
    /// <summary>Units by name.</summary>
    public Dictionary<string, UnitInfo> Units { get; } = new(StringComparer.Ordinal);

    /// <summary>Constants by full name.</summary>
    public Dictionary<string, ConstInfo> Constants { get; } = new(StringComparer.Ordinal);

    /// <summary>Enums by full name.</summary>
    public Dictionary<string, EnumInfo> Enums { get; } = new(StringComparer.Ordinal);

    /// <summary>Methods by full name.</summary>
    public Dictionary<string, MethodInfo> Methods { get; } = new(StringComparer.Ordinal);

    /// <summary>Full names by short name (constants, methods and enums).</summary>
    public Dictionary<string, List<string>> ShortNames { get; } = new(StringComparer.Ordinal);

    /// <summary>The program unit.</summary>
    public UnitInfo? Program { get; set; }

    /// <summary>Memory ranges kept free with <c>reserve</c>.</summary>
    public List<(int start, int length)> Reserved { get; } = new();

    /// <summary><c>reserve</c> declarations still to be evaluated.</summary>
    public List<(UnitInfo unit, Expr start, Expr length)> PendingReserves { get; } = new();

    /// <summary><c>program Name at origin</c>: where the program runs (Docs/Asm.md, Overlays).</summary>
    public Expr? ProgramAt { get; set; }

    /// <summary><c>program Name exports</c>: its symbols are written as a unit of constants.</summary>
    public bool Exports { get; set; }

    /// <summary>The highest overlay declared (<c>overlay N;</c>); 0 when there are none.</summary>
    public int LastOverlay { get; set; }

    /// <summary>The overlays that start a group (<c>overlay N, 1;</c>), each group with its own area.</summary>
    public HashSet<int> OverlayGroups { get; } = new();

    /// <summary>Records a short name.</summary>
    public void AddShortName(string shortName, string fullName)
    {
        if (!ShortNames.TryGetValue(shortName, out var list))
        {
            list = new List<string>();
            ShortNames[shortName] = list;
        }
        list.Add(fullName);
    }

    /// <summary>True if a declaration with this full name exists.</summary>
    public bool Exists(string fullName) =>
        Constants.ContainsKey(fullName) || Methods.ContainsKey(fullName) || Enums.ContainsKey(fullName);
}
