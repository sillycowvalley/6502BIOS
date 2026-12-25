namespace Hopper6502.Asm;

/// <summary>Code that ends with a jump or a return, so that anything may follow it. Labels are where they stand.</summary>
internal sealed class Chunk
{
    public required List<Node> Nodes { get; init; }
}

/// <summary>
/// Looks for the order of a program's chunks that gives the smallest code (see <see cref="Packer"/>). The size
/// of an order depends on which chunks run on into the next, which needs no jump, and on what each branch and
/// jump reaches. There are too many orders to try, so it starts from the program's own and keeps moving a few
/// chunks at a time, taking every order that is no larger. The moves are random but always the same ones, so a
/// program always builds to the same bytes.
/// </summary>
internal sealed class ChunkLayout
{
    // The chunks as numbers. A link is a branch, or the jump at a chunk's end; links are numbered through all
    // the chunks, and so are places, which are where one or more labels stand. Place 0 is any RTS.
    private readonly List<Chunk> chunks;
    private readonly int[] firstLink;           // chunk -> its first link's number; the next chunk's is past its last
    private readonly int[] tail;                // chunk -> the bytes after its last link
    private readonly int[] endJump;             // chunk -> the place its last jump goes to, or -1
    private readonly int[] endBranch;           // chunk -> the place the branch just before that jump goes to, or -1
    private readonly int[] second;              // chunk -> the place after its first instruction, if a jump there can skip that; or -1
    private readonly bool[] ownJump;            // chunk -> that place is its own jump, which then serves both
    private readonly int[] skipped;             // the chunks that have one that others jump to
    private readonly bool[] isReturn;           // chunk -> it ends with RTS
    private readonly int[] jumpCost;            // chunk -> what its last jump costs in time, or 0

    private readonly bool[] isJump;             // link -> it is a jump, not a branch
    private readonly int[] chunkOf;             // link -> its chunk
    private readonly int[] goal;                // link -> the place it goes to
    private readonly int[] gap;                 // link -> the bytes between the link before it in its chunk and it
    private readonly int[] shortSize;           // link -> its size when it reaches
    private readonly FlagValues[] known;        // link -> the flags where it goes
    private readonly FlagValues[] always;       // link -> the flag that makes a jump a branch, or none for a BRA
    private readonly int[][] linksTo;           // place -> the links that go there

    private readonly int[] startOf;             // place -> the chunk it is the start of, or -1
    private readonly int[] placeChunk;          // place -> the chunk it is in
    private readonly int[] firstMark;           // chunk -> its first mark's number: the marks are the places in chunk order,
    private readonly int[] markPlace;           // each with its place,
    private readonly int[] markLink;            // the link it comes before
    private readonly int[] markOffset;          // and the bytes from the link before that

    // One order's code, worked out by Size.
    private readonly int[] placeAddress;
    private readonly int[] linkAddress;
    private readonly int[] returnAddress;       // where the RTSs that end chunks are, in the order of their addresses
    private int returnCount;
    private readonly int[] linkSize;
    private readonly int[] goalNow;             // link -> goal, or for a branch turned round the jump's after it
    private readonly FlagValues[] knownNow;     // link -> known, and the same
    private readonly FlagValues[] alwaysNow;    // link -> always, and the same
    private readonly bool[] gone;               // link -> a jump to what follows it
    private readonly bool[] isLong;             // link -> it does not reach: a JMP, or a branch over a JMP
    private readonly bool[] settled;            // link -> its size will not change
    private readonly int[] openLinks;           // the links whose size may still change

    // What each order starts from.
    private readonly bool[] alwaysLong;         // link -> a jump that is a JMP wherever it goes
    private readonly bool[] alwaysSettled;      // link -> that, or it reaches a place in its own chunk however long the links between are
    private readonly int[] mayGrow;             // the links that are neither

