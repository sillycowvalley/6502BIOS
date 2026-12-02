namespace Hopper6502;

/// <summary>
/// A place in the editor: the file (its path, or "untitled:N" for an unsaved tab), the first line
/// shown and the caret's line and column (all from 1).
/// </summary>
public sealed record EditorPlace(string File, int TopLine, int Line, int Column);

/// <summary>
/// The places left, as the TTLSim Hopper editor <c>he</c> keeps them: leaving a place by Open,
/// New, a <c>uses</c> line or Go To Definition pushes it (the last 16 kept); Ctrl+Backspace goes
/// back to the last; Ctrl+Tab exchanges this place with it, so pressed twice it comes back, and
/// straight after Ctrl+Backspace it returns to where that left. UI-free.
/// </summary>
public sealed class PlaceStack
{
    /// <summary>How many places are kept.</summary>
    public const int Capacity = 16;

    private readonly List<EditorPlace> places = new();
    private EditorPlace? backFrom;

    /// <summary>How many places there are to go back to.</summary>
    public int Count => places.Count;

    /// <summary>The place left by a jump (Open, New, a uses line, Go To Definition).</summary>
    public void Push(EditorPlace left)
    {
        backFrom = null;
        if (places.Count > 0 && places[^1] == left) return;
        places.Add(left);
        if (places.Count > Capacity) places.RemoveAt(0);
    }

    /// <summary>Ctrl+Backspace: the place to go back to, or null; <paramref name="current"/> is remembered for Ctrl+Tab.</summary>
    public EditorPlace? Back(EditorPlace current)
    {
        if (places.Count == 0) return null;
        var target = places[^1];
        places.RemoveAt(places.Count - 1);
        backFrom = current;
        return target;
    }

    /// <summary>
    /// Ctrl+Tab: straight after Ctrl+Backspace, the place that left; otherwise the last place,
    /// which <paramref name="current"/> replaces, so pressed again it comes back. Null if none.
    /// </summary>
    public EditorPlace? Swap(EditorPlace current)
    {
        if (backFrom != null)
        {
            var target = backFrom;
            backFrom = null;
            places.Add(current);
            if (places.Count > Capacity) places.RemoveAt(0);
            return target;
        }
        if (places.Count == 0) return null;
        var last = places[^1];
        places[^1] = current;
        return last;
    }

    /// <summary>Forgets the places in a file (its tab was closed without a path to reopen it by).</summary>
    public void Forget(string file)
    {
        places.RemoveAll(p => p.File == file);
        if (backFrom?.File == file) backFrom = null;
    }
}
