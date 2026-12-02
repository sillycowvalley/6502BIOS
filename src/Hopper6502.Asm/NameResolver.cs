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
            var inner = new NameResolver(model, c.Unit) { MethodUsed = MethodUsed, DataUsed = DataUsed, DataAddress = DataAddress };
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
        if (candidates.Count == 1) return candidates[0];
        // the same name in several units is fine if every one has the same value
        if (candidates.All(x => x is ConstInfo { IsData: false } || x is long))
        {
            var values = candidates.Select(x => x is long l ? l : Evaluate((ConstInfo)x)).Distinct().ToList();
            if (values.Count == 1) return candidates[0];
        }
        string where = string.Join(", ", candidates.Select(Describe));
        throw new AsmException(name, $"'{name.Text}' is ambiguous ({where}): qualify it with its unit");
    }

    /// <summary>Finds a method by name, or null.</summary>
    public MethodInfo? FindMethod(string text)
    {
        var methods = FindMethods(text);
        return methods.Count == 1 ? methods[0] : methods.FirstOrDefault(m => m.Unit == unit);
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
                result.Add(lv);
                return result;
            }
            if (model.ShortNames.TryGetValue(parts[0], out var fulls))
            {
                foreach (string full in fulls)
                {
                    if (model.Enums.TryGetValue(full, out var e) && e.Values.TryGetValue(parts[1], out long v)) result.Add(v);
                }
            }
            return result;
        }
        if (parts.Length == 3 && model.Enums.TryGetValue(parts[0] + "." + parts[1], out var qualified)
            && qualified.Values.TryGetValue(parts[2], out long qv))
        {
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
