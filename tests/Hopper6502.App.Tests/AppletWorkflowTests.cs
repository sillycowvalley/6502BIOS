using System.Text;

namespace Hopper6502.IdeTests;

/// <summary>
/// The applet toolchains end to end on the emulated board, as the IDE drives them: the tools are
/// uploaded with HEX, the samples copied to the EEPROM with RECEIVE (Copy File to Board), then
/// compiled or assembled on the board and run.
/// </summary>
public class AppletWorkflowTests
{
    private sealed class Shell : IDisposable
    {
        private readonly StringBuilder output = new();
        private bool formatted;

        public Shell(string which)
        {
            var bios = TestPaths.BuildBios(which);
            Session = new EmulatorSession(BoardConfig.RamFor(bios.Origin));
            Session.LoadRom(bios.Image, bios.Origin);
            Session.EraseEeprom();
            Session.Reset();
            Pump(() => output.ToString().EndsWith("> ", StringComparison.Ordinal), 80_000_000);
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
            throw new TimeoutException($"Not done after {maxCycles / 8e6:0} emulated seconds. Output:\n{Tail()}");
        }

        private string Tail() { string all = output.ToString(); return all.Length > 1500 ? all[^1500..] : all; }

        private void Script(AppletUploader uploader)
        {
            Session.Send("\r");
            Pump(() => uploader.Finished, 2_000_000_000, uploader);
            Assert.True(uploader.Stage == UploadStage.Running, $"{uploader.RunCommand}: {uploader.FailureText}\n{Tail()}");
            formatted = true;
        }

        /// <summary>Uploads an applet from Applets/ as NAME.COM (it runs once with no arguments).</summary>
        public void Install(string relative, string name)
        {
            var result = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", relative), p => File.Exists(p) ? File.ReadAllText(p) : null);
            Assert.True(result.Success, string.Join("\n", result.Messages));
            Script(new AppletUploader(name, result.ToIntelHex(), formatFirst: !formatted));
            Pump(() => output.ToString().EndsWith("> ", StringComparison.Ordinal), 400_000_000);
        }

        /// <summary>Copies a file from Applets/ to the EEPROM, as Tools → Copy File to Board does.</summary>
        public void Copy(string relative, string boardName)
        {
            var receive = BuildService.Build(Path.Combine(TestPaths.Root, "Applets", "Tools", "receive.asm"), p => File.Exists(p) ? File.ReadAllText(p) : null);
            byte[] bytes = File.ReadAllBytes(Path.Combine(TestPaths.Root, "Applets", relative));
            var u = new AppletUploader("RECEIVE", receive.ToIntelHex(), formatFirst: !formatted, arguments: boardName,
                payload: AppletUploader.ReceivePayload(bytes));
            Script(u);
            Assert.Contains($"SAVED 0x{bytes.Length:X4} BYTES", u.ResultText);
        }

        /// <summary>Types a command at the prompt and returns what it printed before the next prompt.</summary>
        public string Run(string command, long maxCycles = 800_000_000)
        {
            int start = output.Length;
            Session.Send(command + "\r");
            Pump(() => output.Length > start + command.Length + 2 && output.ToString().EndsWith("> ", StringComparison.Ordinal), maxCycles);
            return output.ToString()[start..];
        }

        /// <summary>Types a command, waits for a prompt from it, types more, and returns everything up to the BIOS prompt.</summary>
        public string Interact(string command, string waitFor, string input, long maxCycles = 800_000_000)
        {
            int start = output.Length;
            Session.Send(command + "\r");
            Pump(() => output.ToString().IndexOf(waitFor, start, StringComparison.Ordinal) >= 0, maxCycles);
            Session.Send(input);
            Pump(() => output.ToString().EndsWith("> ", StringComparison.Ordinal), maxCycles);
            return output.ToString()[start..];
        }

        public void Dispose() => Session.Dispose();
    }

