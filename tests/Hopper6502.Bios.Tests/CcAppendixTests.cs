using System.Text;
using Hopper6502.Asm;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// CC.md's appendix: sieve.c and the whole program cc and asm make from it, disassembled. Made
/// here, never by hand: the test compiles sieve.c on the emulated board, as RegularBenchmarkTests
/// does for its figures, and fails if the appendix is not what cc writes now. It then rewrites
/// the appendix in CC.md, so the change only needs committing.
/// </summary>
public class CcAppendixTests
{
    public const string Heading = "## Appendix: sieve.c, compiled";

    [Fact]
    public void TheAppendixIsWhatCcWritesForSieve()
    {
        string sample = TestPaths.Repo(Path.Combine("Applets", "C", "Samples", "sieve.c"));
        var m = CcTests.Card(sample);
        string built = CcTests.Compile(m, "sieve");
        Assert.Contains("Wrote sieve.asm", built);
        byte[] program = m.Disk.Read("c/sieve");
        var result = AsmImageTests.BuildOnCard(m, "/c/sieve.asm");
        Assert.Equal(program, result.Image);

        string expected = Appendix(File.ReadAllText(sample), result);
        string docPath = TestPaths.Repo(Path.Combine("Applets", "C", "Docs", "CC.md"));
        string doc = File.ReadAllText(docPath).Replace("\r", "");
        int at = doc.IndexOf(Heading, StringComparison.Ordinal);
        string actual = at < 0 ? "" : doc[at..];
        if (actual == expected) return;
        File.WriteAllText(docPath, (at < 0 ? doc.TrimEnd('\n') + "\n\n" : doc[..at]) + expected);
        Assert.Fail("CC.md's appendix was not what cc writes for sieve.c now; it has been rewritten: commit CC.md.");
    }

    /// <summary>The appendix: the C source, then every byte of the program, routine by routine.</summary>
    internal static string Appendix(string cSource, AssemblyResult result)
    {
        var sb = new StringBuilder();
        sb.Append(Heading).Append("\n\n");
        sb.Append("`sieve.c` (`Applets/C/Samples/sieve.c`, the Speed table's sieve), and the whole program cc and asm\n");
        sb.Append($"make from it now: {result.Size} bytes at 0x{result.Origin:X4}-0x{result.End - 1:X4}, every routine (`cmain`, cc's own\n");
        sb.Append("`cbreak` and `Hopper`, and those of the runtime it uses) and its strings. Each row is an address,\n");
        sb.Append("its bytes and the instruction there, disassembled; after the `;`, the line of cc's output (`sieve.asm`)\n");
        sb.Append("or of the runtime's source it came from, where that line is not the instruction as it is. cc writes\n");
        sb.Append("no C line numbers into its output, so the code follows the C in order but is not marked by line.\n");
        sb.Append("`CcAppendixTests` makes this appendix: it fails, and rewrites it, when cc writes something else.\n\n");
        sb.Append("### The C source\n\n```c\n").Append(cSource.Replace("\r", "").TrimEnd('\n')).Append("\n```\n\n");
        sb.Append("### The program\n\n```\n");

        var covered = new bool[result.End - result.Origin];
        bool first = true;
        foreach (var method in result.Methods.Where(x => !x.IsInlined).OrderBy(x => x.Address))
        {
            if (!first) sb.Append('\n');
            first = false;
            sb.Append($"; {method.Name}()   {Path.GetFileName(method.Path)}   {method.Size} bytes\n");
            LineInfo? previous = null;
            foreach (var instruction in Disassembler.Decode(result.Memory, method.Address, method.Address + method.Size, result.Cpu))
            {
                for (int a = instruction.Address; a < instruction.Address + instruction.Length; a++) Cover(covered, result, a);
                var line = result.LineAt(instruction.Address);
                string source = "";
                if (line != null && (previous == null || line.Line != previous.Line || line.Path != previous.Path))
                {
                    source = result.Sources.TryGetValue(line.Path, out var lines) && line.Line >= 1 && line.Line <= lines.Length ? lines[line.Line - 1].Trim() : "";
                    if (Same(source, instruction.Text)) source = "";
                }
                previous = line;
                string bytes = string.Join(" ", Enumerable.Range(instruction.Address, instruction.Length).Select(a => result.Memory[a].ToString("X2")));
                string row = $"{instruction.Address:X4}  {bytes,-8}  {instruction.Text}";
                if (source.Length > 0) row = row.PadRight(36) + "; " + source;
                sb.Append(row.TrimEnd()).Append('\n');
            }
        }
        foreach (var data in result.Data.OrderBy(x => x.Address))
        {
            sb.Append($"\n; {data.Name}   {data.Size} bytes\n");
            for (int offset = 0; offset < data.Size; offset += 8)
            {
                int count = Math.Min(8, data.Size - offset);
                for (int a = data.Address + offset; a < data.Address + offset + count; a++) Cover(covered, result, a);
                string bytes = string.Join(" ", Enumerable.Range(data.Address + offset, count).Select(a => result.Memory[a].ToString("X2")));
                string text = new(Enumerable.Range(data.Address + offset, count).Select(a => result.Memory[a] is >= 0x20 and < 0x7F ? (char)result.Memory[a] : '.').ToArray());
                sb.Append($"{data.Address + offset:X4}  {bytes,-23}  {text}\n");
            }
        }
        sb.Append("```\n");
        int left = covered.Count(c => !c);
        Assert.True(left == 0, $"{left} bytes of the program are in no routine and no data");
        return sb.ToString();
    }

    private static void Cover(bool[] covered, AssemblyResult result, int address)
    {
        if (address >= result.Origin && address < result.End) covered[address - result.Origin] = true;
    }

    /// <summary>True if the source line says what the disassembly says (spaces and case aside).</summary>
    private static bool Same(string source, string instruction)
    {
        static string Key(string s) => new(s.Split("//")[0].Where(c => !char.IsWhiteSpace(c)).Select(char.ToUpperInvariant).ToArray());
        return Key(source) == Key(instruction);
    }
}
