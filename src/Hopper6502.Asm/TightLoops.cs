namespace Hopper6502.Asm;

/// <summary>
/// The loops of a packed program, and how long one round of each takes, as far as the code tells: a loop inside goes round ten times, every way
/// is gone, an instruction takes 3.5 cycles, and a method what its code does. It keeps the calls that <see cref="SharedRuns"/> makes out of the
/// short loops, where a program's time goes.
/// </summary>
internal sealed class TightLoops
{
    private const double Instruction = 3.5, BiosCall = 200, Rounds = 10;

    /// <summary>What a call and its return add, and the shortest round they may be added to: they are 3% of it at most.</summary>
    private const double Call = 12, Shortest = 400;

    /// <summary>What an interpreter's loop does beside the method it calls: some twenty instructions.</summary>
    private const double Fetch = 20 * Instruction;

    /// <summary>Loops in loops count so many deep.</summary>
    private const int Deepest = 3;

    private readonly ProgramFlow flow;
    private readonly int[] depth;
    private readonly List<(List<int> Code, int Depth)> loops = new();

    /// <summary>The round of the shortest loop that runs an instruction, for those in a loop.</summary>
    private readonly Dictionary<Node, double> rounds = new(ReferenceEqualityComparer.Instance);

    /// <param name="flow">The program.</param>
    /// <param name="entries">Where each method starts.</param>
    /// <param name="served">The methods that code which is not packed calls: an interpreter's loop, it may be.</param>
    public TightLoops(ProgramFlow flow, IEnumerable<int> entries, HashSet<int> served)
    {
        this.flow = flow;
        int count = flow.Code.Count;
        depth = new int[count];
        Find(Enumerable.Range(0, count).ToList(), (_, _) => true, 0);

        // the code of each method, up to where it returns, and what it calls
        var number = new Dictionary<int, int>();
        foreach (int e in entries) number.TryAdd(e, number.Count);
        var starts = number.Keys.ToArray();
        var code = starts.Select(Reached).ToArray();
        int Called(int i) => number.GetValueOrDefault(flow.CallAt(i), -1);
        var calls = code.Select(c => c.Where(i => Called(i) >= 0).ToList()).ToArray();
        var rings = Groups(Enumerable.Range(0, starts.Length), m => calls[m].Select(Called));

        // what a method takes: those it calls come first (one that calls itself is counted once)
        var takes = new double[starts.Length];
        double Takes(int i, int deep) =>
            (flow.Code[i] is LabelNode ? 0 : flow.IsBiosCall(i) ? BiosCall : Called(i) is >= 0 and int m ? Call + takes[m] : Instruction) * Math.Pow(Rounds, depth[i] - deep);
        foreach (var ring in rings) foreach (int m in ring) takes[m] = code[m].Sum(i => Takes(i, 0));

        var own = new double[count];
        Array.Fill(own, double.PositiveInfinity);
        foreach (var (those, deep) in loops)
        {
            double round = those.Sum(i => Takes(i, deep));
            foreach (int i in those) own[i] = Math.Min(own[i], round);
        }
        // the loop that a method is called in counts for its code, by way of others too: the callers come first
        var around = starts.Select((s, m) => served.Contains(s) ? takes[m] + Fetch : double.PositiveInfinity).ToArray();
        foreach (var ring in rings.AsEnumerable().Reverse())
        {
            double shortest = ring.Min(m => around[m]);
            foreach (int m in ring) around[m] = shortest;
            foreach (int m in ring) foreach (int i in calls[m]) around[Called(i)] = Math.Min(around[Called(i)], Math.Min(own[i], shortest));
        }
        for (int m = 0; m < starts.Length; m++) foreach (int i in code[m]) own[i] = Math.Min(own[i], around[m]);
        for (int i = 0; i < count; i++) if (own[i] < double.PositiveInfinity) rounds[flow.Code[i]] = own[i];
    }

    /// <summary>Whether a call may be made where an instruction is.</summary>
    public bool Room(Node n) => !(rounds.GetValueOrDefault(n, Shortest) < Shortest);

    /// <summary>An instruction now stands for others, or does their work too.</summary>
    public void Serves(Node n, IEnumerable<Node> others)
    {
        foreach (var o in others) if (rounds.TryGetValue(o, out double round)) rounds[n] = Math.Min(rounds.GetValueOrDefault(n, round), round);
    }

    /// <summary>What is reached from the start of a method without a return.</summary>
    private List<int> Reached(int start)
    {
        var all = new List<int> { start };
        var seen = new HashSet<int> { start };
        for (int k = 0; k < all.Count; k++) foreach (int to in flow.Next(all[k])) if (seen.Add(to)) all.Add(to);
        return all;
    }

    /// <summary>Notes the loops among some instructions, and those inside them: what still goes round when the way back to the start of the outer one is left out.</summary>
    private void Find(List<int> among, Func<int, int, bool> goes, int deep)
    {
        var here = among.ToHashSet();
        foreach (var loop in Groups(among, i => flow.Next(i).Where(to => here.Contains(to) && goes(i, to))))
        {
            if (loop.Count == 1) continue;
            foreach (int i in loop) depth[i] = deep + 1;
            loops.Add((loop, deep + 1));
            int first = loop.Min();
            if (deep + 1 < Deepest) Find(loop, (i, to) => to != first && goes(i, to), deep + 1);
        }
    }

    /// <summary>The groups whose members can all be reached from each other (Tarjan's way): one comes after those it leads to.</summary>
    private static List<List<int>> Groups(IEnumerable<int> among, Func<int, IEnumerable<int>> next)
    {
        var groups = new List<List<int>>();
        var index = new Dictionary<int, int>();
        var low = new Dictionary<int, int>();
        var open = new Stack<int>();
        var isOpen = new HashSet<int>();
        var work = new Stack<(int At, IEnumerator<int> Next)>();
        void Enter(int i)
        {
            index[i] = low[i] = index.Count;
            open.Push(i);
            isOpen.Add(i);
            work.Push((i, next(i).GetEnumerator()));
        }
        foreach (int root in among)
        {
            if (index.ContainsKey(root)) continue;
            Enter(root);
            while (work.Count > 0)
            {
                var (at, to) = work.Peek();
                if (to.MoveNext())
                {
                    if (!index.ContainsKey(to.Current)) Enter(to.Current);
                    else if (isOpen.Contains(to.Current)) low[at] = Math.Min(low[at], index[to.Current]);
                    continue;
                }
                work.Pop();
                if (work.Count > 0) low[work.Peek().At] = Math.Min(low[work.Peek().At], low[at]);
                if (low[at] != index[at]) continue;
                var group = new List<int>();
                int member;
                do
                {
                    member = open.Pop();
                    isOpen.Remove(member);
                    group.Add(member);
                }
                while (member != at);
                groups.Add(group);
            }
        }
        return groups;
    }
}
