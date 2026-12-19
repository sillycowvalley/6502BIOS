using System.Text;
using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>
/// Before Install /bin or Install /usr on a real v2 board: is its BIOS as new as the one the
/// repository builds? The programs in /bin are built for that BIOS, and an older one can run them
/// wrongly with no message. A program cannot ask the BIOS its version, so this installs
/// <c>/bin/ver</c> with the BIOS's own <c>hex</c> (there on every v2 BIOS), runs it, and reads
/// what it prints: <c>BIOS 1.11</c>, or <c>ver: no BIOS version found</c>. Feed it what the board
/// prints; send what it returns. UI-free.
/// </summary>
public sealed class BiosCheck
{
    private static readonly Regex answer = new(@"BIOS ([0-9]+)\.([0-9]+)");

    private readonly AppletUploader upload;
    private readonly string needed;
    private readonly StringBuilder seen = new();

    /// <param name="verHex">ver's Intel HEX (Applets/Commands/ver.asm).</param>
    /// <param name="needed">The repository's BIOS version, "1.11".</param>
    public BiosCheck(string verHex, string needed)
    {
        upload = new AppletUploader("/bin/ver", verHex);
        this.needed = needed;
    }

    /// <summary>True until the answer is in, or the check failed.</summary>
    public bool Running { get; private set; } = true;

    /// <summary>The board's BIOS version ("1.7"), "" when ver found none, null if not known.</summary>
    public string? BoardVersion { get; private set; }

    /// <summary>True once the board's BIOS is known to be as new as <c>needed</c>.</summary>
    public bool Passed { get; private set; }

    /// <summary>Why the install must not go on (an older BIOS, or the check failed), or null.</summary>
    public string? Problem { get; private set; }

    /// <summary>The bytes that start it, typed at the prompt (the board is at one): hex /bin/ver.</summary>
    public byte[] Start() => Encoding.ASCII.GetBytes(upload.OnOutput("\n/ $ ") ?? "");

    /// <summary>Takes a byte the board printed; returns bytes to send.</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        if (!upload.Finished)
        {
            string? reply = upload.OnOutput(((char)b).ToString());
            if (upload.Stage == UploadStage.Failed)
                Finish(null, $"The board's BIOS version could not be checked (ver was not installed: {upload.FailureText.Trim()}).");
            return reply == null ? Array.Empty<byte>() : Encoding.ASCII.GetBytes(reply);
        }
        seen.Append((char)b);                                   // ver is running: its line, then the prompt
        string text = seen.ToString().Replace("\r", "");
        if (!BiosShell.Unix.EndsWithPrompt(text) || !text.Contains('\n')) return Array.Empty<byte>();
        var match = answer.Match(text);
        if (match.Success)
        {
            string version = $"{match.Groups[1].Value}.{match.Groups[2].Value}";
            Finish(version, IsOlder(version, needed) ? OlderMessage(version, needed) : null);
        }
        else if (text.Contains("no BIOS version", StringComparison.Ordinal))
            Finish("", OlderMessage("", needed));
        else
            Finish(null, $"The board's BIOS version could not be checked: ver printed {text.Split('\n')[0].Trim()}");
        return Array.Empty<byte>();
    }

    private void Finish(string? version, string? problem)
    {
        BoardVersion = version;
        Problem = problem;
        Passed = problem == null;
        Running = false;
    }

    /// <summary>The message for a board whose BIOS is older than the repository's.</summary>
    public static string OlderMessage(string board, string needed) =>
        (board.Length == 0 ? "The board's BIOS has no version" : $"The board has BIOS {board}") +
        $"; these programs need {needed}. Burn hopper-bios-14mhz.bin (board page) first.";

    /// <summary>True if version a ("1.7") is older than b ("1.11"): major, then minor, as numbers.</summary>
    public static bool IsOlder(string a, string b)
    {
        static (int, int) Parse(string v)
        {
            var parts = v.Split('.');
            return (int.Parse(parts[0]), parts.Length > 1 ? int.Parse(parts[1]) : 0);
        }
        return Parse(a).CompareTo(Parse(b)) < 0;
    }
}
