using System.Globalization;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>
/// A ROM to put in the emulated board: its bytes from an origin up to 0xFFFF, and the build it
/// came from (for source-level debugging) when it was assembled here. UI-free.
/// </summary>
public sealed class RomImage
{
    public RomImage(byte[] image, int origin, AssemblyResult? build, string source)
    {
        Image = image;
        Origin = origin;
        Build = build;
        Source = source;
    }

    public byte[] Image { get; }
    public int Origin { get; }

    /// <summary>The assembly the image came from, or null for a .hex file.</summary>
    public AssemblyResult? Build { get; }

    /// <summary>The file it was made from.</summary>
    public string Source { get; }

    /// <summary>
    /// Makes a ROM from a file: a Hopper Assembly program (.asm, assembled through
    /// <paramref name="textOf"/>) or an Intel HEX image. Throws <see cref="InvalidDataException"/>
    /// with the reason when it cannot.
    /// </summary>
    public static RomImage Load(string path, Func<string, string?>? textOf = null, IEnumerable<string>? defines = null)
    {
        if (!File.Exists(path)) throw new InvalidDataException($"{path} was not found.");
        if (path.EndsWith(".hex", StringComparison.OrdinalIgnoreCase))
        {
            var (image, origin) = ParseIntelHex(File.ReadAllText(path));
            return new RomImage(image, origin, null, path);
        }
        var options = new AssemblerOptions { ReadFile = textOf };
        if (defines != null) options.Defines = new(defines);
        var result = Assembler.Assemble(path, options);
        if (!result.Success)
        {
            var first = result.Messages.First(m => !m.IsWarning);
            throw new InvalidDataException($"{Path.GetFileName(path)} does not build: {first}");
        }
        if (result.IsApplet) throw new InvalidDataException($"{Path.GetFileName(path)} is an applet, not a ROM.");
        return new RomImage(result.Image, result.Origin, result, path);
    }

    /// <summary>
    /// The repository's BIOS for a board, found above a folder: v2 the new BIOS (BIOS/BIOS.asm); v3 its
    /// own (BIOS/V3/BIOS.asm); v1 the original (Kernel/BIOS.asm in a release zip,
    /// tests/TestData/Kernel/BIOS.asm in the repository), as the new BIOS is not built for v1.
    /// Null if none is found.
    /// </summary>
    public static string? FindDefaultBios(string? startFolder = null, Hopper6502.Emu.BoardModel board = Hopper6502.Emu.BoardModel.V2)
    {
        string[] candidates = board switch
        {
            Hopper6502.Emu.BoardModel.V1 => new[] { Path.Combine("Kernel", "BIOS.asm"), Path.Combine("tests", "TestData", "Kernel", "BIOS.asm") },
            Hopper6502.Emu.BoardModel.V3 => new[] { Path.Combine("BIOS", "V3", "BIOS.asm") },
            _ => new[] { Path.Combine("BIOS", "BIOS.asm") },
        };
        var dir = new DirectoryInfo(startFolder ?? AppContext.BaseDirectory);
        while (dir != null)
        {
            foreach (string relative in candidates)
            {
                string candidate = Path.Combine(dir.FullName, relative);
                if (File.Exists(candidate)) return candidate;
            }
            dir = dir.Parent;
        }
        return null;
    }

    /// <summary>A file of the repository's Applets folder (Applets/Tools/receive.asm, say) found above a folder, or null.</summary>
    public static string? FindApplet(string relative, string? startFolder = null)
    {
        var dir = new DirectoryInfo(startFolder ?? AppContext.BaseDirectory);
        while (dir != null)
        {
            string candidate = Path.Combine(dir.FullName, "Applets", relative);
            if (File.Exists(candidate)) return candidate;
            dir = dir.Parent;
        }
        return null;
    }

    /// <summary>
    /// Reads Intel HEX (data and end records) into one image from its lowest address to 0xFFFF,
    /// gaps filled with 0xFF. Throws <see cref="InvalidDataException"/> on a bad record.
    /// </summary>
    public static (byte[] Image, int Origin) ParseIntelHex(string text)
    {
        var memory = new byte[0x10000];
        Array.Fill(memory, (byte)0xFF);
        int lowest = 0x10000, upper = 0, lineNumber = 0;
        foreach (string raw in text.Split('\n'))
        {
            lineNumber++;
            string line = raw.Trim();
            if (line.Length == 0) continue;
            if (line[0] != ':' || line.Length < 11 || (line.Length - 1) % 2 != 0)
                throw new InvalidDataException($"line {lineNumber} is not an Intel HEX record.");
            var bytes = new byte[(line.Length - 1) / 2];
            for (int i = 0; i < bytes.Length; i++)
            {
                if (!byte.TryParse(line.AsSpan(1 + i * 2, 2), NumberStyles.HexNumber, null, out bytes[i]))
                    throw new InvalidDataException($"line {lineNumber} has a character that is not hex.");
            }
            int count = bytes[0];
            if (bytes.Length != count + 5) throw new InvalidDataException($"line {lineNumber} has the wrong length.");
            if (bytes.Sum(b => b) % 256 != 0) throw new InvalidDataException($"line {lineNumber} has a bad checksum.");
            int address = (bytes[1] << 8) | bytes[2];
            int type = bytes[3];
            if (type == 1) break;
            if (type == 4) { upper = (bytes[4] << 8) | bytes[5]; continue; }
            if (type != 0) continue;
            if (upper != 0) throw new InvalidDataException($"line {lineNumber} is above 64K.");
            for (int i = 0; i < count; i++)
            {
                int at = address + i;
                if (at > 0xFFFF) throw new InvalidDataException($"line {lineNumber} runs past 0xFFFF.");
                memory[at] = bytes[4 + i];
                lowest = Math.Min(lowest, at);
            }
        }
        if (lowest > 0xFFFF) throw new InvalidDataException("the file has no data.");
        return (memory[lowest..], lowest);
    }
}
