using System.Collections.Concurrent;

namespace Hopper6502.Emu;

/// <summary>
/// The sound card heard, as TTLSim's Ida plays it: the register writes <see cref="SoundCard"/> takes, each
/// with the board's cycle count, played through a <see cref="Ym2149"/> at the sample their cycle falls on.
/// The board writes from its thread (<see cref="Post"/>); the host's audio output takes samples from its
/// own (<see cref="Render"/>).
///
/// Time is the board's cycles at <see cref="ClockHz"/>. The output plays <see cref="Latency"/> seconds
/// behind the board, so a write is normally here before its sample is made; a late one is played at
/// once. More than <see cref="ResyncSeconds"/> from where it should be (a run stopped and started again,
/// a host that cannot keep the rate), it joins the board again rather than playing what it missed.
/// It is silent unless <see cref="Audible"/> and held to a clock: at full speed cycles are not time, and
/// stopped, the chip would hold its last note. The chip goes on in either case.
/// </summary>
public sealed class SoundStream
{
    /// <summary>The latency that covers an audio thread with a clock of its own.</summary>
    public const double LatencySeconds = 0.08;

    /// <summary>How far from the board the output may be before it joins it again.</summary>
    public const double ResyncSeconds = 0.25;

    private readonly ConcurrentQueue<(long Cycles, int Register, int Value)> queue = new();
    private readonly object gate = new();
    private readonly Ym2149 chip;
    private long clockHz;
    private long boardCycles;
    private volatile bool audible;
    private volatile bool used;
    private double position;        // the next sample's cycle
    private bool started;

    /// <summary>A silent chip, played at a number of samples a second.</summary>
    public SoundStream(int sampleRate = 44_100)
    {
        SampleRate = sampleRate;
        chip = new Ym2149(sampleRate);
    }

    /// <summary>The samples a second <see cref="Render"/> makes.</summary>
    public int SampleRate { get; }

    /// <summary>
    /// How many seconds behind the board the output plays: 0 where the samples are made after the
    /// cycles they cover have run, on the same thread (the browser), which plays just those.
    /// </summary>
    public double Latency { get; init; } = LatencySeconds;

    /// <summary>The chip's registers as the output has played them.</summary>
    public IReadOnlyList<byte> Registers => chip.Registers;

    /// <summary>True once a channel has been given a level: there may be something to hear.</summary>
    public bool Used => used;

    /// <summary>The clock the board is held to, 0 at full speed.</summary>
    public long ClockHz
    {
        get => Volatile.Read(ref clockHz);
        set => Volatile.Write(ref clockHz, Math.Max(0, value));
    }

    /// <summary>Whether the output is heard: the board running, with sound on.</summary>
    public bool Audible
    {
        get => audible;
        set => audible = value;
    }

    /// <summary>The board's cycle count as last given. It only goes forward.</summary>
    public long BoardCycles
    {
        get => Volatile.Read(ref boardCycles);
        set
        {
            long seen = Volatile.Read(ref boardCycles);
            while (value > seen)
            {
                long was = Interlocked.CompareExchange(ref boardCycles, value, seen);
                if (was == seen) break;
                seen = was;
            }
        }
    }

    /// <summary>A register write at the board's cycle count; any thread.</summary>
    public void Post(long cycles, int register, int value)
    {
        queue.Enqueue((cycles, register, value));
        if (register is >= 8 and <= 10 && value != 0) used = true;
        BoardCycles = cycles;
    }

    /// <summary>
    /// The next <c>stereo.Length / 2</c> samples, left and right in turn, -1 to 1; silence while not
    /// heard. The audio output's thread.
    /// </summary>
    public void Render(Span<float> stereo)
    {
        lock (gate)
        {
            long hz = ClockHz;
            if (hz <= 0 || !Audible)
            {
                Skip();
                chip.Render(stereo);
                stereo.Clear();
                return;
            }
            double cyclesPerSample = (double)hz / SampleRate;
            int samples = stereo.Length / 2;
            double behind = BoardCycles - Math.Max(Latency * hz, samples * cyclesPerSample);
            if (!started || Math.Abs(behind - position) > ResyncSeconds * hz)
            {
                position = Math.Max(0, behind);
                started = true;
            }
            for (int done = 0; done < samples;)
            {
                // the writes due by this sample, then the samples up to the next write
                while (queue.TryPeek(out var write) && write.Cycles <= position)
                {
                    queue.TryDequeue(out _);
                    chip.Write(write.Register, write.Value);
                }
                int run = samples - done;
                if (queue.TryPeek(out var next)) run = (int)Math.Clamp(Math.Ceiling((next.Cycles - position) / cyclesPerSample), 1, run);
                chip.Render(stereo.Slice(done * 2, run * 2));
                done += run;
                position += run * cyclesPerSample;
            }
        }
    }

    /// <summary>Gives the chip the writes waiting, unheard, and joins the board again at the next sample heard.</summary>
    public void Skip()
    {
        lock (gate)
        {
            while (queue.TryDequeue(out var write)) chip.Write(write.Register, write.Value);
            started = false;
        }
    }
}
