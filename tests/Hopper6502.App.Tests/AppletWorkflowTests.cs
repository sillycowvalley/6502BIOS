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

        public Shell()
        {
            var bios = TestPaths.BuildBios();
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

        public void Dispose() => Session.Dispose();
    }

    [Fact]
    public void CCompilesAndRunsTheSamples()
    {
        using var shell = new Shell();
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

    [Fact]
    public void VasmAssemblesAndVmRunsTheSamples()
    {
        using var shell = new Shell();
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
}
