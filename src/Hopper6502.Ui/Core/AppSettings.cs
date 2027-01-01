using System.Text.Json;
using System.Text.Json.Serialization;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>What Start runs (Debug → Run Mode).</summary>
public enum RunMode
{
    /// <summary>The built program is a ROM (the BIOS, say): its image is loaded, the board reset and run.</summary>
    RomProgram,

    /// <summary>The built program is a BIOS applet: the BIOS boots, the applet is uploaded with HEX and run by name.</summary>
    BiosApplet,
}

/// <summary>Where a window was and how big, in its normal (not maximised) state.</summary>
public sealed class WindowPlacement
{
    /// <summary>Left edge in screen pixels; null when not known.</summary>
    public int? X { get; set; }

    /// <summary>Top edge in screen pixels; null when not known.</summary>
    public int? Y { get; set; }

    /// <summary>Client width in device-independent units.</summary>
    public double Width { get; set; }

    /// <summary>Client height in device-independent units.</summary>
    public double Height { get; set; }

    public bool Maximized { get; set; }
}

/// <summary>A rectangle in screen pixels, such as a monitor's working area.</summary>
public readonly record struct ScreenRect(int X, int Y, int Width, int Height);

/// <summary>
/// The IDE's layout and choices, kept from one run to the next in one JSON file
/// (%AppData%\Hopper6502\Settings.json). A missing or unreadable file gives the defaults.
/// </summary>
public sealed class AppSettings
{
    /// <summary>How many files File → Recent Files remembers.</summary>
    public const int RecentLimit = 10;

