using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>One line of the profile: a method (or a copy of one inlined into another), its calls and its cycles.</summary>
public sealed record ProfileRow(string Method, long Calls, long Cycles, double Percent);

/// <summary>
/// Counts emulated CPU cycles per method, for Debug → Profile. Each instruction's cycles go to
/// the innermost method span holding its address (a method's code copied into a caller by the
/// optimiser counts as that copy); code outside every build goes to "(other code)". A JSR or a
/// JMP (a tail call) to a method's first address counts as a call. The address table is made
/// once, so counting costs two array lookups an instruction. Not thread-safe: the emulator
/// counts and readers take <see cref="Rows"/> under the same lock. UI-free.
/// </summary>
public sealed class Profiler
{
    /// <summary>The name for cycles spent outside every method the builds know.</summary>
    public const string OtherCode = "(other code)";

    private readonly short[] owner = new short[0x10000];
    private readonly short[] entry = new short[0x10000];
    private readonly List<string> names = new();
    private long[] cycles;
    private long[] calls;
    private long otherCycles;

    /// <summary>A profiler for the methods of some builds (the program, and the BIOS if built from source).</summary>
    public Profiler(IEnumerable<AssemblyResult?> builds)
    {
        builds = builds.ToList();
        Array.Fill(owner, (short)-1);
        Array.Fill(entry, (short)-1);
        var index = new Dictionary<string, short>(StringComparer.Ordinal);
        short Index(string name)
        {
            if (!index.TryGetValue(name, out short i))
            {
                i = (short)names.Count;
                names.Add(name);
                index[name] = i;
            }
            return i;
        }
        var spans = builds.Where(b => b != null).SelectMany(b => b!.Methods)
            .OrderByDescending(m => m.Size).ThenBy(m => m.IsInlined ? 1 : 0);   // inner spans written last
        foreach (var span in spans)
        {
            short i = Index(span.IsInlined ? $"{span.Name} (inlined in {span.InlinedInto})" : span.Name);
            int end = Math.Min(0x10000, span.Address + span.Size);
            for (int a = Math.Max(0, span.Address); a < end; a++) owner[a] = i;
            if (!span.IsInlined && span.Address is >= 0 and < 0x10000) entry[span.Address] = i;
        }
        // the BIOS's read loop, copied into RAM at reset (CompactFlash.fastLoop): a row of its own
        foreach (var build in builds)
        {
            if (build == null || !build.Constants.TryGetValue(RamLoop, out long start)
                || !build.Constants.TryGetValue(RamLoop + "Size", out long size)) continue;
            short i = Index(RamLoop + " (in RAM)");
            for (long a = start; a < start + size && a < 0x10000; a++) owner[a] = i;
            if (start is >= 0 and < 0x10000) entry[start] = i;
        }
        cycles = new long[names.Count];
        calls = new long[names.Count];
    }

    // the BIOS's name for its loop in RAM, and with "Size" its length
    private const string RamLoop = "CompactFlash.fastLoop";

    /// <summary>All the cycles counted since the start or the last reset.</summary>
    public long TotalCycles { get; private set; }

    /// <summary>Counts an instruction's cycles against the method holding its address.</summary>
    public void Record(ushort pc, int instructionCycles)
    {
        TotalCycles += instructionCycles;
        int i = owner[pc];
        if (i >= 0) cycles[i] += instructionCycles;
        else otherCycles += instructionCycles;
    }

    /// <summary>A JSR or JMP to an address: a call when it is a method's first instruction.</summary>
    public void RecordJump(ushort target)
    {
        int i = entry[target];
        if (i >= 0) calls[i]++;
    }

    /// <summary>Starts counting again from zero.</summary>
    public void Reset()
    {
        Array.Clear(cycles);
        Array.Clear(calls);
        otherCycles = 0;
        TotalCycles = 0;
    }

    /// <summary>The methods that used cycles, most cycles first, with their share of the total.</summary>
    public List<ProfileRow> Rows()
    {
        double total = Math.Max(1, TotalCycles);
        var rows = new List<ProfileRow>();
        for (int i = 0; i < names.Count; i++)
            if (cycles[i] > 0 || calls[i] > 0) rows.Add(new ProfileRow(names[i], calls[i], cycles[i], cycles[i] * 100.0 / total));
        if (otherCycles > 0) rows.Add(new ProfileRow(OtherCode, 0, otherCycles, otherCycles * 100.0 / total));
        rows.Sort((a, b) => b.Cycles.CompareTo(a.Cycles));
        return rows;
    }

    /// <summary>The profile as tab-separated text, for the clipboard (pastes into a spreadsheet).</summary>
    public static string ToText(IEnumerable<ProfileRow> rows) =>
        "Method\tCalls\tCycles\t%" + Environment.NewLine +
        string.Join(Environment.NewLine, rows.Select(r => $"{r.Method}\t{r.Calls}\t{r.Cycles}\t{r.Percent:0.00}"));
}