    [Theory]
    [InlineData("old")]
    [InlineData("new")]
    public void CCompilesAndRunsTheSamples(string bios)
    {
        using var shell = new Shell(bios);
        shell.Install("C/CC.asm", "CC");
        var samples = new (string File, string Run, string Expected)[]
        {
            ("hello.c", "HELLO", "Hello World!"),
            ("Fibo.c", "FIBO", "Fibo(10) = 55"),
            ("Func.c", "FUNC", "Fibo(12)=144"),
            ("Loop.c", "LOOP", "10000"),
            ("if.c", "IF", "+"),
            ("Test.c", "TEST", "... ... ..."),
            ("Noel.c", "NOEL", "500500"),
            ("Args.c", "ARGS HELLO", "Argument:   HELLO"),
        };
        var failures = new List<string>();
        foreach (var (file, run, expected) in samples)
        {
            string board = AppletUploader.BoardFileName(file);
            shell.Copy(Path.Combine("C", "Samples", file), board);
            string compiled = shell.Run("CC " + board.Split('.')[0], 1_600_000_000);
            if (!compiled.Contains("Saved", StringComparison.Ordinal)) { failures.Add($"CC {file}: {compiled.Trim()}"); continue; }
            string ran = shell.Run(run);
            if (!ran.Contains(expected, StringComparison.Ordinal)) failures.Add($"{run}: expected '{expected}', got: {ran.Trim()}");
        }
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    [Theory]
    [InlineData("old")]
    [InlineData("new")]
    public void VasmAssemblesAndVmRunsTheSamples(string bios)
    {
        using var shell = new Shell(bios);
        shell.Install("VM/vasm.asm", "VASM");
        shell.Install("VM/VM.asm", "VM");
        var samples = new (string File, string Run, string Expected)[]
        {
            ("Hello.vma", "VM HELLO", "Hello, World!"),
            ("noel.vma", "VM NOEL", "500500"),
            ("test.vma", "VM TEST GREETINGS", "GREETINGS"),
            ("Hello.vma", "HELLO", "Hello, World!"),    // the BIOS runs NAME.BIN through VM by itself
        };
        var failures = new List<string>();
        foreach (var (file, run, expected) in samples)
        {
            string board = AppletUploader.BoardFileName(file);
            shell.Copy(Path.Combine("VM", "Samples", file), board);
            string assembled = shell.Run("VASM " + board.Split('.')[0]);
            if (!assembled.Contains("Created", StringComparison.Ordinal)) { failures.Add($"VASM {file}: {assembled.Trim()}"); continue; }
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

    [Theory]
    [InlineData("old")]
    [InlineData("new")]
    public void TheCToolsCompileAndRun(string bios)
    {
        using var shell = new Shell(bios);
        shell.Install("C/CC.asm", "CC");
        foreach (string tool in new[] { "Type.c", "HexDump.c", "Capture.c", "ZP.c" })
        {
            string board = AppletUploader.BoardFileName(tool);
            shell.Copy(Path.Combine("C", "Tools", tool), board);
            string compiled = shell.Run("CC " + board.Split('.')[0], 1_600_000_000);
            Assert.True(compiled.Contains("Saved", StringComparison.Ordinal), $"CC {tool}: {compiled.Trim()}");
        }
        shell.Copy(Path.Combine("C", "Samples", "hello.c"), "HELLO.C");
        var failures = new List<string>();
        Check(failures, "TYPE HELLO.C", shell.Run("TYPE HELLO.C"), "printf(\"Hello World!\\n\");");
        Check(failures, "HEXDUMP HELLO.C", shell.Run("HEXDUMP HELLO.C"), "0000: 76 6F 69 64");  // "void" (CC's %x is upper case)
        Check(failures, "CAPTURE NOTE.TXT", shell.Interact("CAPTURE NOTE.TXT", "Capturing:", "ABC\rDEF\x1A"), "Saved 7 bytes to NOTE.TXT");
        Check(failures, "TYPE NOTE.TXT", shell.Run("TYPE NOTE.TXT"), "ABC\nDEF");
        Check(failures, "ZP", shell.Run("ZP"), "00F0: ");
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    [Theory]
    [InlineData("old")]
    [InlineData("new")]
    public void TheVmToolsAssembleAndRun(string bios)
    {
        using var shell = new Shell(bios);
        shell.Install("VM/vasm.asm", "VASM");
        shell.Install("VM/VM.asm", "VM");
        foreach (string tool in new[] { "Type.VMA", "HexDump.VMA", "Capture.VMA", "ZP.VMA" })
        {
            string board = AppletUploader.BoardFileName(tool);
            shell.Copy(Path.Combine("VM", "Tools", tool), board);
            string assembled = shell.Run("VASM " + board.Split('.')[0]);
            Assert.True(assembled.Contains("Created", StringComparison.Ordinal), $"VASM {tool}: {assembled.Trim()}");
        }
        shell.Copy(Path.Combine("C", "Samples", "hello.c"), "HELLO.C");
        var failures = new List<string>();
        Check(failures, "VM TYPE HELLO.C", shell.Run("VM TYPE HELLO.C"), "printf(\"Hello World!\\n\");");
        Check(failures, "VM HEXDUMP HELLO.C", shell.Run("VM HEXDUMP HELLO.C"), "76 6F 69 64");
        Check(failures, "VM CAPTURE NOTE.TXT", shell.Interact("VM CAPTURE NOTE.TXT", "Ctrl+Z", "ABC\rDEF\x1A"), "> ");
        Check(failures, "VM TYPE NOTE.TXT", shell.Run("VM TYPE NOTE.TXT"), "DEF");
        Check(failures, "VM ZP", shell.Run("VM ZP"), "F0");
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }
}
