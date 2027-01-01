using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.IdeTests;

/// <summary>The board without the window: its settings, defines and session.</summary>
public class BoardSettingsTests
{
    [Fact]
    public void SettingsKeepTheBoardTheClockAndTheCard()
    {
        var settings = new AppSettings { V2ClockMHz = 8, CardPath = "card.img", V2FastJumper = false };
        var back = AppSettings.FromJson(settings.ToJson());
        Assert.Equal(8, back.V2ClockMHz);
        Assert.False(back.V2FastJumperFitted);
        Assert.True(new AppSettings { V2FastJumper = false }.V2FastJumperFitted);   // 14 MHz: always fitted
        Assert.Equal(8_000_000, back.V2ClockHz);
        Assert.Equal("card.img", back.CardFile);

        var defaults = AppSettings.FromJson("{ \"V2ClockMHz\": 11 }");
        Assert.Equal(14, defaults.V2ClockMHz);
        Assert.EndsWith("CF.img", defaults.CardFile);
    }

    [Fact]
    public void EachClockHasItsDefines()
    {
        Assert.Equal(AssemblerOptions.HopperSbcV2Defines, new AppSettings().BoardDefines);
        Assert.Equal(new[] { "CPU_14MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings().BoardDefines);
        Assert.Equal(new[] { "CPU_8MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings { V2ClockMHz = 8 }.BoardDefines);
        Assert.Equal(new[] { "CPU_10MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings { V2ClockMHz = 10 }.BoardDefines);
        Assert.Equal(new[] { "CPU_16MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings { V2ClockMHz = 16 }.BoardDefines);
        Assert.Equal(16_000_000, AppSettings.FromJson(new AppSettings { V2ClockMHz = 16 }.ToJson()).V2ClockHz);
        Assert.Equal(10_000_000, new AppSettings { V2ClockMHz = 10 }.V2ClockHz);
        Assert.True(new AppSettings { V2ClockMHz = 10, V2FastJumper = false }.V2FastJumperFitted);   // fitted above 8 MHz
    }

    /// <summary>The IDE in the browser runs at 16 MHz: on a first visit, and once for settings kept from before; a later choice stays.</summary>
    [Fact]
    public void TheBrowserRunsAt16MHzUntilAnotherClockIsChosen()
    {
        Assert.Equal(16, AppSettings.ForBrowser(null).V2ClockMHz);
        Assert.Equal(16, AppSettings.ForBrowser("{ \"V2ClockMHz\": 14 }").V2ClockMHz);
        Assert.Equal(8, AppSettings.ForBrowser("{ \"V2ClockMHz\": 8 }").V2ClockMHz);
        var chosen = AppSettings.ForBrowser(null);
        chosen.V2ClockMHz = 14;
        Assert.Equal(14, AppSettings.ForBrowser(chosen.ToJson()).V2ClockMHz);
        Assert.Equal(14, new AppSettings().V2ClockMHz);              // Windows: the board's own can
    }

    [Fact]
    public void TheV2SessionDescribesItself()
    {
        using var v2 = new EmulatorSession();
        Assert.Equal("Hopper 6502 SBC v2", v2.BoardName);
        Assert.Equal(HopperSbcV2.FastClockHz, v2.ClockHz);
        Assert.Equal(115200, v2.BaudRate);
        Assert.Equal(65536, v2.CardSectors);
        Assert.Equal(0xE000, v2.RomStart);
        Assert.True(v2.DiskNeedsFormat);                             // a blank card
        Assert.True(v2.FastJumper);
        using var open = new EmulatorSession(clockHz: 8_000_000, fastJumper: false);
        Assert.Equal(8_000_000, open.ClockHz);
        Assert.False(open.FastJumper);
    }

    /// <summary>Settings saved when the IDE still had a Debug → Board menu load; what it no longer has is dropped.</summary>
    [Fact]
    public void OldSettingsWithABoardAndAFlashStillLoad()
    {
        var old = AppSettings.FromJson("{ \"Board\": \"V3\", \"FlashPath\": \"Flash.bin\", \"V2ClockMHz\": 8, \"CardPath\": \"card.img\" }");
        Assert.Equal(8, old.V2ClockMHz);
        Assert.Equal("card.img", old.CardFile);
        Assert.DoesNotContain("\"Board\"", old.ToJson());
        Assert.DoesNotContain("FlashPath", old.ToJson());
    }

    [Fact]
    public void TheCardImageIsCreatedLoadedAndSavedWhenWritten()
    {
        string path = Path.Combine(TestPaths.TempFolder(), "Cards", "CF.img");
        EmulatorSession.CreateCardImage(path, sectors: 128);
        Assert.Equal(128 * 512, new FileInfo(path).Length);

        // the v2 test program writes sector 1; stopping saves the card
        var rom = Assembler.Assemble(TestPaths.TestData("BoardV2/CfTest.asm"),
            new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcV2Defines) });
        Assert.True(rom.Success, string.Join("\n", rom.Messages));
        using (var session = new EmulatorSession())
        {
            session.LoadRom(rom.Image, rom.Origin);
            session.LoadCard(path);
            Assert.Equal(128, session.CardSectors);
            Assert.False(session.SaveCard(path));                    // nothing written yet: the file is left alone
            session.Reset();
            Assert.Equal(StopReason.Halted, session.RunForCycles(14_000_000));
            Assert.EndsWith("CF sector 1 write and read: OK\n", Encoding.ASCII.GetString(session.TakeOutput().ToArray()));
            Assert.Equal(0x5A, session.ReadCardSector(1)[256]);         // byte 256 is 0 xor 0x5A
            Assert.True(session.SaveCard(path));
        }
        byte[] image = File.ReadAllBytes(path);
        Assert.Equal(0xA5, image[512]);
        Assert.Equal(0x5A, image[512 + 256]);
    }

    [Fact]
    public void DarkModeIsTheDefaultAndALightChoiceIsKept()
    {
        Assert.True(new AppSettings().DarkMode);
        Assert.True(AppSettings.FromJson("{ }").DarkMode);                                    // no setting yet
        Assert.False(AppSettings.FromJson(new AppSettings { DarkMode = false }.ToJson()).DarkMode);
    }
}
