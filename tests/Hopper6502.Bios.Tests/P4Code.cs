using System.Globalization;
using System.Text;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Makes a binary code file for prun (Applets/Pascal/Docs/P4.md) from P4's P-code: the
/// instructions as pint's loader makes them, 4 bytes each (op, p, q), and the constants at the
/// top of a store of <c>storeTop</c> bytes. Block 0 (256 bytes) is the header: "P4", the
/// instruction count, the constants' first address, their bytes and the store's size; the
/// instructions from block 1, 64 a block; then the constants, from the next block.
/// </summary>
public static class P4Code
{
    private static readonly string[] Instr =
    {
        "lod", "ldo", "str", "sro", "lda", "lao", "sto", "ldc", "...", "ind", "inc", "mst", "cup", "ent", "ret", "csp",
        "ixa", "equ", "neq", "geq", "grt", "leq", "les", "ujp", "fjp", "xjp", "chk", "eof", "adi", "adr", "sbi", "sbr",
        "sgs", "flt", "flo", "trc", "ngi", "ngr", "sqi", "sqr", "abi", "abr", "not", "and", "ior", "dif", "int", "uni",
        "inn", "mod", "odd", "mpi", "mpr", "dvi", "dvr", "mov", "lca", "dec", "stp", "ord", "chr", "ujc",
    };

    private static readonly string[] Sp =
    {
        "get", "put", "rst", "rln", "new", "wln", "wrs", "eln", "wri", "wrr", "wrc", "rdi", "rdr", "rdc",
        "sin", "cos", "exp", "log", "sqt", "atn", "sav",
    };

    private const int BeginCode = 3;

    private sealed class Ins { public int Op, P, Q; public bool Konst; }

