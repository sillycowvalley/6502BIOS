namespace Hopper6502.IdeTests;

/// <summary>
/// Pasting into a console (ConsolePaste, BoardConsoles): a paste goes to the board the console
/// shows, and a clipboard the browser will not read gives a message, not a stopped page.
/// </summary>
public class ConsolePasteTests
{
    private sealed class RecordingLink : ISerialLink
    {
        public readonly List<byte> Written = new();
        public string PortName => "Web Serial";
        public event Action<byte[]>? Received { add { } remove { } }
        public bool IsOpen => true;
        public void Write(byte[] bytes) => Written.AddRange(bytes);
        public void Dispose() { }
    }

    private static Func<Task<string?>> Clipboard(string text) => () => Task.FromResult<string?>(text);

    private static Task<string?> Refusing() => throw new InvalidOperationException("NotAllowedError: Read permission denied.");

    [Fact]
    public async Task APasteWithYourBoardShowingGoesToTheSerialLinkNotTheEmulator()
    {
        var emulator = new List<byte>();
        var link = new RecordingLink();
        var consoles = new BoardConsoles(emulator.AddRange, link.Write, showingReal: () => true, installing: () => false);

        string? problem = await consoles.PasteAsync(Clipboard("ver\n"), extended: false);

        Assert.Null(problem);
        Assert.Equal(TerminalModel.PasteBytes("ver\n"), link.Written.ToArray());
        Assert.Empty(emulator);
    }

    [Fact]
    public async Task APasteWithTheEmulatedBoardShowingGoesToTheEmulator()
    {
        var emulator = new List<byte>();
        var link = new RecordingLink();
        var consoles = new BoardConsoles(emulator.AddRange, link.Write, showingReal: () => false, installing: () => false);

        await consoles.PasteAsync(Clipboard("ls"), extended: false);

        Assert.Equal("ls"u8.ToArray(), emulator.ToArray());
        Assert.Empty(link.Written);
    }

    [Fact]
    public async Task NothingGoesToYourBoardWhileAnInstallTypesForIt()
    {
        var emulator = new List<byte>();
        var link = new RecordingLink();
        var consoles = new BoardConsoles(emulator.AddRange, link.Write, showingReal: () => true, installing: () => true);

        await consoles.PasteAsync(Clipboard("ls"), extended: false);

        Assert.Empty(link.Written);
        Assert.Empty(emulator);
    }

    [Fact]
    public async Task ARefusedClipboardGivesTheMessageAndSendsNothing()
    {
        var emulator = new List<byte>();
        var link = new RecordingLink();
        var consoles = new BoardConsoles(emulator.AddRange, link.Write, showingReal: () => false, installing: () => false);

        string? problem = await consoles.PasteAsync(Refusing, extended: false);

        Assert.Equal(ConsolePaste.Refused, problem);
        Assert.Empty(emulator);
        Assert.Empty(link.Written);
    }

    [Fact]
    public async Task ReadingGivesTheTextOrNothing()
    {
        Assert.Equal(("abc", null), await ConsolePaste.ReadAsync(Clipboard("abc")));
        Assert.Equal((null, null), await ConsolePaste.ReadAsync(null));
        Assert.Equal((null, ConsolePaste.Refused), await ConsolePaste.ReadAsync(Refusing));
    }
}
