using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>
/// The version of the repository's v2 BIOS, read from its source (the boot banner in
/// BIOS/Messages.asm, "system ready 1.1"), so it can be compared with a real board's banner. UI-free.
/// </summary>
public static class BiosVersion
{
    private static readonly Regex banner = new("const\\s+string\\s+SystemReady\\s*=\\s*\"system ready ([0-9]+\\.[0-9]+)");

    /// <summary>The version in a Messages.asm text ("1.0"), or null if it has none.</summary>
    public static string? FromMessages(string text)
    {
        var match = banner.Match(text);
        return match.Success ? match.Groups[1].Value : null;
    }

    /// <summary>The version of the BIOS beside a BIOS.asm (its Messages.asm), or null.</summary>
    public static string? Of(string? biosPath)
    {
        if (biosPath == null) return null;
        string? folder = Path.GetDirectoryName(biosPath);
        if (folder == null) return null;
        string? text = HostFiles.TryReadText(Path.Combine(folder, "Messages.asm"));
        return text == null ? null : FromMessages(text);
    }

    /// <summary>The repository's v2 BIOS version, found above the IDE's folder, or null.</summary>
    public static string? OfRepository() => Of(RomImage.FindDefaultBios());
}