    /// <summary>The code file for <paramref name="text"/> (P-code as pcom writes it).</summary>
    public static byte[] Assemble(string text, int storeTop)
    {
        var cop = new Dictionary<int, int> { [0] = 105, [1] = 65, [2] = 70, [3] = 75, [6] = 80, [9] = 85, [10] = 90, [26] = 95, [57] = 100 };
        var code = new Dictionary<int, Ins>();
        var labels = new Dictionary<int, int>();
        var refs = new List<(Ins Ins, int Label)>();
        var konst = new List<byte>();
        var sets = new List<(ulong Bits, int At)>();
        string[] lines = text.Replace("\r", "").Split('\n');
        int line = 0, pc = BeginCode;

        void Segment()
        {
            while (true)
            {
                if (line >= lines.Length) throw new InvalidDataException("P-code ends without q");
                string s = lines[line++];
                if (s.Length == 0) continue;
                switch (s[0])
                {
                    case 'i': break;
                    case 'q': return;
                    case 'l':
                    {
                        int eq = s.IndexOf('=');
                        int x = int.Parse(eq < 0 ? s[1..] : s[1..eq], CultureInfo.InvariantCulture);
                        int v = eq < 0 ? pc : int.Parse(s[(eq + 1)..], CultureInfo.InvariantCulture);
                        if (!labels.TryAdd(x, v)) throw new InvalidDataException($"label {x} twice");
                        break;
                    }
                    case ' ': code[pc++] = Assemble1(s); break;
                }
            }
        }

        Ins Assemble1(string s)
        {
            string name = s.Substring(1, 3);
            char ch = s.Length > 4 ? s[4] : ' ';
            string rest = s.Length > 5 ? s[5..] : "";
            var ins = new Ins { Op = Array.IndexOf(Instr, name) };
            if (ins.Op < 0) throw new InvalidDataException("illegal instruction: " + s);
            var nums = new Queue<int>(rest.Split(new[] { ' ', 'l' }, StringSplitOptions.RemoveEmptyEntries)
                .Where(w => int.TryParse(w, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out _))
                .Select(w => int.Parse(w, CultureInfo.InvariantCulture)));
            void Type()
            {
                int i = "arsbc".IndexOf(ch);
                if (i >= 0) ins.Op = cop[ins.Op] + i;
            }
            void Label() => refs.Add((ins, nums.Dequeue()));
            int Rel(char c) => c switch { 'i' => 1, 'r' => 2, 'b' => 3, 's' => 4, 'c' => 6, 'm' => 5, _ => 0 };
            switch (ins.Op)
            {
                case >= 17 and <= 22:
                    ins.P = Rel(ch);
                    if (ch == 'm') ins.Q = nums.Dequeue();
                    break;
                case 0: case 2: Type(); ins.P = nums.Dequeue(); ins.Q = nums.Dequeue(); break;
                case 4: ins.P = nums.Dequeue(); ins.Q = nums.Dequeue(); break;
                case 12: case 13: ins.P = nums.Dequeue(); Label(); break;
                case 11: ins.P = nums.Dequeue(); break;
                case 14: ins.P = "pircba".IndexOf(ch); break;
                case 5: case 16: case 55: ins.Q = nums.Dequeue(); break;
                case 1: case 3: case 9: case 10: case 57: Type(); ins.Q = nums.Dequeue(); break;
                case 23: case 24: case 25: Label(); break;
                case 15: ins.Q = Array.IndexOf(Sp, s.TrimEnd()[^3..]); break;
                case 7:
                    switch (ch)
                    {
                        case 'i': ins.P = 1; ins.Q = nums.Dequeue(); break;
                        case 'b': ins.P = 3; ins.Q = nums.Dequeue(); break;
                        case 'n': break;
                        case 'c': ins.P = 6; ins.Q = rest[rest.IndexOf('\'') + 1]; break;
                        case 'r':
                            ins.Op = 8; ins.P = 2; ins.Konst = true; ins.Q = konst.Count;
                            konst.AddRange(BitConverter.GetBytes(float.Parse(rest.Trim(), CultureInfo.InvariantCulture)));
                            break;
                        case '(':
                        {
                            ins.Op = 8; ins.P = 4; ins.Konst = true;
                            ulong bits = 0;
                            foreach (string w in rest.TrimEnd().TrimEnd(')').Split(' ', StringSplitOptions.RemoveEmptyEntries))
                                bits |= 1UL << int.Parse(w, CultureInfo.InvariantCulture);
                            int at = sets.FindIndex(t => t.Bits == bits);
                            if (at >= 0) ins.Q = sets[at].At;
                            else
                            {
                                ins.Q = konst.Count;
                                sets.Add((bits, ins.Q));
                                for (int k = 0; k < 6; k++) konst.Add((byte)(bits >> (8 * k)));
                            }
                            break;
                        }
                    }
                    break;
                case 26:
                {
                    Type();
                    int lb = nums.Dequeue(), ub = nums.Dequeue();
                    if (ins.Op == 95) ins.Q = lb;
                    else
                    {
                        ins.Konst = true; ins.Q = konst.Count;
                        konst.AddRange(BitConverter.GetBytes((short)lb));
                        konst.AddRange(BitConverter.GetBytes((short)ub));
                    }
                    break;
                }
                case 56:
                    ins.Konst = true; ins.Q = konst.Count;
                    konst.AddRange(Encoding.Latin1.GetBytes(rest[..^1]));   // the characters, less the closing quote
                    break;
                case 6: Type(); break;
                case 59: ins.P = Rel(ch); break;
            }
            if (ins.P < 0 || ins.P > 255) throw new InvalidDataException("p out of range: " + s);
            return ins;
        }

        Segment();
        pc = 0;
        Segment();
        foreach (var (ins, l) in refs) ins.Q = labels[l];
        int count = code.Keys.Max() + 1;
        int kbase = storeTop - konst.Count;
        var file = new List<byte>(new byte[256]);
        file[0] = (byte)'P'; file[1] = (byte)'4';
        void Word(int at, int v) { file[at] = (byte)v; file[at + 1] = (byte)(v >> 8); }
        Word(2, count); Word(4, kbase); Word(6, konst.Count); Word(8, storeTop);
        for (int i = 0; i < count; i++)
        {
            var ins = code.TryGetValue(i, out var c) ? c : new Ins();
            int q = ins.Konst ? ins.Q + kbase : ins.Q;
            file.Add((byte)ins.Op); file.Add((byte)ins.P); file.Add((byte)q); file.Add((byte)(q >> 8));
        }
        while (file.Count % 256 != 0) file.Add(0);
        file.AddRange(konst);
        return file.ToArray();
    }
}
