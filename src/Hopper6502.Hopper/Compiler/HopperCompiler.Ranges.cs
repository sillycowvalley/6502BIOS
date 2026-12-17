using System.Collections;
using System.Runtime.CompilerServices;

namespace Hopper6502.Hopper.Compiler;

// Bounds that need no test: a for loop's index the compiler proves inside a fixed-size array, so the
// typed byte forms ASETGLIB and AGETGLBJZB can run without their bounds test (ASETGLIBU, AGETGLBJZBU).
// The rule (and nothing wider):
// - the loop is for (i = lo; i <= hi; i++) or (i < hi), lo and hi constants, lo >= 0, i a plain local
//   (int, uint or byte) that the body never assigns, steps or passes by ref;
// - the array is a global T[N] with N past the largest index, declared without an initialiser and
//   never assigned whole, nor passed by ref, anywhere in the program (a T[] of another length could
//   be stored in it). Names are matched without regard to unit: a match anywhere keeps the test.
public sealed partial class HopperCompiler
{
    // the for loops' indices proved in range while their bodies compile: the local, its largest value
    private readonly List<(Variable Index, long Largest)> provenIndices = new();

    // the names something in the program assigns whole or passes by ref (computed once)
    private HashSet<string>? wholeAssigned;

    /// <summary>The for loop's index and its largest value, when the loop meets the rule; else null.</summary>
    private (Variable Index, long Largest)? ProvenIndex(ForStmt f)
    {
        string? name;
        Expr? start;
        switch (f.Init)
        {
            case AssignStmt { Target: NameExpr n, Op: "=", Value: var v }: name = n.Name; start = v; break;
            case LocalStmt { Init: { } v } l: name = l.Name; start = v; break;
            default: return null;
        }
        if (f.Condition is not BinaryExpr { Op: "<=" or "<", Left: NameExpr left, Right: var bound } test || left.Name != name) return null;
        if (f.Step is not IncDecStmt { Target: NameExpr stepped, Increment: true } || stepped.Name != name) return null;
        if (FindVariable(name) is not { IsRef: false } index || index.Type.Kind is not (TypeKind.Int or TypeKind.UInt or TypeKind.Byte)) return null;
        if (Fold(start) is not { Type.IsNumeric: true, Value: >= 0 } || Fold(bound) is not { Type.IsNumeric: true } last) return null;
        if (Changes(f.Body, name)) return null;
        return (index, test.Op == "<=" ? last.Value : last.Value - 1);
    }

    /// <summary>Whether the local <paramref name="index"/> is a for loop's index proved no larger than <paramref name="largest"/>.</summary>
    private bool ProvenAtMost(Variable index, long largest) =>
        provenIndices.Any(p => ReferenceEquals(p.Index, index) && p.Largest <= largest);

    /// <summary>Whether an element of the global array at the local index needs no bounds test.</summary>
    private bool InRange(Named array, Variable index)
    {
        if (array is not GlobalNamed { Global: var g } || g.Type.Size <= 0 || g.Decl.Init != null) return false;
        wholeAssigned ??= WholeAssignedNames();
        return !wholeAssigned.Contains(g.Decl.Name) && ProvenAtMost(index, g.Type.Size - 1);
    }

    /// <summary>The names the program assigns whole (an assignment's target) or passes by ref, in every unit.</summary>
    private HashSet<string> WholeAssignedNames()
    {
        var names = new HashSet<string>(StringComparer.Ordinal);
        foreach (var unit in units)
            foreach (var node in Nodes(unit.File))
                switch (node)
                {
                    case AssignStmt { Target: var t }: AddName(t); break;
                    case Argument { IsRef: true, Value: var v }: AddName(v); break;
                }
        return names;

        void AddName(Expr target)
        {
            if (target is NameExpr n) names.Add(n.Name);
            else if (target is MemberExpr m) names.Add(m.Name);
        }
    }

    /// <summary>Whether the statement assigns, steps or passes by ref the local <paramref name="name"/>.</summary>
    private static bool Changes(Stmt body, string name) => Nodes(body).Any(node => node switch
    {
        AssignStmt { Target: NameExpr n } => n.Name == name,
        IncDecStmt { Target: NameExpr n } => n.Name == name,
        Argument { IsRef: true, Value: NameExpr n } => n.Name == name,
        LocalStmt l => l.Name == name,
        ForeachStmt f => f.Name == name,
        _ => false,
    });

    /// <summary>A syntax node and everything under it: statements, expressions, arguments, cases.</summary>
    private static IEnumerable<object> Nodes(object node)
    {
        var stack = new Stack<object>();
        stack.Push(node);
        while (stack.Count > 0)
        {
            var n = stack.Pop();
            yield return n;
            if (n is string) continue;
            if (n is ITuple tuple)
            {
                for (int i = 0; i < tuple.Length; i++) if (tuple[i] is { } item) stack.Push(item);
                continue;
            }
            if (n is IEnumerable items)
            {
                foreach (var item in items) if (item != null) stack.Push(item);
                continue;
            }
            foreach (var p in n.GetType().GetProperties())
            {
                if (p.GetIndexParameters().Length > 0 || p.Name == "EqualityContract") continue;
                var t = p.PropertyType;
                if (t.IsPrimitive || t == typeof(string) || t.IsEnum || t == typeof(SourcePlace)) continue;
                if (p.GetValue(n) is { } value) stack.Push(value);
            }
        }
    }
}
