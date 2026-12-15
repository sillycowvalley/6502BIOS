namespace Hopper6502.Hopper.Tests;

/// <summary>Finds files in the repository from the test's output folder.</summary>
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

    /// <summary>A path under the repository root.</summary>
    public static string Repo(string relative) => Path.Combine(Root, relative);

    /// <summary>A path under tests/TestData.</summary>
    public static string TestData(string relative) => Path.Combine(Root, "tests", "TestData", relative);
}
