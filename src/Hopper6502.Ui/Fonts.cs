using Avalonia;
using Avalonia.Media;

namespace Hopper6502;

/// <summary>The fonts of the Windows 7 look (Styles/Win7.axaml), for controls made in code.</summary>
public static class Fonts
{
    /// <summary>The code font: Consolas on Windows, Cascadia Mono in the browser (HopperCodeFont).</summary>
    public static FontFamily Code =>
        Application.Current?.TryGetResource("HopperCodeFont", null, out var font) == true && font is FontFamily family
            ? family : new FontFamily("Cascadia Mono, Consolas, DejaVu Sans Mono, Menlo, monospace");
}
