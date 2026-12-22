using System.Text;

namespace Hopper6502.Asm;

/// <summary>Where the code for one source line is.</summary>
/// <param name="Address">Address of the first byte.</param>
/// <param name="Length">Number of bytes.</param>
/// <param name="Path">Source file.</param>
/// <param name="Line">1-based source line.</param>
public sealed record LineInfo(int Address, int Length, string Path, int Line);

/// <summary>A method's place in memory.</summary>
/// <param name="Name">Full name, <c>Unit.Method</c>.</param>
/// <param name="Address">Start address.</param>
/// <param name="Size">Size in bytes.</param>
/// <param name="Path">Source file.</param>
/// <param name="Line">Line of the method name.</param>
/// <param name="InlinedInto">For code copied into another method by the optimiser (or an <c>inline</c>
/// method): the method it was copied into; null for a method's own code.</param>
/// <param name="CallPath">For a copy: the file of the call it replaced.</param>
/// <param name="CallLine">For a copy: the line of the call it replaced.</param>
public sealed record MethodSpan(string Name, int Address, int Size, string Path, int Line,
    string? InlinedInto = null, string? CallPath = null, int CallLine = 0)
{
    /// <summary>True for code copied into another method in place of a call.</summary>
    public bool IsInlined => InlinedInto != null;
}

/// <summary>A data constant's place in memory (a string, array or label table).</summary>
/// <param name="Name">Full name, <c>Unit.Const</c>.</param>
/// <param name="Address">Start address.</param>
/// <param name="Size">Size in bytes.</param>
/// <param name="Path">Source file.</param>
/// <param name="Line">Line of the declaration.</param>
public sealed record DataSpan(string Name, int Address, int Size, string Path, int Line);

/// <summary>The result of an assembly.</summary>
public sealed class AssemblyResult
{
    /// <summary>Errors and warnings.</summary>
    public List<AsmMessage> Messages { get; } = new();

    /// <summary>True if there were no errors.</summary>
    public bool Success => !Messages.Any(m => !m.IsWarning);

    /// <summary>The full 64 KB address space as assembled (unused bytes are 0xFF).</summary>
    public byte[] Memory { get; } = Enumerable.Repeat((byte)0xFF, 0x10000).ToArray();

    /// <summary>First address of the program.</summary>
    public int Origin { get; set; }

    /// <summary>
    /// True for a <c>program Name at origin</c> (an overlay): the BIOS writes it as data, not a
    /// program to run.
    /// </summary>
    public bool IsAt { get; set; }

    /// <summary><c>program Name exports</c>: the unit of its symbols, written beside it as name.sym.</summary>
    public string? SymbolUnit { get; set; }

    /// <summary>
    /// The program's overlays in order: each one's image is the file name.001 ... on the board. From
    /// an exporting program's name.001.asm ..., or the program's own <c>overlay N;</c> blocks, where one
    /// that is never called is empty (<see cref="Size"/> 0) and has no file.
    /// </summary>
    public List<AssemblyResult> Overlays { get; } = new();

    /// <summary>One past the last byte of code and data (vectors excluded).</summary>
    public int End { get; set; }

    /// <summary>
    /// The first address of the code outside the bank: <see cref="Origin"/>, except for a program
    /// with banked units, whose <see cref="Origin"/> is the bank's 0xC000.
    /// </summary>
    public int FixedOrigin { get; set; }

    /// <summary>One past the last byte of the banked units (0xC000 up), or 0 when there are none.</summary>
    public int BankEnd { get; set; }

    /// <summary>True for a BIOS applet (loads at 0x0B00, no vectors).</summary>
    public bool IsApplet { get; set; }

    /// <summary>True if the 6502 vectors at 0xFFFA-0xFFFF were written.</summary>
    public bool HasVectors { get; set; }

    /// <summary>The CPU assembled for.</summary>
    public CpuKind Cpu { get; set; }

    /// <summary>Source lines by address.</summary>
    public List<LineInfo> Lines { get; } = new();

