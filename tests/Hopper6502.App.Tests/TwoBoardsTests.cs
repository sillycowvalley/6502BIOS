using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.IdeTests;

/// <summary>The IDE's board choice without the window: settings, defines, and the session on v2.</summary>
public class TwoBoardsTests
{
    [Fact]
    public void SettingsKeepTheBoardTheClockAndTheCard()
    {
        var settings = new AppSettings { Board = BoardModel.V2, V2ClockMHz = 8, CardPath = "card.img", V2FastJumper = false };
        var back = AppSettings.FromJson(settings.ToJson());
        Assert.Equal(BoardModel.V2, back.Board);
        Assert.Equal(8, back.V2ClockMHz);
        Assert.False(back.V2FastJumperFitted);
        Assert.True(new AppSettings { V2FastJumper = false }.V2FastJumperFitted);   // 14 MHz: always fitted
        Assert.Equal(8_000_000, back.V2ClockHz);
        Assert.Equal("card.img", back.CardFile);
        Assert.Contains("\"Board\": \"V2\"", settings.ToJson());

        var defaults = AppSettings.FromJson("{ \"V2ClockMHz\": 11 }");
        Assert.Equal(BoardModel.V2, defaults.Board);
        Assert.Equal(14, defaults.V2ClockMHz);
        Assert.EndsWith("CF.img", defaults.CardFile);
    }

    [Fact]
    public void EachBoardHasItsDefines()
    {
        Assert.Equal(AssemblerOptions.HopperSbcDefinesFor(2), new AppSettings().BoardDefines);        // v2 is the default
        Assert.Equal(AssemblerOptions.HopperSbcDefines, new AppSettings { Board = BoardModel.V1 }.BoardDefines);
        Assert.Equal(new[] { "CPU_14MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings { Board = BoardModel.V2 }.BoardDefines);
        Assert.Equal(new[] { "CPU_8MHZ", "W65C22_VIA", "UART_16C550" }, new AppSettings { Board = BoardModel.V2, V2ClockMHz = 8 }.BoardDefines);
    }

    [Fact]
    public void TheV2SessionDescribesItself()
    {
        using var v1 = new EmulatorSession(48);
        Assert.Equal(BoardModel.V1, v1.Model);
        Assert.Equal("Hopper 6502 SBC v1", v1.BoardName);
        Assert.True(v1.HasEeprom);
        Assert.False(v1.HasCard);
        Assert.Equal(57600, v1.BaudRate);
        Assert.Equal(0, v1.CardSectors);

        using var v2 = new EmulatorSession(BoardModel.V2);
        Assert.Equal("Hopper 6502 SBC v2", v2.BoardName);
        Assert.Equal(14_000_000, v2.ClockHz);
        Assert.False(v2.HasEeprom);
        Assert.True(v2.HasCard);
        Assert.Equal(115200, v2.BaudRate);
        Assert.Equal(65536, v2.CardSectors);
        Assert.Equal(0xE000, v2.RomStart);
        Assert.False(v2.EepromIsBlank);
        Assert.Throws<InvalidOperationException>(() => v2.EepromSnapshot());
        Assert.True(v2.FastJumper);
        Assert.False(v1.FastJumper);
        using var open = new EmulatorSession(BoardModel.V2, clockHz: 8_000_000, fastJumper: false);
        Assert.Equal(8_000_000, open.ClockHz);
        Assert.False(open.FastJumper);
    }

    [Fact]
    public void TheV3BoardHasItsDefinesAndSession()
    {
        Assert.Equal(new[] { "CPU_6MHZ", "W65C22_VIA", "USB_FT245", "HOPPER_V3" }, new AppSettings { Board = BoardModel.V3 }.BoardDefines);
        var back = AppSettings.FromJson(new AppSettings { Board = BoardModel.V3 }.ToJson());
        Assert.Equal(BoardModel.V3, back.Board);
        using var v3 = new EmulatorSession(BoardModel.V3);
        Assert.Equal("Hopper 6502 SBC v3", v3.BoardName);
        Assert.Equal(6_000_000, v3.ClockHz);
        Assert.False(v3.HasCard);                                    // no CompactFlash: the files are in the flash
        Assert.True(v3.HasFlash);
        Assert.False(v3.HasEeprom);
        Assert.True(v3.DiskNeedsFormat);                             // an erased flash
        Assert.Equal(115200, v3.BaudRate);
        Assert.Equal(0xE000, v3.RomStart);
    }

    [Fact]
    public void TheCardImageIsCreatedLoadedAndSavedWhenWritten()
    {
        string path = Path.Combine(TestPaths.TempFolder(), "Cards", "CF.img");
        EmulatorSession.CreateCardImage(path, sectors: 128);
        Assert.Equal(128 * 512, new FileInfo(path).Length);

        // the v2 test program writes sector 1; stopping saves the card
        var rom = Assembler.Assemble(TestPaths.TestData("BoardV2/CfTest.asm"),
            new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcDefinesFor(2)) });
        Assert.True(rom.Success, string.Join("\n", rom.Messages));
        using (var session = new EmulatorSession(BoardModel.V2))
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
