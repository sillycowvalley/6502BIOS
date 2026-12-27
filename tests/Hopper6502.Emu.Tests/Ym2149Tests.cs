namespace Hopper6502.Emu.Tests;

/// <summary>
/// The sound card heard (<see cref="Ym2149"/>, <see cref="SoundStream"/>): a tone's pitch is
/// 2 MHz / (16 TP), the mixer and the levels gate it, the envelope's
/// shapes end where the chip's do, and a write is heard at the sample its
/// clock falls on.
/// </summary>
public sealed class Ym2149Tests
{
    private const int Rate = 44_100;

    private static float[] Render(Ym2149 chip, double seconds)
    {
        var stereo = new float[(int)(Rate * seconds) * 2];
        chip.Render(stereo);
        return stereo;
    }

    /// <summary>Rising crossings of zero a second on one side.</summary>
    private static double Pitch(float[] stereo, int side, double seconds)
    {
        int crossings = 0;
        for (int i = side + 2; i < stereo.Length; i += 2)
        {
            if (stereo[i - 2] < 0 && stereo[i] >= 0) crossings++;
        }
        return crossings / seconds;
    }

    private static double Loudness(float[] stereo, int side, int from = 0)
    {
        double sum = 0;
        int n = 0;
        for (int i = from * 2 + side; i < stereo.Length; i += 2)
        {
            sum += stereo[i] * stereo[i];
            n++;
        }
        return Math.Sqrt(sum / Math.Max(1, n));
    }

    private static Ym2149 Tone(int channel, int period, int level)
    {
        var chip = new Ym2149(Rate);
        chip.Write(channel * 2, period & 0xFF);
        chip.Write(channel * 2 + 1, period >> 8);
        chip.Write(7, 0xFF & ~(1 << channel));
        chip.Write(8 + channel, level);
        return chip;
    }

    [Fact]
    public void ATonesPitchIsTheChipsClockOverSixteenPeriods()
    {
        // 2,000,000 / (16 * 284) = 440.1 Hz.
        Ym2149 chip = Tone(0, 284, 15);
        Render(chip, 0.1);
        float[] s = Render(chip, 1.0);
        Assert.InRange(Pitch(s, 0, 1.0), 440.1 - 2.0, 440.1 + 2.0);
    }

    [Fact]
    public void ALeftBRightCInBoth()
    {
        float[] a = Render(Tone(0, 284, 15), 0.5);
        float[] b = Render(Tone(1, 284, 15), 0.5);
        float[] c = Render(Tone(2, 284, 15), 0.5);
        Assert.True(Loudness(a, 0) > 0.1 && Loudness(a, 1) < 0.001, "A is left alone");
        Assert.True(Loudness(b, 1) > 0.1 && Loudness(b, 0) < 0.001, "B is right alone");
        Assert.True(Loudness(c, 0) > 0.05 && Loudness(c, 1) > 0.05, "C is both");
        Assert.InRange(Loudness(c, 1), Loudness(c, 0) - 1e-6, Loudness(c, 0) + 1e-6);
    }

    [Fact]
    public void TheMixerAndLevelZeroSilenceAChannel()
    {
        Ym2149 off = Tone(0, 284, 15);
        off.Write(7, 0xFF);
        Assert.InRange(Loudness(Render(off, 0.2), 0, 1000), -0.001, 0.001);

        Ym2149 quiet = Tone(0, 284, 0);
        Assert.InRange(Loudness(Render(quiet, 0.2), 0, 1000), -0.001, 0.001);
    }

    [Fact]
    public void EachLevelStepIsQuieter()
    {
        double last = 0;
        for (int level = 1; level <= 15; level++)
        {
            double loud = Loudness(Render(Tone(0, 284, level), 0.2), 0, 2000);
            Assert.True(loud > last, $"level {level}");
            last = loud;
        }
    }

    [Fact]
    public void NoiseIsNotATone()
    {
        var chip = new Ym2149(Rate);
        chip.Write(6, 8);
        chip.Write(7, 0xFF & ~0x08);     // noise on A
        chip.Write(8, 15);
        float[] s = Render(chip, 0.5);
        Assert.True(Loudness(s, 0, 2000) > 0.05, "heard");

        // A tone repeats at its period; noise does not. Compare the
        // signal with itself a little later at every shift up to 20 ms.
        int best = 0;
        double bestMatch = double.MaxValue;
        for (int shift = 20; shift < 882; shift++)
        {
            double d = 0;
            for (int i = 4000; i < 12000; i++) d += Math.Abs(s[i * 2] - s[(i + shift) * 2]);
            if (d < bestMatch) { bestMatch = d; best = shift; }
        }
        Assert.True(bestMatch > 100, $"repeats every {best} samples");
    }