    /// <param name="chunks">The program; its first chunk stays first, because it starts there.</param>
    /// <param name="anyReturn">The label that stands for any RTS (it is in no chunk).</param>
    /// <param name="canSkip">Whether BIT may take the place of a jump over this instruction to this label.</param>
    /// <param name="bra">Whether there is a BRA: if not, a jump is a branch that is always taken, or a JMP.</param>
    /// <param name="cost">How much a jump that stays is worth avoiding, where that costs no bytes.</param>
    public ChunkLayout(List<Chunk> chunks, int anyReturn, Func<Node, int, bool> canSkip, bool bra, Func<Node, int> cost)
    {
        jumpCost = chunks.Select(c => c.Nodes[^1] is JumpNode j ? cost(j) : 0).ToArray();
        this.chunks = chunks;
        int n = chunks.Count;
        var number = new Dictionary<int, int> { [anyReturn] = 0 };
        int places = 1;
        foreach (var c in chunks)
        {
            int at = -1;
            foreach (var node in c.Nodes)
            {
                if (node is not LabelNode l) { at = -1; continue; }
                if (at < 0) at = places++;
                number[l.Id] = at;
            }
        }
        firstLink = new int[n + 1];
        firstMark = new int[n + 1];
        tail = new int[n];
        endJump = Enumerable.Repeat(-1, n).ToArray();
        endBranch = Enumerable.Repeat(-1, n).ToArray();
        second = Enumerable.Repeat(-1, n).ToArray();
        ownJump = new bool[n];
        startOf = Enumerable.Repeat(-1, places).ToArray();
        placeChunk = new int[places];
        var links = new List<(bool Jump, int Chunk, int Goal, int Gap, int Size, FlagValues Known, FlagValues Always)>();
        var marks = new List<(int Place, int Link, int Offset)>();
        for (int c = 0; c < n; c++)
        {
            firstLink[c] = links.Count;
            firstMark[c] = marks.Count;
            int since = 0;
            Node? before = null;
            foreach (var node in chunks[c].Nodes)
            {
                switch (node)
                {
                    case LabelNode l:
                        int place = number[l.Id];
                        if (before is LabelNode) break;
                        marks.Add((place, links.Count, since));
                        placeChunk[place] = c;
                        if (before == null) startOf[place] = c;
                        break;
                    case JumpNode j:
                        endJump[c] = number[j.Target];
                        if (before is BranchNode last) endBranch[c] = number[last.Target];
                        links.Add((true, c, endJump[c], since, bra || j.Always != FlagValues.None ? 2 : 3, j.Known, j.Always));
                        since = 0;
                        break;
                    case BranchNode b:
                        links.Add((false, c, number[b.Target], since, b.ShortSize, b.Known, FlagValues.None));
                        since = 0;
                        break;
                    default:
                        since += node.Size;
                        break;
                }
                before = node;
            }
            tail[c] = since;
            var code = chunks[c].Nodes;
            int one = code.FindIndex(x => x is not LabelNode);
            int? then = one + 1 < code.Count ? code[one + 1] switch { LabelNode l => l.Id, JumpNode j => j.Target, _ => null } : null;
            if (then == null || !canSkip(code[one], then.Value)) continue;
            second[c] = number[then.Value];
            ownJump[c] = !bra && code[one + 1] is JumpNode;
        }
        int count = links.Count;
        firstLink[n] = count;
        firstMark[n] = marks.Count;
        skipped = Enumerable.Range(0, n).Where(c => second[c] > 0 && endJump.Where((to, k) => k != c && to == second[c]).Any()).ToArray();
        isReturn = chunks.Select(c => c.Nodes[^1] is ReturnNode { Mnemonic: "RTS" }).ToArray();
        isJump = links.Select(x => x.Jump).ToArray();
        chunkOf = links.Select(x => x.Chunk).ToArray();
        goal = links.Select(x => x.Goal).ToArray();
        gap = links.Select(x => x.Gap).ToArray();
        shortSize = links.Select(x => x.Size).ToArray();
        known = links.Select(x => x.Known).ToArray();
        always = links.Select(x => x.Always).ToArray();
        markPlace = marks.Select(x => x.Place).ToArray();
        markLink = marks.Select(x => x.Link).ToArray();
        markOffset = marks.Select(x => x.Offset).ToArray();
        linksTo = Enumerable.Range(0, places).Select(p => Enumerable.Range(0, count).Where(g => goal[g] == p).ToArray()).ToArray();
        placeAddress = new int[places];
        returnAddress = new int[n];
        linkAddress = new int[count];
        linkSize = new int[count];
        goalNow = new int[count];
        knownNow = new FlagValues[count];
        alwaysNow = new FlagValues[count];
        gone = new bool[count];
        isLong = new bool[count];
        settled = new bool[count];
        openLinks = new int[count];
        alwaysLong = Enumerable.Range(0, count).Select(g => isJump[g] && shortSize[g] == 3).ToArray();
        alwaysSettled = Enumerable.Range(0, count).Select(g => alwaysLong[g] || (!isJump[g] && StaysInReach(g))).ToArray();
        mayGrow = Enumerable.Range(0, count).Where(g => !alwaysSettled[g]).ToArray();
    }

