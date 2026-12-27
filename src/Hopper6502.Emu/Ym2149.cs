namespace Hopper6502.Emu;

/// <summary>
/// The sound card's chip as a sound, from TTLSim's Ida (<c>Ym2149.cs</c>): three square-wave tones, the
/// noise generator and the envelope, mixed A left, B right and C in both, as the card's output stage
/// mixes them. <see cref="SoundCard"/> keeps the registers; this makes the samples.
///
/// It steps at the chip's clock over eight, 250 kHz: a tone is 2 MHz / (16 TP), the noise's shift
/// register steps at 2 MHz / (16 NP), and an envelope's 32 steps take 256 EP / 2 MHz. A period of 0
/// is 1. A sample is the average of the steps it covers, so a tone near the top of the chip's range
/// is smoothed, not aliased. The 32 levels are 1.5 dB apart, 0 silent; a fixed level L is step 2L + 1.
/// </summary>
public sealed class Ym2149
{
    /// <summary>The chip's clock: the card's 4 MHz can, halved by the chip.</summary>
    public const int ChipHz = 2_000_000;

    /// <summary>The generators' step rate, the chip's clock over eight.</summary>
    public const int StepHz = ChipHz / 8;

    private static readonly float[] Levels = MakeLevels();

    private readonly byte[] registers = new byte[16];
    private readonly int[] toneCount = new int[3];
    private readonly int[] toneOut = new int[3];
    private int noiseCount;
    private int noiseShift = 1;
    private int envCount;
    private int envStep;
    private int envAttack;
    private bool envHold;
    private bool envAlternate;
    private bool envHolding;
    private readonly int sampleRate;
    private double stepsOwed;
    private double highPassLeft;
    private double highPassRight;
    private double lastLeft;
    private double lastRight;

    /// <param name="sampleRate">The samples a second <see cref="Render"/>
    /// writes.</param>
    public Ym2149(int sampleRate)
    {
        if (sampleRate <= 0) throw new ArgumentOutOfRangeException(nameof(sampleRate));
        this.sampleRate = sampleRate;
        Reset();
    }

    /// <summary>The chip's sixteen registers as written.</summary>
    public IReadOnlyList<byte> Registers => registers;

    /// <summary>The chip as /RESET leaves it: every register 0, so every
    /// channel at level 0 and silent.</summary>
    public void Reset()
    {
        Array.Clear(registers);
        Array.Clear(toneCount);
        Array.Clear(toneOut);
        noiseCount = 0;
        noiseShift = 1;
        StartEnvelope();
    }

    /// <summary>A register write: <paramref name="register"/> 0 to 15,
    /// <paramref name="value"/> its byte. A write to register 13 starts
    /// the envelope again, as the chip does.</summary>
    public void Write(int register, int value)
    {
        if (register < 0 || register > 15) return;
        registers[register] = (byte)value;
        if (register == 13) StartEnvelope();
    }

    /// <summary>
    /// Fill <paramref name="stereo"/> with interleaved left and right
    /// samples, -1 to 1, from the registers as they stand: the next
    /// <c>stereo.Length / 2</c> samples of the chip's output.
    /// </summary>
    public void Render(Span<float> stereo)
    {
        double stepsPerSample = (double)StepHz / sampleRate;
        for (int i = 0; i + 1 < stereo.Length; i += 2)
        {
            stepsOwed += stepsPerSample;
            int steps = (int)stepsOwed;
            stepsOwed -= steps;
            float a = 0, b = 0, c = 0;
            for (int s = 0; s < steps; s++)
            {
                Step();
                a += Channel(0);
                b += Channel(1);
                c += Channel(2);
            }
            if (steps > 0)
            {
                a /= steps;
                b /= steps;
                c /= steps;
            }

            // The card's mix: A left, B right, C in both, then the output capacitor's high pass, so a held
            // level is not a held offset.
            double left = (a + c * 0.5) / 1.5;
            double right = (b + c * 0.5) / 1.5;
            highPassLeft = 0.995 * (highPassLeft + left - lastLeft);
            highPassRight = 0.995 * (highPassRight + right - lastRight);
            lastLeft = left;
            lastRight = right;
            stereo[i] = (float)Math.Clamp(highPassLeft, -1.0, 1.0);
            stereo[i + 1] = (float)Math.Clamp(highPassRight, -1.0, 1.0);
        }
    }

    /// <summary>One step of every generator, at <see cref="StepHz"/>.</summary>
    private void Step()
    {
        for (int ch = 0; ch < 3; ch++)
        {
            int period = registers[ch * 2] | ((registers[ch * 2 + 1] & 0x0F) << 8);
            if (period == 0) period = 1;
            if (++toneCount[ch] >= period)
            {
                toneCount[ch] = 0;
                toneOut[ch] ^= 1;
            }
        }

        int noisePeriod = registers[6] & 0x1F;
        if (noisePeriod == 0) noisePeriod = 1;
        if (++noiseCount >= noisePeriod * 2)
        {
            noiseCount = 0;
            // The 17-bit shift register, bit 0 out, bits 0 and 3 fed back.
            int bit = (noiseShift ^ (noiseShift >> 3)) & 1;
            noiseShift = (noiseShift >> 1) | (bit << 16);
        }

        int envPeriod = registers[11] | (registers[12] << 8);
        if (envPeriod == 0) envPeriod = 1;
        if (++envCount >= envPeriod)
        {
            envCount = 0;
            StepEnvelope();
        }
    }

    /// <summary>A channel's level now, 0 to 1: its tone and noise gated by
    /// the mixer (register 7, a bit set turns a source off), at its fixed
    /// level or the envelope's.</summary>
    private float Channel(int ch)
    {
        int mixer = registers[7];
        int tone = toneOut[ch] | ((mixer >> ch) & 1);
        int noise = (noiseShift & 1) | ((mixer >> (ch + 3)) & 1);
        if ((tone & noise) == 0) return 0f;
        int amp = registers[8 + ch];
        int step = (amp & 0x10) != 0 ? envStep ^ envAttack : ((amp & 0x0F) << 1) | 1;
        if ((amp & 0x1F) == 0) step = 0;
        return Levels[step];
    }

    /// <summary>Register 13's shape, from its first step: CONTINUE bit 3,
    /// ATTACK bit 2, ALTERNATE bit 1, HOLD bit 0. A shape without CONTINUE
    /// ends at 0 and holds there.</summary>
    private void StartEnvelope()
    {
        int shape = registers[13] & 0x0F;
        envAttack = (shape & 0x04) != 0 ? 0x1F : 0;
        if ((shape & 0x08) == 0)
        {
            envHold = true;
            envAlternate = envAttack != 0;
        }
        else
        {
            envHold = (shape & 0x01) != 0;
            envAlternate = (shape & 0x02) != 0;
        }
        envStep = 0x1F;
        envCount = 0;
        envHolding = false;
    }

    private void StepEnvelope()
    {
        if (envHolding) return;
        envStep--;
        if (envStep >= 0) return;
        if (envHold)
        {
            if (envAlternate) envAttack ^= 0x1F;
            envHolding = true;
            envStep = 0;
        }
        else
        {
            if (envAlternate) envAttack ^= 0x1F;
            envStep &= 0x1F;
        }
    }

    private static float[] MakeLevels()
    {
        var levels = new float[32];
        for (int i = 1; i < 32; i++)
        {
            levels[i] = (float)Math.Pow(10.0, -(31 - i) * 1.5 / 20.0);
        }
        return levels;
    }
}
