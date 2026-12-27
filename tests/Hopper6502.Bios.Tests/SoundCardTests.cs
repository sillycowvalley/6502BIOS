using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>play and soundtest (Applets/Commands) on the v3 board with the sound card in a slot.</summary>
public class SoundCardTests
{
    private readonly ITestOutputHelper log;

    public SoundCardTests(ITestOutputHelper log) { this.log = log; }

    private static (BiosMachine Machine, SoundCard Card) Machine(byte[]? tune = null, long clockHz = HopperSbcV2.FastClockHz)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, slots: new CardSlots());
        var card = new SoundCard(m.Sbc);
        m.Sbc.Slots!.Cards.Add(card);
        foreach (string name in new[] { "play", "soundtest" }) m.Disk.Write("bin/" + name, Builds.Applet($"Commands/{name}.asm").Image, true);
        if (tune != null) m.Disk.Write("tune", tune, false);
        m.Boot();
        return (m, card);
    }

    private static byte[] Words(params int[] words) => words.SelectMany(w => new[] { (byte)w, (byte)(w >> 8) }).ToArray();

    private static IEnumerable<int> Tune(string title, params int[] music) => new[] { 0xE001 }.Concat(title.Select(c => (int)c)).Append(0).Concat(music);

    private static readonly int[] Quiet = { 0x0800, 0x0900, 0x0A00, 0x07FF };

    private static int[] Heard(SoundCard card) => card.Writes.Select(w => w.Register << 8 | w.Value).ToArray();

    private static double Ms(SoundCard card, int from, int to) => (card.Writes[to].Cycles - card.Writes[from].Cycles) * 1000.0 / HopperSbcV2.FastClockHz;

    /// <summary>soundtest's first sound, made by the chip's model: 440 Hz on the left for a second, and nothing on the right.</summary>
    [Fact]
    public void SoundTestsFirstToneIs440HzOnTheLeftForASecond()
    {
        var (m, card) = Machine();
        card.Stream = new SoundStream { ClockHz = HopperSbcV2.FastClockHz, Audible = true, Latency = 0 };
        m.Type("soundtest\r");
        m.WaitFor("> ", 100_000_000);
        m.Type("1");
        const int samples = 441;                                // 10 ms
        var piece = new float[samples * 2];
        int crossings = 0, loud = 0;
        float last = 0, right = 0;
        for (int i = 0; i < 150; i++)
        {
            m.Sbc.RunCycles(HopperSbcV2.FastClockHz / 100);
            card.Stream.BoardCycles = m.Sbc.Cycles;
            card.Stream.Render(piece);
            float peak = 0;
            for (int s = 0; s < samples; s++)
            {
                float left = piece[2 * s];
                if (last < 0 && left >= 0) crossings++;
                last = left;
                peak = Math.Max(peak, Math.Abs(left));
                right = Math.Max(right, Math.Abs(piece[2 * s + 1]));
            }
            if (peak > 0.1) loud++;
        }
        Assert.InRange(crossings, 435, 446);
        Assert.InRange(loud, 98, 103);
        Assert.Equal(0f, right);
    }

    [Fact]
    public void PlayWritesTheRegistersAndKeepsTheTime()
    {
        // 0x1234 is no word of music; the writes after 0x0D0D cross the file's first 256 bytes
        var many = Enumerable.Range(0, 200).Select(i => 0x0600 | i % 32).ToArray();
        int[] music = new[] { 0x001C, 0x0101, 0xF005, 0x1234, 0x080F, 0xF064, 0x0D0D }.Concat(many).Append(0xF00A).Append(0x0800).ToArray();
        var (m, card) = Machine(Words(Tune("A Tune", music).ToArray()));
        Assert.Equal("A Tune\n", m.Command("play tune", 400_000_000));
        Assert.Equal(Quiet.Concat(music.Where(w => w < 0x1000)).Concat(Quiet), Heard(card));
        Assert.InRange(Ms(card, 4, 6), 48, 52);                 // 50 ms
        Assert.InRange(Ms(card, 4, 7), 1048, 1052);             // and 1000 more
        Assert.InRange(Ms(card, 4, 8 + many.Length), 1148, 1152);   // the writes and the disk add nothing
        Assert.Equal(0, card.Crowded);
        Assert.Equal(0, card.Strays);
    }

    /// <summary>The longest wait, 40.95 s, is more ms than a signed 16-bit number holds.</summary>
    [Fact]
    public void ABreakStopsALongWaitSilenced()
    {
        var (m, card) = Machine(Words(Tune("Long", 0x080F, 0xFFFF, 0x0801).ToArray()));
        m.Mark();
        m.Type("play tune\r");
        m.WaitFor("Long\n");
        m.Sbc.RunCycles(2 * HopperSbcV2.FastClockHz);
        Assert.Equal(15, card.Registers[8]);
        m.Type("\x03");
        m.WaitFor("$ ", 20_000_000);
        Assert.Equal(Quiet.Append(0x080F).Concat(Quiet), Heard(card));
    }

    [Fact]
    public void PlayRefusesWhatIsNoSoundFile()
    {
        foreach (byte[] file in new[] { Words(0x4142, 0), Words(0xE001, 'A'), Words(Tune(new string('x', 74)).ToArray()) })
        {
            var (m, card) = Machine(file);
            Assert.EndsWith("play: not a sound file\n", m.Command("play tune"));
            Assert.Empty(card.Writes);
        }
        var (n, _) = Machine();
        Assert.Equal("usage: play file\n", n.Command("play"));
        Assert.Equal("usage: play file\n", n.Command("play a b"));
        Assert.Equal("file not found\n", n.Command("play nowhere"));
    }

    /// <summary>The demo (Applets/Sound/mountain.snd, from Reggie-16's release card): its first bars, then a break.</summary>
    [Fact]
    public void TheMountainKingStarts()
    {
        byte[] file = File.ReadAllBytes(TestPaths.Repo("Applets/Sound/mountain.snd"));
        int[] words = Enumerable.Range(0, file.Length / 2).Select(i => file[2 * i] | file[2 * i + 1] << 8).ToArray();
        int[] writes = words.Skip(Array.IndexOf(words, 0) + 1).Where(w => w < 0x1000).ToArray();
        var (m, card) = Machine(file);
        m.Mark();
        m.Type("play tune\r");
        m.WaitFor("In the Hall of the Mountain King - Grieg\n");
        m.Sbc.RunCycles(4 * HopperSbcV2.FastClockHz);
        int[] heard = Heard(card).Skip(4).ToArray();
        Assert.True(heard.Length > 40, $"{heard.Length} writes");
        Assert.Equal(writes.Take(heard.Length), heard);
        Assert.Equal(0, card.Crowded);
        m.Type("\x03");
        m.WaitFor("$ ", 20_000_000);
        Assert.Equal(new byte[] { 0, 0, 0 }, card.Registers.Skip(8).Take(3));
    }

    private int[] Sound(char key, long clockHz = HopperSbcV2.FastClockHz)
    {
        var (m, card) = Machine(clockHz: clockHz);
        m.Mark();
        m.Type("soundtest\r");
        m.WaitFor("> ");
        card.Writes.Clear();
        m.Type(key.ToString());
        m.WaitFor("> ", 60 * clockHz);
        Assert.Equal(0, card.Crowded);
        Assert.Equal(0, card.Strays);
        int[] heard = Heard(card);
        m.Type("q");
        m.WaitFor("$ ");
        Assert.Equal(Quiet, Heard(card).Skip(heard.Length));
        log.WriteLine($"{key}: {string.Join(" ", heard.Select(w => w.ToString("X3")))}");
        return heard;
    }

    [Theory]
    [InlineData('1', 0xFE, 0)]
    [InlineData('2', 0xFD, 1)]
    [InlineData('3', 0xFB, 2)]
    public void EachChannelPlaysA440(char key, int mixer, int channel)
    {
        // 440 Hz: a period of 284
        int tone = channel * 2 << 8, level = 8 + channel << 8;
        Assert.Equal(new[] { 0x700 | mixer, tone | 0x1C, tone + 0x100 | 0x01, level | 15, level }, Sound(key));
    }

    [Fact]
    public void TheChordFades()
    {
        int[] heard = Sound('4', HopperSbcV2.BringUpClockHz);
        Assert.Equal(new[] { 0x0DE, 0x101, 0x27B, 0x301, 0x43F, 0x501, 0x7F8 }, heard.Take(7));    // C, E, G: 478, 379, 319
        Assert.Equal(Enumerable.Range(0, 14).Reverse().SelectMany(l => new[] { 0x800 | l, 0x900 | l, 0xA00 | l }), heard.Skip(7));
    }

    [Fact]
    public void TheScaleClimbs()
    {
        int[] heard = Sound('5');
        int[] periods = heard.Where(w => w >> 8 == 0).Zip(heard.Where(w => w >> 8 == 1), (l, h) => (h & 0xFF) << 8 | l).ToArray();
        Assert.Equal(new[] { 478, 426, 379, 358, 319, 284, 253, 239 }, periods);
    }

    [Fact]
    public void TheNoiseRises() => Assert.Equal(Enumerable.Range(0, 32).Reverse(), Sound('6').Where(w => w >> 8 == 6).Select(w => w & 0xFF));

    [Fact]
    public void TheEnvelopePlaysTheBass()
    {
        int[] heard = Sound('7');
        int[] riff = { 1136 / 16, 1136 / 16, 956 / 16, 851 / 16, 758 / 16, 851 / 16, 956 / 16, 1276 / 16 };
        int[] periods = heard.Where(w => w >> 8 == 11).Zip(heard.Where(w => w >> 8 == 12), (l, h) => (h & 0xFF) << 8 | l & 0xFF).ToArray();
        Assert.Equal(riff.Concat(riff), periods);
        Assert.Equal(16, heard.Count(w => w == 0xD08));
    }

    [Fact]
    public void OdeToJoyStartsAndABreakStopsIt()
    {
        var (m, card) = Machine();
        m.Mark();
        m.Type("soundtest\r");
        m.WaitFor("> ");
        card.Writes.Clear();
        m.Type("8");
        m.Sbc.RunCycles((long)(8.0 * 0.22 * HopperSbcV2.FastClockHz));
        int[] heard = Heard(card);
        // E E F G on A; the bass: C, then its fifth, G
        Assert.Equal(new[] { 190, 190, 179, 159 }, heard.Where(w => w >> 8 == 0).Select(w => w & 0xFF).Take(4));
        Assert.Equal(new[] { 956 & 0xFF, 638 & 0xFF, 956 & 0xFF, 638 & 0xFF }, heard.Where(w => w >> 8 == 2).Select(w => w & 0xFF).Take(4));
        m.Type("\x03");
        m.WaitFor("$ ", 20_000_000);
        Assert.Equal(Quiet, Heard(card).TakeLast(4));
    }
}