    private static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() },
    };

    public WindowPlacement? MainWindow { get; set; }

    /// <summary>Height of the bottom row (Messages, Registers, Call Stack, Memory); null for the default.</summary>
    public double? BottomHeight { get; set; }

    /// <summary>Width of the Console column; null for the default.</summary>
    public double? ConsoleWidth { get; set; }

    /// <summary>The console's pixels a dot of its font, 1 to 4.</summary>
    public int ConsoleScale { get; set; } = 1;

    /// <summary>The console's colour for text that names none.</summary>
    public Phosphor ConsolePhosphor { get; set; } = Phosphor.Green;

    /// <summary>Whether the window holds the console and nothing else (View → Console Full Client Area, F12 in the console).</summary>
    public bool ConsoleFullClientArea { get; set; }

    /// <summary>Whether a console log starts each line with the time its first byte arrived.</summary>
    public bool ConsoleLogTimestamps { get; set; }

    /// <summary>View → Dark Mode (on for a new installation).</summary>
    public bool DarkMode { get; set; } = true;

    /// <summary>The smallest and largest editor font sizes Ctrl+wheel reaches.</summary>
    public const double MinEditorFontSize = 8, MaxEditorFontSize = 32;

    /// <summary>The editors' font size, changed with Ctrl+wheel.</summary>
    public double EditorFontSize { get; set; } = 13;

    /// <summary>Files most recently opened, newest first.</summary>
    public List<string> RecentFiles { get; set; } = new();

    /// <summary>The files open in tabs when the IDE last closed, and which was active.</summary>
    public List<string> OpenFiles { get; set; } = new();

    public string? ActiveFile { get; set; }

    /// <summary>View → Hopper Mode: Hopper's menus (build, run and debug .hs programs).</summary>
    public bool HopperMode { get; set; }

    /// <summary>The files open in Hopper mode when the IDE last closed or left it, and which was active.</summary>
    public List<string> HopperOpenFiles { get; set; } = new();

    public string? HopperActiveFile { get; set; }

    /// <summary>Debug → Run Mode.</summary>
    public RunMode RunMode { get; set; } = RunMode.BiosApplet;

    /// <summary>Debug → Full Speed: the emulator runs as fast as it can instead of at the board's clock.</summary>
    public bool FullSpeed { get; set; }

    /// <summary>Debug → Sound: the v3 board's sound card is heard on this computer.</summary>
    public bool Sound { get; set; } = true;

    /// <summary>Debug → Board: the emulator runs the v3 board, with the cards the emulator has in its slots, instead of v2.</summary>
    public bool V3Board { get; set; }

    /// <summary>Debug → Clock: 16 (past the CPU's rating), 14 (the board's clock), 10 (slower GALs or SRAMs) or 8 (the bring-up oscillator) MHz.</summary>
    public int V2ClockMHz { get; set; } = 14;

    /// <summary>The browser's settings have had its own clock put in (<see cref="ForBrowser"/>); never set on Windows.</summary>
    public bool BrowserClockSet { get; set; }

    /// <summary>The v2 CPU clock in Hz.</summary>
    [JsonIgnore]
    public long V2ClockHz => V2ClockMHz switch { 8 => HopperSbcV2.BringUpClockHz, 10 => HopperSbcV2.SlowPartsClockHz, 16 => HopperSbcV2.OverclockHz, _ => HopperSbcV2.FastClockHz };

    /// <summary>Debug → Clock → FAST Jumper Fitted: the 14 MHz wait counts at 8 MHz too (the board's default).</summary>
    public bool V2FastJumper { get; set; } = true;

    /// <summary>The FAST jumper the v2 board runs with: always fitted at 16, 14 and 10 MHz (open is for 8 MHz only).</summary>
    [JsonIgnore]
    public bool V2FastJumperFitted => V2ClockMHz != 8 || V2FastJumper;

    /// <summary>The file the emulated v2 CompactFlash card is kept in between runs; null for %AppData%\Hopper6502\CF.img.</summary>
    public string? CardPath { get; set; }

    /// <summary>The CompactFlash card image file in use.</summary>
    [JsonIgnore]
    public string CardFile => string.IsNullOrWhiteSpace(CardPath) ? Path.Combine(Folder, "CF.img") : CardPath;

    /// <summary>Tools → Music Folder: the folder whose tunes go on the emulated card at each start (<see cref="MusicFolder"/>); null for none.</summary>
    public string? MusicPath { get; set; }

    /// <summary>The assembler's symbols for the board at the chosen clock.</summary>
    [JsonIgnore]
    public string[] BoardDefines => Hopper6502.Asm.AssemblerOptions.HopperSbcV2DefinesFor(V2ClockHz);

    /// <summary>
    /// The BIOS that runs applets: a Hopper Assembly program (.asm, assembled when needed) or an
    /// Intel HEX image (.hex). Null for the repository's BIOS (BIOS/BIOS.asm).
    /// </summary>
    public string? BiosPath { get; set; }

    /// <summary>Build → Save .hex: each build writes Name.hex beside the program.</summary>
    public bool SaveHex { get; set; } = true;

    /// <summary>Build → Save .bin: each build writes Name.bin (the image) beside the program.</summary>
    public bool SaveBin { get; set; }

    /// <summary>Debug → Applet Arguments: what is typed after an applet's name to run it, by program (full path).</summary>
    public Dictionary<string, string> AppletArguments { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Build → Save .lst: each build writes Name.lst (the listing) beside the program.</summary>
    public bool SaveLst { get; set; }

    /// <summary>Breakpoints by file (full path) and line.</summary>
    public Dictionary<string, List<int>> Breakpoints { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>The folder of the settings, the disk images and other per-user files.</summary>
    public static string Folder => HostFiles.Current.SettingsFolder;

    /// <summary>%AppData%\Hopper6502\Settings.json on Windows.</summary>
    public static string DefaultPath => Path.Combine(Folder, "Settings.json");

    /// <summary>Puts a file at the top of the recent list.</summary>
    public void AddRecent(string path)
    {
        string full = Path.GetFullPath(path);
        RecentFiles.RemoveAll(p => string.Equals(p, full, StringComparison.OrdinalIgnoreCase));
        RecentFiles.Insert(0, full);
        if (RecentFiles.Count > RecentLimit) RecentFiles.RemoveRange(RecentLimit, RecentFiles.Count - RecentLimit);
    }

    public string ToJson() => JsonSerializer.Serialize(this, Options);

    /// <summary>The settings in json, or the defaults if it is not valid.</summary>
    public static AppSettings FromJson(string json)
    {
        try
        {
            var settings = JsonSerializer.Deserialize<AppSettings>(json, Options) ?? new AppSettings();
            if (!Enum.IsDefined(settings.RunMode)) settings.RunMode = RunMode.BiosApplet;
            if (settings.V2ClockMHz is not (8 or 10 or 14 or 16)) settings.V2ClockMHz = 14;
            settings.EditorFontSize = double.IsFinite(settings.EditorFontSize)
                ? Math.Clamp(settings.EditorFontSize, MinEditorFontSize, MaxEditorFontSize) : 13;
            settings.RecentFiles ??= new();
            settings.OpenFiles ??= new();
            settings.HopperOpenFiles ??= new();
            settings.AppletArguments = new Dictionary<string, string>(
                settings.AppletArguments ?? new(), StringComparer.OrdinalIgnoreCase);
            settings.Breakpoints = new Dictionary<string, List<int>>(
                settings.Breakpoints ?? new(), StringComparer.OrdinalIgnoreCase);
            return settings;
        }
        catch (JsonException)
        {
            return new AppSettings();
        }
    }

    /// <summary>
    /// The IDE in the browser's settings from what it kept (null on a first visit): the web emulator
    /// runs at 16 MHz. Settings kept from when it ran at 14.7456 MHz move to 16 once; a clock chosen
    /// in Debug → Clock after that stays.
    /// </summary>
    public static AppSettings ForBrowser(string? json)
    {
        var settings = json == null ? new AppSettings() : FromJson(json);
        if (!settings.BrowserClockSet && settings.V2ClockMHz == 14) settings.V2ClockMHz = 16;
        settings.BrowserClockSet = true;
        return settings;
    }

    /// <summary>The settings in the file, or the defaults if it is missing or bad.</summary>
    public static AppSettings Load(string path)
    {
        try
        {
            return File.Exists(path) ? FromJson(File.ReadAllText(path)) : new AppSettings();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return new AppSettings();
        }
    }

    /// <summary>Writes the file (through a temporary file, so a failed write leaves the old one). Never throws.</summary>
    public bool Save(string path)
    {
        try
        {
            string? folder = Path.GetDirectoryName(path);
            if (!string.IsNullOrEmpty(folder)) Directory.CreateDirectory(folder);
            string temporary = path + ".tmp";
            File.WriteAllText(temporary, ToJson());
            File.Move(temporary, path, overwrite: true);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return false;
        }
    }

    /// <summary>
    /// True when enough of a window's title bar, at (x, y) and width pixels wide, lies on one of
    /// the working areas for it to be seen and dragged.
    /// </summary>
    public static bool IsOnScreen(int x, int y, int width, IEnumerable<ScreenRect> workingAreas)
    {
        const int TitleHeight = 30, MinimumWide = 60, MinimumHigh = 20;
        foreach (var area in workingAreas)
        {
            int left = Math.Max(x, area.X);
            int right = Math.Min(x + width, area.X + area.Width);
            int top = Math.Max(y, area.Y);
            int bottom = Math.Min(y + TitleHeight, area.Y + area.Height);
            if (right - left >= MinimumWide && bottom - top >= MinimumHigh) return true;
        }
        return false;
    }
}
