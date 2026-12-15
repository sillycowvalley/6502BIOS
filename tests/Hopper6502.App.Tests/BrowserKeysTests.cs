namespace Hopper6502.IdeTests;

/// <summary>The keys the board page and the IDE in the browser leave to the browser (BrowserKeys).</summary>
public class BrowserKeysTests
{
    private const int None = 0, Ctrl = BrowserKeys.Ctrl, Shift = BrowserKeys.Shift, Alt = BrowserKeys.Alt;

    [Theory]
    [InlineData("F5", None)]
    [InlineData("F5", Ctrl)]
    [InlineData("F11", None)]
    [InlineData("F12", None)]
    [InlineData("KeyR", Ctrl | Shift)]
    [InlineData("KeyT", Ctrl)]
    [InlineData("KeyW", Ctrl)]
    [InlineData("KeyN", Ctrl)]
    [InlineData("Tab", Ctrl)]
    [InlineData("KeyI", Ctrl | Shift)]
    [InlineData("KeyJ", Ctrl | Shift)]
    [InlineData("Equal", Ctrl)]
    [InlineData("Minus", Ctrl)]
    [InlineData("Digit0", Ctrl)]
    [InlineData("ArrowLeft", Alt)]
    [InlineData("ArrowRight", Alt)]
    public void TheBrowsersKeysPassFromTheConsole(string code, int modifiers) => Assert.True(BrowserKeys.BoardPagePasses(code, modifiers, consoleFocused: true));

    [Theory]
    [InlineData("ArrowUp", None)]
    [InlineData("ArrowLeft", None)]
    [InlineData("Home", None)]
    [InlineData("End", None)]
    [InlineData("PageUp", None)]
    [InlineData("Delete", None)]
    [InlineData("Insert", None)]
    [InlineData("Escape", None)]
    [InlineData("Tab", None)]
    [InlineData("F1", None)]
    [InlineData("F2", None)]
    [InlineData("F3", None)]
    [InlineData("KeyC", Ctrl)]
    [InlineData("KeyK", Ctrl)]
    [InlineData("KeyQ", Ctrl)]
    [InlineData("KeyR", Ctrl)]
    [InlineData("KeyL", Ctrl)]
    [InlineData("KeyA", None)]
    [InlineData("Enter", None)]
    public void TheProgramsKeysStayWithTheConsole(string code, int modifiers) => Assert.False(BrowserKeys.BoardPagePasses(code, modifiers, consoleFocused: true));

    [Fact]
    public void EveryKeyPassesWhenTheConsoleHasNoFocus()
    {
        Assert.True(BrowserKeys.BoardPagePasses("KeyR", Ctrl, consoleFocused: false));         // EDIT's only while the console has the focus
        Assert.True(BrowserKeys.BoardPagePasses("ArrowUp", None, consoleFocused: false));
        Assert.True(BrowserKeys.BoardPagePasses("KeyA", None, consoleFocused: false));
    }

    [Theory]
    [InlineData("F5", None)]
    [InlineData("F5", Ctrl)]
    [InlineData("F11", None)]
    [InlineData("F11", Shift)]
    [InlineData("F12", None)]
    [InlineData("KeyR", Ctrl)]
    [InlineData("KeyN", Ctrl)]
    [InlineData("KeyL", Ctrl)]
    [InlineData("Tab", Ctrl)]
    public void TheIdeKeepsItsOwnShortcuts(string code, int modifiers) => Assert.False(BrowserKeys.IdePasses(code, modifiers));

    [Theory]
    [InlineData("F4", None)]
    [InlineData("F8", None)]
    [InlineData("KeyI", Ctrl | Shift)]
    [InlineData("KeyT", Ctrl)]
    [InlineData("KeyW", Ctrl)]
    [InlineData("Equal", Ctrl)]
    [InlineData("Minus", Ctrl)]
    [InlineData("Digit0", Ctrl)]
    [InlineData("ArrowLeft", Alt)]
    public void TheIdeLeavesTheRestToTheBrowser(string code, int modifiers) => Assert.True(BrowserKeys.IdePasses(code, modifiers));

    [Theory]
    [InlineData("KeyA", None)]
    [InlineData("ArrowUp", None)]
    [InlineData("KeyS", Ctrl)]
    public void TheIdeKeepsTyping(string code, int modifiers) => Assert.False(BrowserKeys.IdePasses(code, modifiers));
}
