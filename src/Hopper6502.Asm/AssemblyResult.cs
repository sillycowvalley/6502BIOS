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
public sealed record MethodSpan(string Name, int Address, int Size, string Path, int Line);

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

    /// <summary>One past the last byte of code and data (vectors excluded).</summary>
    public int End { get; set; }

    /// <summary>True for a BIOS applet (loads at 0x0B00, no vectors).</summary>
    public bool IsApplet { get; set; }

    /// <summary>True if the 6502 vectors at 0xFFFA-0xFFFF were written.</summary>
    public bool HasVectors { get; set; }

    /// <summary>The CPU assembled for.</summary>
    public CpuKind Cpu { get; set; }

    /// <summary>Source lines by address.</summary>
    public List<LineInfo> Lines { get; } = new();

    /// <summary>Methods in address order.</summary>
    public List<MethodSpan> Methods { get; } = new();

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

    /// <summary>The method containing an address, if any.</summary>
    public MethodSpan? MethodAt(int address) =>
        Methods.FirstOrDefault(m => address >= m.Address && address < m.Address + m.Size);

    /// <summary>Intel HEX of the image, 16 data bytes per record (what the BIOS HEX command expects).</summary>
    public string ToIntelHex()
    {
        var sb = new StringBuilder();
        WriteHex(sb, Origin, End);
        if (HasVectors && !IsApplet) WriteHex(sb, 0xFFFA, 0x10000);
        sb.Append(":00000001FF\r\n");
        return sb.ToString();
    }

    private void WriteHex(StringBuilder sb, int start, int end)
    {
        for (int address = start; address < end; address += 16)
        {
            int count = Math.Min(16, end - address);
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
