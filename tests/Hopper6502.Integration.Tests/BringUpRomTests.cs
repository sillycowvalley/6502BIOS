using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// The bring-up ROMs of the Hopper SBC v2 (Boards/HopperSBCv2/BringUp), each run on the emulated
/// board with only the chips its stage fits: Blink with no RAM and no UART, BlinkStack with the RAMs,
/// Echo with the UART. The figures the bring-up document quotes are held here.
/// </summary>
public class BringUpRomTests
{
    private readonly ITestOutputHelper log;

    public BringUpRomTests(ITestOutputHelper log) => this.log = log;

    private static AssemblyResult Build(string name, long clockHz)
    {
        var options = new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcDefinesFor(2, clockHz)) };
        var rom = Assembler.Assemble(Path.Combine(TestPaths.Root, "Boards", "HopperSBCv2", "BringUp", name + ".asm"), options);
        Assert.True(rom.Success, string.Join(Environment.NewLine, rom.Messages.Take(20)));
        Assert.Equal(0xE000, rom.Origin);
        Assert.Equal(0x2000, rom.Image.Length);
        return rom;
    }

    private static HopperSbcV2 Boot(string name, long clockHz, bool fastJumper, bool ram, bool uart)
    {
        var sbc = new HopperSbcV2(clockHz, cardSectors: 64, fastJumper)
        {
            LowRamFitted = ram,
            HighRamFitted = ram,
            UartFitted = uart,
            CardInserted = false,
        };
        sbc.LoadRom(Build(name, clockHz).Image, 0xE000);
        sbc.Reset();
        return sbc;
    }

    private static bool Led(HopperSbcV2 sbc) => (sbc.Via.A.Pins & 0x01) != 0;

    /// <summary>The cycle counts at which PA0 changes, from reset, until a count of changes or a budget of cycles.</summary>
    private static List<long> LedChanges(HopperSbcV2 sbc, int changes, long budget)
    {
        var at = new List<long>();
        bool led = Led(sbc);
        long start = sbc.Cycles;
        while (at.Count < changes && sbc.Cycles - start < budget && !sbc.Cpu.Stopped)
        {
            sbc.Step();
            if (Led(sbc) != led)
            {
                led = !led;
                at.Add(sbc.Cycles - start);
            }
        }
        return at;
    }

    private static uint Checksum(byte[] image)
    {
        uint sum = 0;
        foreach (byte b in image) sum += b;
        return sum;
    }

    /// <summary>The checksums Xgpro shows for the 8K images (the same at either clock: no code depends on it).</summary>
    [Theory]
    [InlineData("Blink", 0x001FCB2Eu)]
    [InlineData("BlinkStack", 0x001F9114u)]
    [InlineData("Echo", 0x001FA106u)]
    public void TheImagesHaveTheChecksumsTheBringUpQuotes(string name, uint expected)
    {
        uint sum8 = Checksum(Build(name, 8_000_000).Image), sum14 = Checksum(Build(name, 14_000_000).Image);
        log.WriteLine($"{name}: {sum8:X8} {sum14:X8}");
        Assert.Equal(sum8, sum14);
        Assert.Equal(expected, sum8);
    }

    /// <summary>D2's half period (on, or off): 494 ms at 8 MHz with J1 open, a quarter of it with SW3 held.</summary>
    /// <summary>
    /// The Intel HEX files beside the sources (Boards/HopperSBCv2/BringUp/*.hex, all 8K) are what
    /// the sources build: they are what Xgpro loads, with no IDE needed.
    /// </summary>
    [Theory]
    [InlineData("Blink")]
    [InlineData("BlinkStack")]
    [InlineData("Echo")]
    public void TheHexFilesAreWhatTheSourcesBuild(string name)
    {
        var image = new byte[0x2000];
        bool[] seen = new bool[0x2000];
        foreach (string line in File.ReadAllLines(Path.Combine(TestPaths.Root, "Boards", "HopperSBCv2", "BringUp", name + ".hex")))
        {
            if (line.Length < 11 || line[0] != ':' || line.Substring(7, 2) != "00") continue;
            int count = Convert.ToInt32(line.Substring(1, 2), 16), address = Convert.ToInt32(line.Substring(3, 4), 16);
            for (int i = 0; i < count; i++)
            {
                image[address + i - 0xE000] = Convert.ToByte(line.Substring(9 + 2 * i, 2), 16);
                seen[address + i - 0xE000] = true;
            }
        }
        Assert.All(seen, Assert.True);
        Assert.Equal(Build(name, 8_000_000).Image, image);
    }

    [Theory]
    [InlineData(8_000_000, false, 3_950_727)]
    [InlineData(8_000_000, true, 5_267_632)]
    [InlineData(14_000_000, true, 5_267_632)]
    public void BlinkRunsWithNoRamAndNoUart(long clockHz, bool fastJumper, long expectedHalf)
    {
        var sbc = Boot("Blink", clockHz, fastJumper, ram: false, uart: false);
        var at = LedChanges(sbc, 5, 10 * clockHz);
        Assert.Equal(5, at.Count);
        long half = at[4] - at[3];
        log.WriteLine($"{clockHz} {fastJumper}: first {at[0]}, half period {half} cycles = {half * 1000.0 / clockHz:F1} ms");
        Assert.Equal(expectedHalf, half);
        Assert.Equal(half, at[3] - at[2]);
        Assert.True(sbc.RomEnabled);

        sbc.Via.A.ExternalLow = 0x02;                                    // the user button held
        var fast = LedChanges(sbc, 3, 10 * clockHz);
        long fastHalf = fast[2] - fast[1];
        log.WriteLine($"  button held: half period {fastHalf} cycles = {fastHalf * 1000.0 / clockHz:F1} ms");
        Assert.InRange(fastHalf * 4.0 / half, 0.99, 1.01);
    }

    /// <summary>
    /// Blink10Hz: D2 flips every 50 ms (10 flashes a second) on the capture's board, 14 MHz with J1
    /// fitted, the figure TTLSim measures on HopperSBCv2.ttlproj.
    /// </summary>
    [Fact]
    public void Blink10HzFlipsEvery50MsAtTheCapturesClock()
    {
        const long clockHz = 14_000_000;
        var sbc = Boot("Blink10Hz", clockHz, fastJumper: true, ram: false, uart: false);
        var at = LedChanges(sbc, 6, 2 * clockHz);
        Assert.Equal(6, at.Count);
        long half = at[5] - at[4];
        log.WriteLine($"first {at[0]}, half period {half} cycles = {half * 1000.0 / clockHz:F3} ms");
        Assert.Equal(700_689, half);                                     // 50.049 ms
        Assert.Equal(half, at[4] - at[3]);
    }

    /// <summary>
    /// BlinkSlowClock: D2 flips every 29 cycles with J1 fitted, 2.9 s with X1 at 10 Hz, as TTLSim
    /// measures it on HopperSBCv2.ttlproj.
    /// </summary>
    [Fact]
    public void BlinkSlowClockFlipsEvery29Cycles()
    {
        var sbc = Boot("BlinkSlowClock", 14_000_000, fastJumper: true, ram: false, uart: false);
        var at = LedChanges(sbc, 6, 1000);
        Assert.Equal(6, at.Count);
        log.WriteLine(string.Join(" ", at));
        Assert.Equal(29, at[5] - at[4]);
        Assert.Equal(29, at[4] - at[3]);
    }

    /// <summary>The TTLSim demos' hex files are the sources built, all 8K, addressed from 0: TTLSim's 28C64 reads them so.</summary>
    [Theory]
    [InlineData("Blink10Hz")]
    [InlineData("BlinkSlowClock")]
    public void TheTtlSimHexFilesAreWhatTheSourcesBuildAddressedFromZero(string name)
    {
        var image = new byte[0x2000];
        bool[] seen = new bool[0x2000];
        foreach (string line in File.ReadAllLines(Path.Combine(TestPaths.Root, "Boards", "HopperSBCv2", "BringUp", name + ".hex")))
        {
            if (line.Length < 11 || line[0] != ':' || line.Substring(7, 2) != "00") continue;
            int count = Convert.ToInt32(line.Substring(1, 2), 16), address = Convert.ToInt32(line.Substring(3, 4), 16);
            for (int i = 0; i < count; i++)
            {
                image[address + i] = Convert.ToByte(line.Substring(9 + 2 * i, 2), 16);
                seen[address + i] = true;
            }
        }
        Assert.All(seen, Assert.True);
        Assert.Equal(Build(name, 14_000_000).Image, image);
    }

    /// <summary>
    /// Four slow blinks (half period in ms), the LED off through the RAM test and the copy (ms), then
    /// fast blinking from the RAM copy (half period in ms), as the bring-up document quotes them.
    /// </summary>
    [Theory]
    [InlineData(8_000_000, false, 493.8, 1855, 164.6)]
    [InlineData(8_000_000, true, 658.5, 2458, 164.6)]
    [InlineData(14_000_000, true, 376.3, 1463, 94.1)]
    public void BlinkStackShowsTheStagesAndRunsFastFromTheRamCopy(long clockHz, bool fastJumper, double slowMs, double testMs, double fastMs)
    {
        var sbc = Boot("BlinkStack", clockHz, fastJumper, ram: true, uart: false);
        var at = LedChanges(sbc, 14, 20 * clockHz);
        Assert.Equal(14, at.Count);
        long slow = at[2] - at[1], test = at[9] - at[8], fast = at[13] - at[12];
        log.WriteLine($"{clockHz} {fastJumper}: slow half {slow * 1000.0 / clockHz:F1} ms, test {test * 1000.0 / clockHz:F0} ms, fast half {fast * 1000.0 / clockHz:F1} ms");
        Assert.False(sbc.RomEnabled);
        Assert.InRange(slow * 1000.0 / clockHz, slowMs * 0.999, slowMs * 1.001);
        Assert.InRange(test * 1000.0 / clockHz, testMs * 0.999, testMs * 1.001);
        Assert.InRange(fast * 1000.0 / clockHz, fastMs * 0.999, fastMs * 1.001);
    }

    [Fact]
    public void BlinkStackWithoutTheHighRamLeavesTheLedOn()
    {
        var sbc = Boot("BlinkStack", 8_000_000, false, ram: true, uart: false);
        sbc.HighRamFitted = false;
        var at = LedChanges(sbc, 20, 80_000_000);
        log.WriteLine($"changes: {at.Count}");
        Assert.Equal(1 + 8 + 1, at.Count);                               // PA0 an output, four blinks, then on for good
        Assert.True(Led(sbc));
        Assert.True(sbc.RomEnabled);
    }

    [Fact]
    public void BlinkStackWithoutAnyRamNeverSwitchesTheRomOff()
    {
        var sbc = Boot("BlinkStack", 8_000_000, false, ram: false, uart: false);
        var at = LedChanges(sbc, 20, 80_000_000);
        log.WriteLine($"changes: {at.Count}");
        Assert.True(at.Count < 8);
        Assert.True(sbc.RomEnabled);
    }

    [Theory]
    [InlineData(8_000_000, false)]
    [InlineData(14_000_000, true)]
    public void EchoPrintsItsBannerAndSendsBackEachKey(long clockHz, bool fastJumper)
    {
        var sbc = Boot("Echo", clockHz, fastJumper, ram: true, uart: true);
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);
        sbc.RunCycles(clockHz / 100);
        Assert.Equal("Hopper 6502 SBC v2: ECHO\r\n", output.ToString());
        Assert.False(Led(sbc));
        sbc.Receive(Encoding.ASCII.GetBytes("Hi\r"));
        sbc.RunCycles(clockHz / 100);
        Assert.Equal("Hopper 6502 SBC v2: ECHO\r\nHi\r\n", output.ToString());
        Assert.True(Led(sbc));                                           // three keys: three flips
    }
}
