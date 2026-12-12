namespace Hopper6502.Bios.Tests;

/// <summary>An SSD1306's commands and memory, as far as BENCH and the C OLED driver use them (horizontal
/// addressing). <see cref="Frames"/> counts the transfers of pixels.</summary>
internal sealed class Ssd1306 : Hopper6502.Emu.II2cDevice
{
    private readonly byte[] ram = new byte[8 * 128];
    private int first = -1, control, pending, command;
    private readonly List<byte> args = new();
    private int columnStart, columnEnd = 127, pageStart, pageEnd = 7, col, pg;

    public byte Address => 0x3C;
    public bool On { get; private set; }
    public int Multiplex { get; private set; } = 0x3F;

    public bool Start(bool read) { first = -1; return true; }

    public bool Write(byte value)
    {
        if (first < 0) { first = value; control = value; return true; }
        if ((control & 0x40) != 0)
        {
            ram[pg * 128 + col] = value;
            if (++col > columnEnd) { col = columnStart; if (++pg > pageEnd) pg = pageStart; }
            return true;
        }
        if (pending > 0)
        {
            args.Add(value);
            if (--pending == 0) Apply();
            return true;
        }
        command = value;
        args.Clear();
        pending = value switch { 0x21 or 0x22 => 2, 0xD5 or 0xA8 or 0xD3 or 0x8D or 0x20 or 0xDA or 0x81 or 0xD9 or 0xDB => 1, _ => 0 };
        if (pending == 0) Apply();
        return true;
    }

    private void Apply()
    {
        switch (command)
        {
            case 0xAE: On = false; break;
            case 0xAF: On = true; break;
            case 0xA8: Multiplex = args[0]; break;
            case 0x21: columnStart = col = args[0]; columnEnd = args[1]; break;
            case 0x22: pageStart = pg = args[0]; pageEnd = args[1]; break;
        }
    }

    public byte Read() => 0xFF;
    public void Stop() { if (first >= 0 && (control & 0x40) != 0) Frames++; }

    /// <summary>Pixel transfers ended so far.</summary>
    public int Frames { get; private set; }

    /// <summary>The pixel at x, y.</summary>
    public bool Lit(int x, int y) => (ram[y / 8 * 128 + x] >> (y % 8) & 1) != 0;

    /// <summary>Power-up noise: the memory holds what it likes until it is written.</summary>
    public void Scribble() => new Random(1).NextBytes(ram);

    public byte[] Column(int page, int column, int count) => ram.Skip(page * 128 + column).Take(count).ToArray();

    public string Picture(int column, int width, int pages)
    {
        var text = new System.Text.StringBuilder();
        for (int row = 0; row < pages * 8; row++)
        {
            for (int c = column; c < column + width; c++) text.Append((ram[row / 8 * 128 + c] >> (row % 8) & 1) != 0 ? '#' : '.');
            text.Append('\n');
        }
        return text.ToString();
    }
}
