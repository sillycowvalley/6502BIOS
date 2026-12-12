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

    /// <summary>The BIOS (BIOS/BIOS.asm).</summary>
    public static string Bios => Path.GetFullPath(Path.Combine(Root, "BIOS", "BIOS.asm"));

    /// <summary>
    /// Where the test applet pretends to live (beside the real System units, so its uses resolve).
    /// It is never written there: <see cref="ReadFile"/> supplies its text.
    /// </summary>
    public static string HelloPath => Path.GetFullPath(Path.Combine(Root, "Applets", "IdeHello.asm"));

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

    private static readonly Lazy<AssemblyResult> builtBios = new(() =>
    {
        var result = Assembler.Assemble(Bios);
        Assert.True(result.Success, string.Join("\n", result.Messages.Take(10)));
        return result;
    });

    /// <summary>The BIOS for the v2 board at 14 MHz, assembled once.</summary>
    public static AssemblyResult BuildBios() => builtBios.Value;

    /// <summary>A temporary folder for a test.</summary>
    public static string TempFolder()
    {
        string folder = Path.Combine(Path.GetTempPath(), "Hopper6502Tests", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        return folder;
    }
}
