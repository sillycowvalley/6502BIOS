using System.Text;

namespace Hopper6502.IdeTests;

/// <summary>
/// The applet toolchains end to end on the emulated board, as the IDE drives them: the tools are
/// uploaded with hex, the samples copied to the card with receive (Copy File to Board), then
/// compiled or assembled on the board and run.
/// </summary>
public class AppletWorkflowTests
{
    private sealed class Shell : IDisposable
    {
        private readonly StringBuilder output = new();
        private bool formatted;

        public Shell()
        {
            var bios = TestPaths.BuildBios();
            Session = new EmulatorSession();
            Session.LoadRom(bios.Image, bios.Origin);
            Session.Reset();
            Pump(() => output.ToString().EndsWith("$ ", StringComparison.Ordinal), 80_000_000);
        }

        public EmulatorSession Session { get; }

        private void Pump(Func<bool> done, long maxCycles, AppletUploader? uploader = null)
        {
            for (long ran = 0; ran < maxCycles; ran += 80_000)
            {
                Session.RunForCycles(80_000);
                string text = Encoding.ASCII.GetString(Session.TakeOutput().ToArray());
                output.Append(text);
                if (uploader?.OnOutput(text) is { } reply) Session.Send(reply);
                if (done()) return;
            }
            throw new TimeoutException($"Not done after {maxCycles / (double)HopperSbcV2.FastClockHz:0} emulated seconds. Output:\n{Tail()}");
        }

        private string Tail() { string all = output.ToString(); return all.Length > 1500 ? all[^1500..] : all; }

        private void Script(AppletUploader uploader)
        {
            Session.Send("\r");
            Pump(() => uploader.Finished, 2_000_000_000, uploader);
            Assert.True(uploader.Stage == UploadStage.Running, $"{uploader.RunCommand}: {uploader.FailureText}\n{Tail()}");
            formatted = true;
        }

        /// <summary>Uploads an applet from Applets/ under its name (it runs once with no arguments).</summary>
        public void Install(string relative, string name)
        {
            var result = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", relative), p => File.Exists(p) ? File.ReadAllText(p) : null);
            Assert.True(result.Success, string.Join("\n", result.Messages));
            Script(new AppletUploader(name, result.ToIntelHex(), formatFirst: !formatted));
            Pump(() => output.ToString().EndsWith("$ ", StringComparison.Ordinal), 400_000_000);
            for (int i = 0; i < result.Overlays.Count; i++)
                if (result.Overlays[i].Size > 0) Send(result.Overlays[i].Image, $"/{name}.{i + 1:D3}");
        }

        /// <summary>Copies a file from Applets/ to the card, as Tools → Copy File to Board does.</summary>
        public void Copy(string relative, string boardName) =>
            Send(File.ReadAllBytes(Path.Combine(TestPaths.Root, "Applets", relative)), boardName);

        private void Send(byte[] bytes, string boardName)
        {
            var receive = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"), p => File.Exists(p) ? File.ReadAllText(p) : null);
            var u = new AppletUploader("receive", receive.ToIntelHex(), formatFirst: !formatted, arguments: boardName,
                payload: AppletUploader.ReceivePayload(bytes));
            Script(u);
            Assert.Contains($"saved 0x{bytes.Length:X4} bytes", u.ResultText);
        }

        /// <summary>Types a command at the prompt and returns what it printed before the next prompt.</summary>
        public string Run(string command, long maxCycles = 800_000_000)
        {
            int start = output.Length;
            Session.Send(command + "\r");
            Pump(() => output.Length > start + command.Length + 2 && output.ToString().EndsWith("$ ", StringComparison.Ordinal), maxCycles);
            return output.ToString()[start..];
        }

        /// <summary>
        /// Types a command that chains to others (cc chains to cc2, cc2 to asm) and returns what they
        /// printed, up to the last prompt: a prompt with a chained line after it is not the last.
        /// </summary>
        public string RunChained(string command, long maxCycles = 1_600_000_000)
        {
            int start = output.Length;
            int quiet = 0;
            Session.Send(command + "\r");
            Pump(() =>
            {
                string text = output.ToString()[start..];
                if (!text.EndsWith("$ ", StringComparison.Ordinal)) { quiet = 0; return false; }
                return ++quiet > 25;            // 2M cycles with nothing after the prompt
            }, maxCycles);
            return output.ToString()[start..];
        }