    /// <summary>True for a branch to its own chunk that reaches even if every link of the chunk is as long as it gets.</summary>
    private bool StaysInReach(int g)
    {
        int c = chunkOf[g];
        if (goal[g] == 0 || placeChunk[goal[g]] != c || g == firstLink[c + 1] - 2 && endJump[c] >= 0) return false;     // (a branch that a jump follows may be turned round)
        int bytes = tail[c];
        for (int h = firstLink[c]; h < firstLink[c + 1]; h++) bytes += gap[h] + shortSize[h] + 3;
        return bytes <= 127;
    }

    /// <summary>How one chunk may run on into the next.</summary>
    private enum Join
    {
        None,
        Jump,           // the jump at its end goes to the next: it is not needed
        Branch,         // the branch before that jump does: the branch is turned round and takes the jump's place
        Skip,           // the jump goes past the next's first instruction: the opcode of BIT, which takes that as its operand
    }

    private Join JoinOf(int chunk, int next)
    {
        if (next < 0 || endJump[chunk] < 0) return Join.None;
        if (startOf[endJump[chunk]] == next) return Join.Jump;
        if (second[next] == endJump[chunk]) return Join.Skip;
        return endBranch[chunk] >= 0 && startOf[endBranch[chunk]] == next ? Join.Branch : Join.None;
    }

    /// <summary>
    /// The size of the code with its chunks in this order, or, as soon as it is known to be over
    /// <paramref name="limit"/>, a size over that.
    /// </summary>
    private int Size(int[] order, int limit)
    {
        Array.Clear(gone);
        alwaysLong.CopyTo(isLong, 0);
        alwaysSettled.CopyTo(settled, 0);
        shortSize.CopyTo(linkSize, 0);
        goal.CopyTo(goalNow, 0);
        known.CopyTo(knownNow, 0);
        always.CopyTo(alwaysNow, 0);
        for (int k = 0; k + 1 < order.Length; k++)
        {
            int c = order[k];
            var join = JoinOf(c, order[k + 1]);
            if (join == Join.None) continue;
            int jump = firstLink[c + 1] - 1;
            gone[jump] = settled[jump] = true;
            linkSize[jump] = join == Join.Skip ? 1 : 0;
            if (join == Join.Branch) (goalNow[jump - 1], knownNow[jump - 1]) = (endJump[c], known[jump]);
            if (join == Join.Skip && ownJump[order[k + 1]])
            {
                // the next one's jump serves both: it is the branch on a flag that both know, or a JMP
                int shared = firstLink[order[k + 1] + 1] - 1;
                knownNow[shared] &= knownNow[jump] & JumpNode.Carry;
                alwaysNow[shared] = JumpNode.OneOf(knownNow[shared]);
                if (alwaysNow[shared] != FlagValues.None) continue;
                isLong[shared] = settled[shared] = true;
                linkSize[shared] = 3;
            }
        }
        int open = 0;
        foreach (int g in mayGrow) if (!settled[g]) openLinks[open++] = g;
        while (true)
        {
            int address = 0;
            returnCount = 0;
            foreach (int c in order)
            {
                int m = firstMark[c], marksEnd = firstMark[c + 1];
                for (int g = firstLink[c]; g < firstLink[c + 1]; g++)
                {
                    for (; m < marksEnd && markLink[m] == g; m++) placeAddress[markPlace[m]] = address + markOffset[m];
                    address += gap[g];
                    linkAddress[g] = address;
                    address += linkSize[g];
                }
                for (; m < marksEnd; m++) placeAddress[markPlace[m]] = address + markOffset[m];
                address += tail[c];
                if (isReturn[c]) returnAddress[returnCount++] = address - 1;
            }
            int size = address;
            int still = 0;
            for (int k = 0; k < open; k++)
            {
                int g = openLinks[k];
                openLinks[still++] = g;
                int from = linkAddress[g] + shortSize[g];
                int to = goalNow[g];
                if (to != 0 && Reaches(from, placeAddress[to])) continue;
                if (ReachesAnother(g, to, from)) continue;
                still--;
                isLong[g] = true;
                int more = isJump[g] || to == 0 ? 1 : 3;        // JMP for BRA; an RTS for the branch to go over; a JMP for it to
                linkSize[g] += more;
                size += more;
                if (size > limit) return size;
            }
            if (size == address) return size;
            open = still;
        }
    }

