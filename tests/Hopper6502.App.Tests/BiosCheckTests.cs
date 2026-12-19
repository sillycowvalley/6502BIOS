using System.Text;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;

namespace Hopper6502.IdeTests;

/// <summary>
/// Before Install /bin and Install /usr on a real v2 board, the IDE installs and runs ver to learn
/// the board's BIOS version (<see cref="BiosCheck"/>): an older BIOS than the repository's stops the
/// install with what to burn. Here the board is an emulated v2 board; an old one has its banner
/// text changed to 1.7.
/// </summary>
public class BiosCheckTests
{
    private static string Repository => BiosVersion.OfRepository()!;

    private static string VerHex()
    {
        var ver = BuildService.Build(RomImage.FindApplet(Path.Combine("Commands", "ver.asm"))!, HostFiles.TryReadText);
        Assert.True(ver.Success);
        return ver.ToIntelHex();
    }

    /// <summary>The repository's BIOS, its banner's version changed to 1.7 when old.</summary>
    private static (byte[] Image, int Origin) Bios(bool old)
    {
        var bios = BuildService.Build(RomImage.FindDefaultBios()!, HostFiles.TryReadText);
        Assert.True(bios.Success);
        byte[] image = (byte[])bios.Image.Clone();
        if (old)
        {
            byte[] banner = Encoding.ASCII.GetBytes($"system ready {Repository}\n");
            int at = image.AsSpan().IndexOf(banner);
            Assert.True(at >= 0);
            byte[] older = Encoding.ASCII.GetBytes("system ready 1.7\n");
            Array.Clear(image, at, banner.Length);
            older.CopyTo(image, at);
        }
        return (image, bios.Origin);
    }

    private static BiosCheck Check(bool old)
    {
        using var board = new Board(ownThread: false);
        var (image, origin) = Bios(old);
        board.Session.LoadRom(image, origin);
        board.Session.FillCard(Array.Empty<BinProgram>());
        board.Session.Reset();
        board.BootToPrompt();
        var check = new BiosCheck(VerHex(), Repository);
        board.Session.Send(check.Start());
        long cycles = 0;
        while (check.Running)
        {
            board.Session.RunForCycles(20_000);
            cycles += 20_000;
            Assert.True(cycles < 400_000_000, "The check did not finish.\n" + board.Terminal.ScreenText());
            var bytes = board.Session.TakeOutput();
            board.Terminal.Feed(bytes);
            foreach (byte b in bytes)
            {
                byte[] reply = check.OnReceived(b);
                if (reply.Length > 0) board.Session.Send(reply);
            }
        }
        return check;
    }

    [Fact]
    public void TheRepositorysBiosPasses()
    {
        var check = Check(old: false);
        Assert.Null(check.Problem);
        Assert.True(check.Passed);
        Assert.Equal(Repository, check.BoardVersion);
    }

    [Fact]
    public void AnOlderBiosStopsTheInstall()
    {
        var check = Check(old: true);
        Assert.False(check.Passed);
        Assert.Equal("1.7", check.BoardVersion);
        Assert.Equal($"The board has BIOS 1.7; these programs need {Repository}. Burn hopper-bios-14mhz.bin (board page) first.", check.Problem);
    }

    [Theory]
    [InlineData("1.7", "1.11", true)]
    [InlineData("1.10", "1.11", true)]
    [InlineData("1.11", "1.11", false)]
    [InlineData("1.12", "1.11", false)]
    [InlineData("2.0", "1.11", false)]
    [InlineData("0.9", "1.0", true)]
    public void VersionsCompareAsNumbers(string a, string b, bool older) => Assert.Equal(older, BiosCheck.IsOlder(a, b));

    /// <summary>
    /// The Real Board Console's Install /usr on a board with BIOS 1.7 (an emulated one behind a
    /// serial link): ver runs, the status says what to burn, and nothing is installed.
    /// </summary>
    [AvaloniaFact]
    public void TheRealBoardConsoleRefusesAnOlderBios()
    {
        SavedSettings.Detached = true;
        SavedSettings.Current = new AppSettings
        {
            Board = Hopper6502.Emu.BoardModel.V2,
            FullSpeed = true,
            CardPath = Path.Combine(TestPaths.TempFolder(), "CF.img"),
            FlashPath = Path.Combine(TestPaths.TempFolder(), "Flash.bin"),
        };
        var host = new MainWindow(Array.Empty<string>());
        host.Show();
        var window = host.View;
        var (image, origin) = Bios(old: true);
        var board = new EmulatorSession(Hopper6502.Emu.BoardModel.V2, ownThread: true);
        string card = Path.Combine(TestPaths.TempFolder(), "Board.img");
        EmulatorSession.CreateCardImage(card, sectors: 4096);
        board.LoadRom(image, origin);
        board.LoadCard(card);
        board.FillCard(new List<BinProgram>());
        board.FullSpeed = true;
        var link = new EmulatedBoardLink(board);
        try
        {
            window.ShowRealBoard(true);
            var panel = window.RealBoardForTest;
            panel.ConnectForTest(link);
            board.Reset();
            board.Run();
            Pump(() => panel.Terminal.Model.ScreenText().Contains("system ready 1.7"));
            link.Write(new byte[] { 0x0D });
            Pump(() => panel.Terminal.Model.ScreenText().Split('\n').Count(l => l.TrimEnd() == "/ $") == 2);

            panel.InstallUsrForTest();
            Pump(() => panel.Status.StartsWith("The board has BIOS", StringComparison.Ordinal), () => "Status: " + panel.Status + "\n" + panel.Terminal.Model.ScreenText());
            Assert.Equal($"The board has BIOS 1.7; these programs need {Repository}. Burn hopper-bios-14mhz.bin (board page) first.", panel.Status);
            Pump(() => panel.Terminal.Model.AtPrompt());
            string screen = panel.Terminal.Model.ScreenText();
            Assert.Contains("BIOS 1.7", screen);
            Assert.DoesNotContain("mkdir", screen);                       // Install /usr did not start
        }
        finally
        {
            window.ShowRealBoard(false);
            window.Close();
            link.Dispose();
            board.Dispose();
        }
    }

    private static void Pump(Func<bool> done, Func<string>? what = null)
    {
        var until = DateTime.UtcNow.AddSeconds(120);
        while (DateTime.UtcNow < until)
        {
            Dispatcher.UIThread.RunJobs();
            if (done()) return;
            Thread.Sleep(5);
        }
        throw new TimeoutException("Not there. " + what?.Invoke());
    }
}