    /// <summary>
    /// Methods in address order, and the code copied from methods into others (<see cref="MethodSpan.IsInlined"/>),
    /// which lies inside the span of the method it was copied into.
    /// </summary>
    public List<MethodSpan> Methods { get; } = new();

    /// <summary>Data constants in address order.</summary>
    public List<DataSpan> Data { get; } = new();

    /// <summary>The text of each file after conditional assembly (switched-off lines are blank), by path.</summary>
    public Dictionary<string, string[]> Sources { get; } = new(StringComparer.Ordinal);

    /// <summary>Addresses of methods, data and labels (<c>Unit.Method</c>, <c>Unit.Const</c>, <c>Unit.Method.label</c>).</summary>
    public Dictionary<string, int> Symbols { get; } = new(StringComparer.Ordinal);

    /// <summary>Values of the simple (non-data) constants, by full name (<c>ZP.ACCL</c>), with their declared types in <see cref="ConstantTypes"/>.</summary>
    public Dictionary<string, long> Constants { get; } = new(StringComparer.Ordinal);

    /// <summary>The declared type of each constant in <see cref="Constants"/> (<c>byte</c>, <c>uint</c>, <c>char</c>, ...).</summary>
    public Dictionary<string, string> ConstantTypes { get; } = new(StringComparer.Ordinal);

    /// <summary>The files that took part.</summary>
    public List<string> Files { get; } = new();

    /// <summary>The defined symbols at the end of the assembly.</summary>
    public HashSet<string> Defines { get; } = new(StringComparer.Ordinal);

    /// <summary>Code and data size in bytes.</summary>
    public int Size => End - Origin;

    /// <summary>
    /// The bytes to load: for an applet, Origin to End; for a ROM program, Origin to 0xFFFF
    /// (including the vectors).
    /// </summary>
    public byte[] Image => IsApplet || !HasVectors ? Memory[Origin..End] : Memory[Origin..0x10000];

    /// <summary>The source line at an address, if any.</summary>
    public LineInfo? LineAt(int address) =>
        Lines.LastOrDefault(l => address >= l.Address && address < l.Address + l.Length);

    /// <summary>The first address of code generated for a source line, if any.</summary>
    public int? AddressOf(string path, int line)
    {
        var hit = Lines.Where(l => l.Line == line && string.Equals(l.Path, path, StringComparison.OrdinalIgnoreCase))
            .OrderBy(l => l.Address).FirstOrDefault();
        return hit?.Address;
    }

    /// <summary>The method containing an address, if any: for copied code, the method it was copied from.</summary>
    public MethodSpan? MethodAt(int address) => MethodsAt(address).FirstOrDefault();

    /// <summary>
    /// Every span containing an address, innermost first: copies (each with the method it was
    /// copied into) and last the method whose code it is.
    /// </summary>
    public List<MethodSpan> MethodsAt(int address) =>
        Methods.Where(m => address >= m.Address && address < m.Address + m.Size)
            .OrderBy(m => m.Size).ThenBy(m => m.IsInlined ? 0 : 1).ToList();

