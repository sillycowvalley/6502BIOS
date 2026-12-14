namespace Hopper6502.Asm;

/// <summary>
/// Looks names up the way Hopper does: in the current unit first, then in any unit, with
/// <c>Unit.Name</c>, <c>Enum.Member</c> and <c>Unit.Enum.Member</c> forms. Addresses of
/// data and methods are deferred until layout.
/// </summary>
public class NameResolver : INameResolver
{
    private readonly Model model;
    private readonly UnitInfo unit;

    /// <summary>Creates a resolver for code in <paramref name="unit"/>.</summary>
    public NameResolver(Model model, UnitInfo unit)
    {
        this.model = model;
        this.unit = unit;
    }

    /// <summary>Called when a method's address is used (so it gets assembled).</summary>
    public Action<MethodInfo>? MethodUsed { get; init; }

    /// <summary>Called when a data constant's address is used (so it gets placed).</summary>
    public Action<ConstInfo>? DataUsed { get; init; }

    /// <summary>Returns a data constant's address once laid out, else null.</summary>
    public Func<ConstInfo, int?>? DataAddress { get; init; }

    /// <summary>
    /// Called with each constant (a <see cref="ConstInfo"/>) or enum member (an
    /// <c>(EnumInfo, string)</c>) whose value is taken (UnitImage: what an image depends on).
    /// </summary>
    public Action<object>? ValueFrom { get; init; }

    /// <inheritdoc/>
    public long Resolve(Token name)
    {
        object found = Lookup(name);
        switch (found)
        {
            case long value:
                return value;
            case ConstInfo c when c.IsData:
            {
                DataUsed?.Invoke(c);
                int? address = DataAddress?.Invoke(c);
                if (address == null) throw new DeferredValueException();
                return address.Value;
            }
            case ConstInfo c:
                ValueFrom?.Invoke(c);
                return Evaluate(c);
            case MethodInfo m:
                MethodUsed?.Invoke(m);
                if (m.Address < 0) throw new DeferredValueException();
                return m.Address;
        }
        throw new AsmException(name, $"'{name.Text}' is not a value");
    }

    /// <summary>Evaluates a simple constant (in its own unit), caching the result.</summary>
    public long Evaluate(ConstInfo c)
    {
        if (c.Cached.HasValue) return c.Cached.Value;
        if (c.Evaluating) throw new AsmException(c.Token, $"constant '{c.FullName}' refers to itself");
        c.Evaluating = true;
        try
        {
            var inner = new NameResolver(model, c.Unit) { MethodUsed = MethodUsed, DataUsed = DataUsed, DataAddress = DataAddress, ValueFrom = ValueFrom };
            long value = c.Value!.Evaluate(inner);
            c.Cached = value;
            return value;
        }
        finally
        {
            c.Evaluating = false;
        }
    }

    /// <summary>
    /// Finds what a name refers to: a <see cref="long"/> (enum member), a <see cref="ConstInfo"/>
    /// or a <see cref="MethodInfo"/>.
    /// </summary>
    public object Lookup(Token name)
    {
        var candidates = Candidates(name.Text);
        if (candidates.Count == 0) throw new AsmException(name, $"unknown name '{name.Text}'");
        if (candidates.Count == 1) return CheckVisible(name, candidates[0]);
        // the same name in several units is fine if every one has the same value
        if (candidates.All(x => x is ConstInfo { IsData: false } || x is long))
        {
            var values = candidates.Select(x => x is long l ? l : Evaluate((ConstInfo)x)).Distinct().ToList();
            if (values.Count == 1) return CheckVisible(name, candidates[0]);
        }
        string where = string.Join(", ", candidates.Select(Describe));
        throw new AsmException(name, $"'{name.Text}' is ambiguous ({where}): qualify it with its unit");
    }

    /// <summary>True if the name refers to anything (whether or not it is visible here).</summary>
    public bool Exists(string text) => Candidates(text).Count > 0;

    /// <summary>Finds a method by name, or null; throws if it is private to another unit.</summary>
    public MethodInfo? FindMethod(Token name)
    {
        var methods = FindMethods(name.Text);
        var found = methods.Count == 1 ? methods[0] : methods.FirstOrDefault(m => m.Unit == unit);
        if (found != null) CheckVisible(name, found);
        return found;
    }

    /// <summary>
    /// Hopper's visibility rule (Types.IsVisibleConstant, FindVisibleOverload): a constant or method
    /// whose name starts with a lower-case letter belongs to its unit and the units that unit names
    /// in <c>friend</c>; from anywhere else it is an error. Hopper looks up an unqualified
    /// lower-case name only in the current unit, so a friend must qualify it. Enum members are not checked.
    /// </summary>
    private object CheckVisible(Token name, object found)
    {
        UnitInfo? owner = found switch { ConstInfo c => c.Unit, MethodInfo m => m.Unit, _ => null };
        if (owner == null || owner == unit) return found;
        string fullName = found is ConstInfo ci ? ci.FullName : ((MethodInfo)found).FullName;
        string member = fullName[(fullName.IndexOf('.') + 1)..];
        if (!char.IsLower(member[0])) return found;
        if (!owner.Friends.Contains(unit.Name, StringComparer.Ordinal))
            throw new AsmException(name, $"'{fullName}' is private (only {owner.Name} and its friends may use it)");
        if (!name.Text.Contains('.'))
            throw new AsmException(name, $"'{name.Text}' is private to {owner.Name}: a friend must write '{fullName}'");
        return found;
    }

    /// <summary>Every method the name could mean.</summary>
    public List<MethodInfo> FindMethods(string text) => Candidates(text).OfType<MethodInfo>().ToList();

    private static string Describe(object x) => x switch
    {
        ConstInfo c => c.FullName,
        MethodInfo m => m.FullName + "()",
        _ => "enum member",
    };

    private List<object> Candidates(string text)
    {
        var result = new List<object>();
        string[] parts = text.Split('.');
        if (parts.Length == 1)
        {
            if (TryDeclaration(unit.Name + "." + text, result)) return result;
            if (model.ShortNames.TryGetValue(text, out var fulls))
            {
                foreach (string full in fulls) TryDeclaration(full, result);
            }
            return result;
        }
        if (parts.Length == 2)
        {
            if (model.Units.ContainsKey(parts[0]) && TryDeclaration(text, result)) return result;
            // Enum.Member: this unit's enum first, then any unit's
            if (model.Enums.TryGetValue(unit.Name + "." + parts[0], out var local) && local.Values.TryGetValue(parts[1], out long lv))
            {
                ValueFrom?.Invoke((local, parts[1]));
                result.Add(lv);
                return result;
            }
            if (model.ShortNames.TryGetValue(parts[0], out var fulls))
            {
                foreach (string full in fulls)
                {
                    if (model.Enums.TryGetValue(full, out var e) && e.Values.TryGetValue(parts[1], out long v)) { result.Add(v); ValueFrom?.Invoke((e, parts[1])); }
                }
            }
            return result;
        }
        if (parts.Length == 3 && model.Enums.TryGetValue(parts[0] + "." + parts[1], out var qualified)
            && qualified.Values.TryGetValue(parts[2], out long qv))
        {
            ValueFrom?.Invoke((qualified, parts[2]));
            result.Add(qv);
        }
        return result;
    }

    private bool TryDeclaration(string fullName, List<object> result)
    {
        if (model.Constants.TryGetValue(fullName, out var c)) { result.Add(c); return true; }
        if (model.Methods.TryGetValue(fullName, out var m)) { result.Add(m); return true; }
        return false;
    }
}