    private static bool Reaches(int from, int to) => to - from is >= -128 and <= 127;

    /// <summary>True if something in reach goes where link <paramref name="g"/> does: another link's jump, or for place 0 an RTS.</summary>
    private bool ReachesAnother(int g, int to, int from)
    {
        if (to == 0 && ReachesReturn(from)) return true;
        foreach (int h in linksTo[to])
        {
            if (h == g || gone[h] || goalNow[h] != to) continue;
            int at = linkAddress[h];
            if (!isJump[h])
            {
                if (!isLong[h]) continue;
                at += shortSize[h];
            }
            else if (!isLong[h] && ((isJump[g] && !Reaches(at + 2, placeAddress[to]))              // not round in circles
                || (alwaysNow[h] != FlagValues.None && (alwaysNow[h] & knownNow[g]) == 0))) continue;
            if (Reaches(from, at)) return true;
        }
        return false;
    }

    /// <summary>True if an RTS is in reach.</summary>
    private bool ReachesReturn(int from)
    {
        // the first that is not too far back
        int low = 0, high = returnCount;
        while (low < high)
        {
            int middle = (low + high) / 2;
            if (returnAddress[middle] < from - 128) low = middle + 1;
            else high = middle;
        }
        return low < returnCount && Reaches(from, returnAddress[low]);
    }

