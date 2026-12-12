using Avalonia;
using Avalonia.Headless;
using Hopper6502.Asm;

[assembly: AvaloniaTestApplication(typeof(Hopper6502.IdeTests.TestAppBuilder))]

namespace Hopper6502.IdeTests;

/// <summary>The app for headless UI tests: the real App and styles, drawn with Skia so screenshots show the window.</summary>
public static class TestAppBuilder
{
    public static AppBuilder BuildAvaloniaApp()
    {
        SavedSettings.Detached = true;
        return AppBuilder.Configure<Hopper6502.App>()
            .UseSkia()
            .UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false })
            .WithInterFont();
    }
}

/// <summary>Files in the repository, and a small applet for tests.</summary>
public static class TestPaths
{
    /// <summary>The repository root (the folder holding Hopper6502.sln).</summary>
    public static string Root
    {
        get
        {
            string? dir = AppContext.BaseDirectory;
            while (dir != null && !File.Exists(Path.Combine(dir, "Hopper6502.sln"))) dir = Path.GetDirectoryName(dir);
            return dir ?? throw new InvalidOperationException("repository root not found");
        }
    }

    /// <summary>A path under tests/TestData.</summary>
    public static string TestData(string relative) => Path.GetFullPath(Path.Combine(Root, "tests", "TestData", relative));

    public static string Bios => TestData("Kernel/BIOS.asm");

    /// <summary>
    /// Where the test applet pretends to live (beside the real System units, so its uses resolve).
    /// It is never written there: <see cref="ReadFile"/> supplies its text.
    /// </summary>
    public static string HelloPath => TestData("Applets/IdeHello.asm");

    public const string HelloSource = """
        program IdeHello
        {
            #define CPU_65C02
            #define HOPPER_BIOS_APPLET

            uses "System/Definitions"
            uses "System/Print"
            uses "System/Serial"

            const string greeting = "Hello from the IDE!\n";

            Hopper()
            {
                LDA #(greeting % 256)
                STA ZP.STRL
                LDA #(greeting / 256)
                STA ZP.STRH
                Print.String();
                LDX #3
                loop
                {
                    DEX
                    if (Z) { break; }
                }
            }
        }
        """;

    /// <summary>Line numbers in <see cref="HelloSource"/>.</summary>
    public const int HelloFirstLine = 14, HelloCallLine = 18, HelloLdxLine = 19, HelloLoopLine = 20, HelloDexLine = 22;

    /// <summary>Reads files from disk, except the test applet.</summary>
    public static string? ReadFile(string path) =>
        string.Equals(path, HelloPath, StringComparison.OrdinalIgnoreCase) ? HelloSource
        : File.Exists(path) ? File.ReadAllText(path) : null;

    public static AssemblyResult BuildHello() => Assembler.Assemble(HelloPath, new AssemblerOptions { ReadFile = ReadFile });

    /// <summary>The new BIOS (BIOS/BIOS.asm).</summary>
    public static string NewBios => Path.GetFullPath(Path.Combine(Root, "BIOS", "BIOS.asm"));

    /// <summary>The BIOS paths tests run on: "old" (tests/TestData/Kernel, the v1 board) and "new" (BIOS/, the v2 board).</summary>
    public static string BiosPath(string which) => which == "new" ? NewBios : Bios;

    private static readonly Dictionary<string, AssemblyResult> builtBios = new();

    /// <summary>A BIOS ("old", the default, or "new"), assembled once.</summary>
    public static AssemblyResult BuildBios(string which = "old")
    {
        lock (builtBios)
        {
            if (!builtBios.TryGetValue(which, out var result))
            {
                result = which == "new"
                    ? Assembler.Assemble(BiosPath(which), new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcDefinesFor(2)) })
                    : Assembler.Assemble(BiosPath(which));
                Assert.True(result.Success, string.Join("\n", result.Messages.Take(10)));
                builtBios[which] = result;
            }
            return result;
        }
    }

    /// <summary>
    /// A session for a BIOS built by <see cref="BuildBios"/>, loaded, with a blank disk, not yet reset:
    /// the old BIOS on the v1 board (<paramref name="ram"/> KB, blank EEPROM), the new one on the v2 board
    /// (14 MHz, blank card).
    /// </summary>
    public static EmulatorSession Session(string which, AssemblyResult built, int ram = 32)
    {
        var session = which == "new"
            ? new EmulatorSession(Hopper6502.Emu.BoardModel.V2)
            : new EmulatorSession(ram);
        session.LoadRom(built.Image, built.Origin);
        if (session.HasEeprom) session.EraseEeprom();
        return session;
    }

    /// <summary>A temporary folder for a test.</summary>
    public static string TempFolder()
    {
        string folder = Path.Combine(Path.GetTempPath(), "Hopper6502Tests", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        return folder;
    }
}
