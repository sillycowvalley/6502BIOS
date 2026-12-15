using System.Text;

namespace Hopper6502;

/// <summary>
/// Install /bin and Install /usr to a real v2 board from a release card (the board page's,
/// <see cref="BoardRelease"/>), through the same <see cref="ReceiveInstall"/> the IDE uses:
/// receive goes first as Intel HEX (the BIOS's hex), then every other program in /bin, and the
/// files of /usr, packed through receive, one at a time. The board page has no assembler: the
/// programs come from the card as they are. UI-free.
/// </summary>
public static class ReleaseInstall
{
    /// <summary>Where an applet loads and runs (Interface/MemoryMap.asm: UserMemory).</summary>
    public const int AppletOrigin = 0x0B00;

    /// <summary>Install /bin: receive with hex, then the rest of /bin (with their flags) through it. Null if the card has no /bin/receive.</summary>
    public static ReceiveInstall? Bin(byte[] card)
    {
        var bin = new CardWriter(card).Items().Where(i => !i.IsFolder && i.Path.StartsWith("/bin/", StringComparison.Ordinal)).ToList();
        var receiver = bin.FirstOrDefault(i => i.Path == "/bin/receive");
        if (receiver == null) return null;
        var rest = bin.Where(i => i != receiver).Select(i => new PackedFile(i.Path, i.Flags, i.Data!)).ToList();
        return new ReceiveInstall(rest, null, IntelHex(receiver.Data!, AppletOrigin));
    }

    /// <summary>Install /usr: its folders, then its files, as the IDE's Install /usr.</summary>
    public static ReceiveInstall Usr(byte[] card) => ReceiveInstall.Usr(UsrFilesOf(card));

    /// <summary>The files in /usr on a card.</summary>
    public static List<UsrFile> UsrFilesOf(byte[] card) =>
        new CardWriter(card).Items().Where(i => !i.IsFolder && i.Path.StartsWith("/usr/", StringComparison.Ordinal)).Select(i => new UsrFile(i.Path, i.Data!)).ToList();

    /// <summary>
    /// Bytes from an address as Intel HEX, as the assembler writes it (records of
    /// <see cref="Hopper6502.Asm.AssemblyResult.HexRecordSize"/> bytes, then the end record).
    /// </summary>
    public static string IntelHex(byte[] bytes, int origin)
    {
        var sb = new StringBuilder();
        int size = Hopper6502.Asm.AssemblyResult.HexRecordSize;
        for (int offset = 0; offset < bytes.Length; offset += size)
        {
            int count = Math.Min(size, bytes.Length - offset), address = origin + offset;
            int sum = count + (address >> 8) + (address & 0xFF);
            sb.Append(':').Append(count.ToString("X2")).Append(address.ToString("X4")).Append("00");
            for (int i = 0; i < count; i++)
            {
                sb.Append(bytes[offset + i].ToString("X2"));
                sum += bytes[offset + i];
            }
            sb.Append(((-sum) & 0xFF).ToString("X2")).Append("\r\n");
        }
        sb.Append(":00000001FF\r\n");
        return sb.ToString();
    }
}