        /// <summary>cc and asm in /bin and the C runtime in /usr/include/c, as Install /bin and Install /usr leave them.</summary>
        public void InstallC()
        {
            Install("C/CC.asm", "cc");
            Install("C/CC2.asm", "cc2");
            Install("Asm/asm.asm", "asm");
            Install(Path.Combine("Commands", "mkdir.asm"), "mkdir");
            foreach (string folder in new[] { "/usr", "/usr/include", "/usr/include/c" }) Run("mkdir " + folder);
            foreach (string unit in new[] { "CRuntime.asm", "CZP.asm", "COled.asm", "CMath.asm", "CPrint.asm", "CIo.asm", "CFile.asm" })
                Copy(Path.Combine("C", "Runtime", unit), "/usr/include/c/" + unit.ToLowerInvariant());
        }

        /// <summary>Types a command, waits for a prompt from it, types more, and returns everything up to the BIOS prompt.</summary>
        public string Interact(string command, string waitFor, string input, long maxCycles = 800_000_000)
        {
            int start = output.Length;
            Session.Send(command + "\r");
            Pump(() => output.ToString().IndexOf(waitFor, start, StringComparison.Ordinal) >= 0, maxCycles);
            Session.Send(input);
            Pump(() => output.ToString().EndsWith("$ ", StringComparison.Ordinal), maxCycles);
            return output.ToString()[start..];
        }

        public void Dispose() => Session.Dispose();
    }

    [Fact]
    public void FilesGoIntoADeepFolderOneAfterAnother()
    {
        // as on the real board: Send File to SBC twice into /usr/src/vasm
        using var shell = new Shell();
        shell.Install(Path.Combine("Commands", "mkdir.asm"), "mkdir");
        shell.Install(Path.Combine("Commands", "ls.asm"), "ls");
        foreach (string folder in new[] { "/usr", "/usr/src", "/usr/src/vasm" }) shell.Run("mkdir " + folder);
        shell.Copy(Path.Combine("VM", "Tools", "Type.VMA"), "/usr/src/vasm/type.vma");
        shell.Copy(Path.Combine("VM", "Tools", "ZP.VMA"), "/usr/src/vasm/zp.vma");
        string listing = shell.Run("ls /usr/src/vasm");
        Assert.Contains("type.vma", listing);
        Assert.Contains("zp.vma", listing);
    }