    /// <summary>
    /// A listing: each method with a header, then address, bytes and the source line for its
    /// code; the data; the vectors of a ROM program; and the symbol table.
    /// </summary>
    public string ToListing()
    {
        const int bytesPerRow = 8;
        var sb = new StringBuilder();
        string program = Files.Count > 0 ? System.IO.Path.GetFileName(Files[0]) : "";
        sb.AppendLine($"; Hopper 6502 listing of {program}");
        string cpu = Cpu switch { CpuKind.Nmos6502 => "6502", CpuKind.Cmos65C02 => "CPU_65C02", _ => "CPU_65C02S" };
        sb.AppendLine($"; {cpu}, {(IsApplet ? "applet" : "ROM")}, 0x{Origin:X4}-0x{End - 1:X4}, {Size} bytes");
        foreach (var method in Methods.Where(m => !m.IsInlined))
        {
            sb.AppendLine();
            sb.AppendLine($"; {method.Name}()   {System.IO.Path.GetFileName(method.Path)}({method.Line})   {method.Size} bytes");
            int end = method.Address + method.Size;
            var lines = Lines.Where(l => l.Address >= method.Address && l.Address < end).ToList();
            LineInfo? previous = null;
            foreach (var line in lines)
            {
                bool sameLine = previous != null && previous.Line == line.Line && previous.Path == line.Path;
                string source = sameLine ? "" : SourceText(line, method.Path);
                for (int offset = 0; offset < line.Length; offset += bytesPerRow)
                {
                    int count = Math.Min(bytesPerRow, line.Length - offset);
                    sb.Append(Row(line.Address + offset, count, bytesPerRow));
                    if (offset == 0 && source.Length > 0) sb.Append("  ").Append(source);
                    sb.AppendLine();
                }
                previous = line;
            }
        }
        if (Data.Count > 0)
        {
            sb.AppendLine();
            sb.AppendLine("; data");
            foreach (var data in Data)
            {
                for (int offset = 0; offset < data.Size; offset += bytesPerRow)
                {
                    sb.Append(Row(data.Address + offset, Math.Min(bytesPerRow, data.Size - offset), bytesPerRow));
                    if (offset == 0) sb.Append("  ").Append(data.Name);
                    sb.AppendLine();
                }
            }
        }
        if (HasVectors && !IsApplet)
        {
            sb.AppendLine();
            sb.AppendLine("; vectors");
            sb.Append(Row(0xFFFA, 2, bytesPerRow)).AppendLine("  NMI");
            sb.Append(Row(0xFFFC, 2, bytesPerRow)).AppendLine("  RESET");
            sb.Append(Row(0xFFFE, 2, bytesPerRow)).AppendLine("  IRQ");
        }
        sb.AppendLine();
        sb.AppendLine("; symbols");
        foreach (var (name, address) in Symbols.OrderBy(kv => kv.Value).ThenBy(kv => kv.Key, StringComparer.Ordinal))
            sb.AppendLine($"{address:X4}  {name}");
        return string.Join("\n", sb.ToString().Split('\n').Select(l => l.TrimEnd()));
    }

    private string Row(int address, int count, int width)
    {
        var bytes = string.Join(" ", Enumerable.Range(address, count).Select(a => Memory[a].ToString("X2")));
        return $"{address:X4}  {bytes.PadRight(width * 3 - 1)}";
    }

    private string SourceText(LineInfo line, string methodPath)
    {
        string text = Sources.TryGetValue(line.Path, out var lines) && line.Line >= 1 && line.Line <= lines.Length
            ? lines[line.Line - 1].Trim()
            : "";
        string where = line.Path == methodPath ? $"{line.Line,5}" : $"{System.IO.Path.GetFileName(line.Path)}({line.Line})";
        return $"{where}  {text}";
    }

    /// <summary>Intel HEX of the image, 16 data bytes per record (what the BIOS HEX command expects).</summary>
    public string ToIntelHex()
    {
        var sb = new StringBuilder();
        if (BankEnd > 0)
        {
            WriteHex(sb, Origin, BankEnd);
            WriteHex(sb, FixedOrigin, End);
        }
        else
        {
            WriteHex(sb, Origin, End);
        }
        if (HasVectors && !IsApplet) WriteHex(sb, 0xFFFA, 0x10000);
        sb.Append(":00000001FF\r\n");
        return sb.ToString();
    }

    /// <summary>Data bytes per Intel HEX record: the BIOS's hex takes up to 128 (Interface/Limits.asm); longer records mean fewer characters on the serial line.</summary>
    public const int HexRecordSize = 128;

    private void WriteHex(StringBuilder sb, int start, int end)
    {
        for (int address = start; address < end; address += HexRecordSize)
        {
            int count = Math.Min(HexRecordSize, end - address);
            int sum = count + (address >> 8) + (address & 0xFF);
            sb.Append(':').Append(count.ToString("X2")).Append(address.ToString("X4")).Append("00");
            for (int i = 0; i < count; i++)
            {
                byte b = Memory[address + i];
                sb.Append(b.ToString("X2"));
                sum += b;
            }
            sb.Append(((-sum) & 0xFF).ToString("X2")).Append("\r\n");
        }
    }
}
