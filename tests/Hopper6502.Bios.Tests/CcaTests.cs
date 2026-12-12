using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// cca (Applets/C/CCA.asm) on the v2 board: it compiles a C program to Hopper Assembly, asm
/// assembles that with the C runtime (Applets/C/Runtime, in /usr/include/c as Install /usr puts
/// it) and the program runs. The C samples and tests/TestData/C/features.c, each checked by what
/// it prints.
/// </summary>
public class CcaTests
{
    private readonly ITestOutputHelper log;

    public CcaTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>
    /// A board with cca and asm in /bin, /usr/include as Install /usr leaves it (System, Interface
    /// and the C runtime, in lower case) and the C file in /c, the current folder.
    /// </summary>
    internal static BiosMachine Card(string cFile)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cca", Builds.Applet("C/CCA.asm").Image, true);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c", "c" })
            m.Disk.MakeFolder(folder);
        void Lower(string repoFolder, string diskFolder)
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.asm"))
            {
                string name = Path.GetFileName(file).ToLowerInvariant();
                if (name.Length > 15) name = name[..^4];
                if (name.Length > 15) continue;
                m.Disk.Write(diskFolder + "/" + name, File.ReadAllBytes(file), false);
            }
        }
        Lower("Applets/System", "usr/include/system");
        Lower("Interface", "usr/include/interface");
        Lower("Applets/C/Runtime", "usr/include/c");
        m.Disk.Write("c/" + Path.GetFileName(cFile).ToLowerInvariant(), File.ReadAllBytes(cFile), false);
        m.Boot();
        m.Command("cd /c");
        return m;
    }

    private static string Sample(string name) => TestPaths.Repo(Path.Combine("Applets", "C", "Samples", name));

    /// <summary>Types the command and returns everything it printed (without CRs) up to the next prompt.</summary>
    private static string Run(BiosMachine m, string command, long maxCycles = 20_000_000_000)
    {
        m.Mark();
        m.Type(command + "\r");
        m.WaitFor("\n", 50_000_000);
        string text = m.WaitFor("/c $ ", maxCycles);
        return text[..^"/c $ ".Length].Replace("\r", "");
    }

    /// <summary>cca, then asm: the program NAME in /c. Returns cca's and asm's output.</summary>
    private string Build(BiosMachine m, string name)
    {
        string cca = Run(m, "cca " + name, 8_000_000_000);
        log.WriteLine(cca);
        Assert.Contains("Wrote " + name + ".asm", cca);
        string asm = Run(m, "asm " + name);
        log.WriteLine(asm);
        Assert.Contains(name + ": ", asm);
        Assert.Contains(" bytes", asm);
        return cca + asm;
    }

    [Theory]
    [InlineData("hello.c", "Hello World!\n")]
    [InlineData("if.c", "+")]
    [InlineData("Test.c", "... ... ... ")]
    [InlineData("Func.c", "Fibo(12)=144\n")]
    [InlineData("Fibo.c", "Fibo(10) = 55 in ")]
    [InlineData("Loop.c", "\n10000\n")]
    [InlineData("Noel.c", "Noel's RetroLab Benchmark\n..........\n500500\n")]
    [InlineData("sieve.c", "10 iterations\n\n1899 primes\n")]
    public void Samples(string sample, string expected)
    {
        string name = Path.GetFileNameWithoutExtension(sample).ToLowerInvariant();
        var m = Card(Sample(sample));
        Build(m, name);
        string text = Run(m, "/c/" + name);
        log.WriteLine(text);
        Assert.StartsWith(expected, text);
    }

    [Fact]
    public void Mandelbrot()
    {
        var m = Card(Sample("mandel.c"));
        Build(m, "mandel");
        string text = Run(m, "/c/mandel", 40_000_000_000);
        log.WriteLine(text);
        string[] rows = text.Split('\n');
        Assert.Equal(".......,,,,,,,,,,,,,,,,,,,,,'''''''''~~~==+%*O  ;;%=~~~~''''',,,,,,,,,.........", rows[1]);
        Assert.Equal(",,,,'                                                   %;+==~~'''',,,,,,,,,,,.", rows[12]);
        Assert.Matches(@"^\d+ ms$", rows[25]);
    }

    [Fact]
    public void Features()
    {
        var m = Card(TestPaths.Repo(Path.Combine("tests", "TestData", "C", "features.c")));
        Build(m, "features");
        string text = Run(m, "/c/features");
        log.WriteLine(text);
        Assert.Equal(
            "add 7\n" +
            "neg -3\n" +
            "nest 15\n" +
            "fold 17 18\n" +
            "scale 300000\n" +
            "upper AZ\n" +
            "count 10\n" +
            "sign -1 0 1\n" +
            "const hi ok\n" +
            "hex FF 001F 0186A0\n" +
            "mul 42 div 14 mod 2\n" +
            "ldiv 14285\n" +
            "while 9 28\n" +
            "buffer abcdefghijklmno\n" +
            "char c 100\n" +
            "total 5050\n" +
            "long neg -1\n" +
            "wrap -32768\n" +
            "compare 3\n" +
            "percent 100%\n" +
            "index pqrq qq\n" +
            "dec 255 65535 -1\n" +
            "shift -24 -4 -20\n" +
            "sdiv -14 -2 -14 42\n" +
            "wdiv 3 100\n" +
            "smul 132 -511\n", text);
    }

    [Fact]
    public void ArgumentsGoToMain()
    {
        var m = Card(Sample("Args.c"));
        Build(m, "args");
        Assert.Equal("Executable: /c/args\nArgument:   hello\n", Run(m, "/c/args hello"));
        Assert.Equal("Executable: /c/args\n", Run(m, "/c/args"));
    }

    [Fact]
    public void BlinkStopsOnAKey()
    {
        var m = Card(Sample("blink.c"));
        Build(m, "blink");
        m.Mark();
        m.Type("/c/blink\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(40_000_000);                  // about 3 s: the LED went on and off
        Assert.DoesNotContain("Stopped", m.Output[^40..]);
        m.Type("x");
        Assert.Contains("Stopped\n", m.WaitFor("/c $ ", 100_000_000).Replace("\r", ""));
    }

    [Theory]
    [InlineData("Tools/HexDump.c", "hexdump")]   // files: not yet
    [InlineData("Samples/pong.c", "pong")]       // the OLED: not yet
    public void WhatItCannotDoYetLeavesNoFile(string source, string name)
    {
        var m = Card(TestPaths.Repo(Path.Combine("Applets", "C", source)));
        string text = Run(m, "cca " + name, 8_000_000_000);
        log.WriteLine(text);
        Assert.Contains("Error: 0x0C", text);       // NotImplemented
        Assert.Contains("No output: " + name + ".asm", text);
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Name == name + ".asm");
    }
}