    [Fact]
    public void CCompilesAndRunsTheSamples()
    {
        using var shell = new Shell();
        shell.InstallC();
        var samples = new (string File, string Run, string Expected)[]
        {
            ("hello.c", "hello", "Hello World!"),
            ("Fibo.c", "fibo", "Fibo (16) = 987"),
            ("Func.c", "func", "Fibo(12)=144"),
            ("Loop.c", "loop", "10000"),
            ("if.c", "if", "+"),
            ("Test.c", "test", "... ... ..."),
            ("Noel.c", "noel", "500500"),
            ("Args.c", "args HELLO", "Argument:   HELLO"),
        };
        var failures = new List<string>();
        foreach (var (file, run, expected) in samples)
        {
            string board = AppletUploader.BoardFileName(file).ToLowerInvariant();
            shell.Copy(Path.Combine("C", "Samples", file), board);
            string compiled = shell.RunChained("cc " + board.Split('.')[0]);
            if (!compiled.Contains(" bytes", StringComparison.Ordinal)) { failures.Add($"cc {file}: {compiled.Trim()}"); continue; }
            string ran = shell.Run(run);
            if (!ran.Contains(expected, StringComparison.Ordinal)) failures.Add($"{run}: expected '{expected}', got: {ran.Trim()}");
        }
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    [Fact]
    public void VasmAssemblesAndVmRunsTheSamples()
    {
        using var shell = new Shell();
        shell.Install("VM/vasm.asm", "vasm");
        shell.Install("VM/VM.asm", "vm");
        var samples = new (string File, string Run, string Expected)[]
        {
            ("Hello.vma", "vm hello", "Hello, World!"),
            ("noel.vma", "vm noel", "500500"),
            ("test.vma", "vm test GREETINGS", "GREETINGS"),
            ("Hello.vma", "hello", "Hello, World!"),    // the BIOS runs a VM program through vm by itself
        };
        var failures = new List<string>();
        foreach (var (file, run, expected) in samples)
        {
            string board = AppletUploader.BoardFileName(file).ToLowerInvariant();
            shell.Copy(Path.Combine("VM", "Samples", file), board);
            string assembled = shell.Run("vasm " + board.Split('.')[0]);
            if (!assembled.Contains("Created", StringComparison.Ordinal)) { failures.Add($"vasm {file}: {assembled.Trim()}"); continue; }
            string ran = shell.Run(run, 400_000_000);
            if (!ran.Contains(expected, StringComparison.Ordinal)) failures.Add($"{run}: expected '{expected}', got: {ran.Trim()}");
        }
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    /// <summary>Checks a list of results, reporting every failure at once.</summary>
    private static void Check(List<string> failures, string what, string got, string expected)
    {
        if (!got.Contains(expected, StringComparison.Ordinal)) failures.Add($"{what}: expected '{expected}', got: {got.Trim()}");
    }

    [Fact]
    public void TheCToolsCompileAndRun()
    {
        using var shell = new Shell();
        shell.InstallC();
        foreach (string tool in new[] { "Type.c", "HexDump.c", "Capture.c", "ZP.c" })
        {
            string board = AppletUploader.BoardFileName(tool).ToLowerInvariant();
            shell.Copy(Path.Combine("C", "Tools", tool), board);
            string compiled = shell.RunChained("cc " + board.Split('.')[0]);
            Assert.True(compiled.Contains(" bytes", StringComparison.Ordinal), $"cc {tool}: {compiled.Trim()}");
        }
        shell.Copy(Path.Combine("C", "Samples", "hello.c"), "hello.c");
        var failures = new List<string>();
        Check(failures, "type hello.c", shell.Run("type hello.c"), "printf(\"Hello World!\\n\");");
        Check(failures, "hexdump hello.c", shell.Run("hexdump hello.c"), "0000: 76 6F 69 64");  // "void" (cc's %x is upper case)
        Check(failures, "capture note.txt", shell.Interact("capture note.txt", "Capturing:", "ABC\rDEF\x1A"), "Saved 7 bytes to note.txt");
        Check(failures, "type note.txt", shell.Run("type note.txt"), "ABC\nDEF");
        Check(failures, "zp", shell.Run("zp"), "00F0: ");
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    [Fact]
    public void TheVmToolsAssembleAndRun()
    {
        using var shell = new Shell();
        shell.Install("VM/vasm.asm", "vasm");
        shell.Install("VM/VM.asm", "vm");
        foreach (string tool in new[] { "Type.VMA", "HexDump.VMA", "Capture.VMA", "ZP.VMA" })
        {
            string board = AppletUploader.BoardFileName(tool).ToLowerInvariant();
            shell.Copy(Path.Combine("VM", "Tools", tool), board);
            string assembled = shell.Run("vasm " + board.Split('.')[0]);
            Assert.True(assembled.Contains("Created", StringComparison.Ordinal), $"vasm {tool}: {assembled.Trim()}");
        }
        shell.Copy(Path.Combine("C", "Samples", "hello.c"), "hello.c");
        var failures = new List<string>();
        Check(failures, "vm type hello.c", shell.Run("vm type hello.c"), "printf(\"Hello World!\\n\");");
        Check(failures, "vm hexdump hello.c", shell.Run("vm hexdump hello.c"), "76 6F 69 64");
        Check(failures, "vm capture note.txt", shell.Interact("vm capture note.txt", "Ctrl+Z", "ABC\rDEF\x1A"), "$ ");
        Check(failures, "vm type note.txt", shell.Run("vm type note.txt"), "DEF");
        Check(failures, "vm zp", shell.Run("vm zp"), "F0");
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }
}