    /// <summary>The code in the best order that <paramref name="tries"/> moves find.</summary>
    public List<Node> Best(int tries)
    {
        var order = Start();
        var next = new int[order.Length];
        var position = new int[order.Length];
        var costly = new List<int>();           // the links that do not reach
        uint seed = 11;                         // any but 0
        int Random(int n)
        {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            return (int)(seed % (uint)n);
        }
        int At(int i) => i < order.Length ? order[i] : -1;
        int Joined(int i, int k) => JoinOf(order[i], At(k)) != Join.None ? 1 : 0;
        void Accepted()
        {
            for (int i = 0; i < order.Length; i++) position[order[i]] = i;
            costly.Clear();
            for (int g = 0; g < isLong.Length; g++) if (isLong[g]) costly.Add(g);
        }
        // the jumps that stay in code that must be fast
        int Cost(int[] o)
        {
            int cost = 0;
            for (int k = 0; k < o.Length; k++)
                if (jumpCost[o[k]] > 0 && JoinOf(o[k], k + 1 < o.Length ? o[k + 1] : -1) == Join.None) cost += jumpCost[o[k]];
            return cost;
        }
        int size = Size(order, int.MaxValue);
        int slow = 0;
        // the last quarter of the way, of two orders of one size the faster
        bool time = jumpCost.Any(c => c > 0);
        int all = time ? tries + tries / 3 : tries;
        Accepted();
        for (int t = 0; t < all && order.Length > 3; t++)
        {
            if (t == tries) slow = Cost(order);
            int from, end, to;                  // the chunks from .. end - 1 go before the one at to
            int kind = Random(7);
            if (kind < 2 && costly.Count > 0)
            {
                // something that does not reach goes near what it jumps to, or that near it, most
                // often with the chunks it is joined to
                int g = costly[Random(costly.Count)];
                int a = position[chunkOf[g]], b = position[placeChunk[goal[g]]];
                if (Random(2) == 0) (a, b) = (b, a);
                from = a;
                end = a + 1;
                if (Random(8) != 0)
                {
                    while (from > 0 && Joined(from - 1, from) == 1) from--;
                    while (end < order.Length && Joined(end - 1, end) == 1) end++;
                }
                to = b + Random(17) - 8;
                int step = Random(2) * 2 - 1;
                while (to > 0 && to < order.Length && Joined(to - 1, to) == 1) to += step;
            }
            else if (kind == 3 && skipped.Length > 0)
            {
                // something that jumps past the first instruction of another goes before that
                int over = skipped[Random(skipped.Length)];
                to = position[over];
                from = 1 + Random(order.Length - 1);
                while (from < order.Length && endJump[order[from]] != second[over]) from++;
                if (from == order.Length || order[from] == over) continue;
                end = from + 1;
                while (from > 1 && Random(2) == 0 && Joined(from - 1, from) == 1) from--;
            }
            else
            {
                from = 1 + Random(order.Length - 1);
                end = Math.Min(order.Length, from + 1 + (Random(3) == 0 ? Random(12) : Random(3)));
                if (kind == 2) to = 1 + Random(order.Length);
                else
                {
                    // before what the last of them jumps to
                    int last = order[end - 1];
                    if (endJump[last] < 0) continue;
                    int want = startOf[endBranch[last] >= 0 && Random(3) == 0 ? endBranch[last] : endJump[last]];
                    if (want < 0) continue;
                    to = position[want];
                }
            }
            if (from < 1 || to < 1 || to > order.Length || (to >= from && to <= end)) continue;
            int parted = Joined(from - 1, from) + Joined(end - 1, end) + Joined(to - 1, to);
            int joined = Joined(from - 1, end) + Joined(to - 1, from) + Joined(end - 1, to);
            if (joined < parted && Random(1000) != 0) continue;
            int length = end - from;
            if (to < from)
            {
                Array.Copy(order, 0, next, 0, to);
                Array.Copy(order, from, next, to, length);
                Array.Copy(order, to, next, to + length, from - to);
                Array.Copy(order, end, next, end, order.Length - end);
            }
            else
            {
                Array.Copy(order, 0, next, 0, from);
                Array.Copy(order, end, next, from, to - end);
                Array.Copy(order, from, next, to - length, length);
                Array.Copy(order, to, next, to, order.Length - to);
            }
            int s = Size(next, size);
            if (s > size) continue;
            if (t >= tries)
            {
                int cost = Cost(next);
                if (s == size && cost > slow) continue;
                slow = cost;
            }
            size = s;
            (order, next) = (next, order);
            Accepted();
        }
        var code = new List<Node>();
        for (int k = 0; k < order.Length; k++) AddCode(code, order[k], At(k + 1));
        return code;
    }

    /// <summary>The chunks as they came, but each followed by the one it jumps to if that has no place yet.</summary>
    private int[] Start()
    {
        var order = new List<int>();
        var placed = new bool[chunks.Count];
        for (int c = 0; c < chunks.Count; c++)
        {
            int k = c;
            while (k >= 0 && !placed[k])
            {
                placed[k] = true;
                order.Add(k);
                int next = endJump[k] < 0 ? -1 : startOf[endJump[k]];
                if ((next < 0 || placed[next]) && endBranch[k] >= 0) next = startOf[endBranch[k]];
                k = next;
            }
        }
        return order.ToArray();
    }

    /// <summary>Adds a chunk's code, joined to the chunk that comes after it.</summary>
    private void AddCode(List<Node> code, int chunk, int next)
    {
        var nodes = chunks[chunk].Nodes;
        var join = JoinOf(chunk, next);
        if (join == Join.None) { code.AddRange(nodes); return; }
        code.AddRange(nodes.SkipLast(1));
        var jump = (JumpNode)nodes[^1];
        if (join == Join.Skip)
        {
            var over = chunks[next].Nodes.First(n => n is not LabelNode);
            code.Add(new SkipNode { Source = jump.Source, Unit = jump.Unit, Inlined = jump.Inlined, Bytes = over.Size });
            if (ownJump[next])
            {
                var shared = (JumpNode)chunks[next].Nodes[^1];
                shared.Known &= jump.Known & JumpNode.Carry;
                shared.Always = JumpNode.OneOf(shared.Known);
            }
        }
        if (join == Join.Branch)
        {
            var branch = (BranchNode)nodes[^2];
            branch.Mnemonic = Opcodes.Invert(branch.Mnemonic);
            branch.Target = jump.Target;
            branch.Known = jump.Known;
        }
    }
}