    [Fact]
    public void TheFallingShapesEndSilent()
    {
        foreach (int shape in new[] { 0, 4, 9, 15 })
        {
            Ym2149 chip = Tone(0, 284, 0x10);
            chip.Write(11, 0x00);
            chip.Write(12, 0x02);        // 32 steps of 512: 65.5 ms
            chip.Write(13, shape);
            float[] s = Render(chip, 0.3);
            Assert.InRange(Loudness(s, 0, (int)(0.15 * Rate)), -0.001, 0.001);
        }
    }

    [Fact]
    public void TheHoldingHighShapesStayLoud()
    {
        foreach (int shape in new[] { 11, 13 })
        {
            Ym2149 chip = Tone(0, 284, 0x10);
            chip.Write(12, 0x02);
            chip.Write(13, shape);
            float[] s = Render(chip, 0.3);
            Assert.True(Loudness(s, 0, (int)(0.15 * Rate)) > 0.2, $"shape {shape}");
        }
    }

    [Fact]
    public void ARepeatingShapeRepeats()
    {
        Ym2149 chip = Tone(0, 1, 0x10);   // the tone at 125 kHz: the envelope alone is heard
        chip.Write(7, 0xFF);              // tone and noise off: the level is the envelope
        chip.Write(11, 125);              // a 32-step ramp of 125: 16 ms, 62.5 Hz
        chip.Write(12, 0);
        chip.Write(13, 8);                // \\\\
        Render(chip, 0.1);
        float[] s = Render(chip, 1.0);
        Assert.InRange(Pitch(s, 0, 1.0), 62.5 - 2.0, 62.5 + 2.0);
    }

    [Fact]
    public void AWriteIsHeardAtItsClock()
    {
        const long hz = 14_745_600;
        var stream = new SoundStream(Rate) { ClockHz = hz, Audible = true };
        long start = (long)(SoundStream.LatencySeconds * hz) + 1_000_000;
        stream.BoardCycles = start;

        // Silence first, and the output joins the machine.
        var first = new float[200 * 2];
        stream.Render(first);
        Assert.InRange(Loudness(first, 0), -1e-6, 1e-6);

        // A tone on A posted to begin 2,000 samples on.
        double at = start - SoundStream.LatencySeconds * hz + 2_200 * (double)hz / Rate;
        long clock = (long)at;
        stream.Post(clock, 0, 284 & 0xFF);
        stream.Post(clock, 1, 284 >> 8);
        stream.Post(clock, 7, 0xFE);
        stream.Post(clock, 8, 15);
        stream.BoardCycles = start;

        var next = new float[4_000 * 2];
        stream.Render(next);
        int heard = -1;
        for (int i = 0; i < 4_000; i++)
        {
            if (Math.Abs(next[i * 2]) > 0.01) { heard = i; break; }
        }
        Assert.InRange(heard, 2_000 - 2, 2_000 + 2);
    }

    [Fact]
    public void FlatOutAndStoppedAreSilentButTheChipGoesOn()
    {
        var stream = new SoundStream(Rate) { ClockHz = 0, Audible = true };
        stream.Post(100, 7, 0xFE);
        stream.Post(100, 8, 15);
        var s = new float[1000 * 2];
        stream.Render(s);
        Assert.All(s, x => Assert.Equal(0f, x));
        Assert.Equal(15, (int)stream.Registers[8]);

        stream.ClockHz = 14_745_600;
        stream.Audible = false;
        stream.Post(200, 8, 12);
        stream.Render(s);
        Assert.All(s, x => Assert.Equal(0f, x));
        Assert.Equal(12, (int)stream.Registers[8]);
    }

    /// <summary>As the browser plays it: each piece is the cycles just run, a write at its place in it.</summary>
    [Fact]
    public void WithNoLatencyAPieceIsTheCyclesJustRun()
    {
        const long hz = 14_745_600;
        const int samples = Rate / 50;
        var stream = new SoundStream(Rate) { ClockHz = hz, Audible = true, Latency = 0 };
        long at = 5 * hz;
        for (int piece = 0; piece < 3; piece++)
        {
            long write = at + hz / 100;                        // half way through the piece
            stream.Post(write, 7, 0xFF);
            stream.Post(write, 8, piece % 2 == 0 ? 15 : 0);     // a level alone: a click up, then down
            stream.BoardCycles = at += hz / 50;
            var heard = new float[samples * 2];
            stream.Render(heard);
            int first = Enumerable.Range(1, samples - 1).First(i => Math.Abs(heard[2 * i] - heard[2 * i - 2]) > 0.3);
            Assert.InRange(first, samples / 2 - 2, samples / 2 + 2);
        }
    }

    [Fact]
    public void TheCardPostsItsWritesAndItsReset()
    {
        var board = new HopperSbcV2(slots: new CardSlots());
        var stream = new SoundStream(Rate);
        var card = new SoundCard(board) { Stream = stream };
        card.Write(SoundCard.RegisterWord, 8);
        card.Write(SoundCard.ValueWord, 9);
        Assert.True(stream.Used);
        stream.Skip();
        Assert.Equal(9, (int)stream.Registers[8]);
        card.Reset();
        stream.Skip();
        Assert.Equal(0, (int)stream.Registers[8]);
    }
}
