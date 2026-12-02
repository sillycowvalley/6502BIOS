using System.Text;

namespace Hopper6502;

/// <summary>Where an applet upload has got to.</summary>
public enum UploadStage { WaitingForPrompt, Formatting, Deleting, SentHexCommand, SendingHex, WaitingForReady, SendingPayload, Running, Failed }

/// <summary>
/// Types an applet into the BIOS the way a person would at a terminal (Docs/Shell.md): waits
/// for the <c>&gt; </c> prompt, deletes any old <c>NAME.COM</c> (so no "overwrite?" question
/// can be left waiting), sends <c>HEX NAME</c>, sends the Intel HEX once the BIOS has taken the
/// command (the original BIOS says <c>READY FOR HEX</c>, the new one says nothing), waits for the
/// prompt again (an error message there means it failed) and then
/// runs the applet by typing its name (and any arguments). A blank EEPROM is first prepared with
/// <c>FORMAT</c> (and Y). With a payload, it then waits for the applet to print <c>READY</c>, sends
/// the payload and waits for the prompt (Copy File to Board, with the RECEIVE applet). Without
/// running, it stops at the prompt after the upload (Copy File to Board with a .hex file).
/// Feed it what the board prints; send what it returns.
/// UI-free.
/// </summary>
public sealed class AppletUploader
{
    private readonly StringBuilder seen = new();
    private readonly string hex;

    /// <summary>An upload of an applet's Intel HEX under a file name (NAME.COM on the EEPROM).</summary>
    /// <param name="name">The applet's file name (NAME.COM on the EEPROM).</param>
    /// <param name="hex">Its Intel HEX.</param>
    /// <param name="formatFirst">Format the EEPROM first (it is blank).</param>
    /// <param name="arguments">Typed after the name to run it, such as HELLO for <c>VM HELLO</c>.</param>
    /// <param name="payload">Sent when the applet prints READY; the upload ends at the next prompt.</param>
    /// <param name="run">Run the applet after the upload (false: only install it as NAME.COM).</param>
    public AppletUploader(string name, string hex, bool formatFirst = false, string? arguments = null, string? payload = null, bool run = true)
    {
        Run = run;
        Name = name;
        this.hex = hex;
        FormatFirst = formatFirst;
        Arguments = string.IsNullOrWhiteSpace(arguments) ? "" : arguments.Trim().ToUpperInvariant();
        Payload = payload;
    }

    /// <summary>True if the applet is run after the upload; false installs it only.</summary>
    public bool Run { get; }

    /// <summary>What is typed after the name when the applet is run.</summary>
    public string Arguments { get; }

    /// <summary>The line typed to run the applet: NAME and its arguments.</summary>
    public string RunCommand => Arguments.Length == 0 ? Name : $"{Name} {Arguments}";

    /// <summary>Text sent to the applet when it prints READY, or null.</summary>
    public string? Payload { get; }

    /// <summary>What the applet printed after the payload, before its prompt (such as SAVED 0x0010 BYTES).</summary>
    public string ResultText { get; private set; } = "";

    /// <summary>True when the EEPROM is blank and is formatted before the upload.</summary>
    public bool FormatFirst { get; }

    /// <summary>The applet's name, as typed at the prompt.</summary>
    public string Name { get; }

    public UploadStage Stage { get; private set; } = UploadStage.WaitingForPrompt;

    /// <summary>What the BIOS said when the upload failed.</summary>
    public string FailureText { get; private set; } = "";

    /// <summary>True once the upload is over, run or failed.</summary>
    public bool Finished => Stage is UploadStage.Running or UploadStage.Failed;

    /// <summary>The longest program name: NAME.COM must fit the BIOS's 13-character file names.</summary>
    public const int MaxProgramName = 13 - 4;

    /// <summary>
    /// A file name the BIOS accepts for a program: letters and digits, upper case, starting with a
    /// letter, at most <see cref="MaxProgramName"/> characters, from the program's name.
    /// </summary>
    public static string FileNameFor(string programName)
    {
        var sb = new StringBuilder();
        foreach (char c in programName.ToUpperInvariant())
        {
            if (char.IsAsciiLetterOrDigit(c)) sb.Append(c);
        }
        if (sb.Length == 0 || !char.IsAsciiLetter(sb[0])) sb.Insert(0, 'A');
        return sb.Length > MaxProgramName ? sb.ToString(0, MaxProgramName) : sb.ToString();
    }

    /// <summary>True if <see cref="FileNameFor"/> had to drop letters or digits from the name.</summary>
    public static bool IsShortened(string programName) =>
        FileNameFor(programName).Length < programName.Count(char.IsAsciiLetterOrDigit);

    /// <summary>
    /// A file name the BIOS accepts for a data file, from a host file's name: upper case letters and
    /// digits, one '.', at most 13 characters (HELLO.C, MYPROGV2.ASM).
    /// </summary>
    public static string BoardFileName(string hostFileName)
    {
        string name = hostFileName[(hostFileName.LastIndexOfAny(new[] { '/', '\\' }) + 1)..];
        int dot = name.LastIndexOf('.');
        string Clean(string part, int max) =>
            new string(part.ToUpperInvariant().Where(char.IsAsciiLetterOrDigit).Take(max).ToArray());
        string ext = dot >= 0 ? Clean(name[(dot + 1)..], 3) : "";
        string stem = Clean(dot >= 0 ? name[..dot] : name, ext.Length > 0 ? 12 - ext.Length : 13);
        if (stem.Length == 0) stem = "FILE";
        return ext.Length > 0 ? $"{stem}.{ext}" : stem;
    }

    /// <summary>
    /// True for an Intel HEX file (a .hex name and text that starts with ':'): Copy File to Board
    /// installs it as a program with the BIOS HEX command instead of copying its text.
    /// </summary>
    public static bool IsIntelHex(string path, byte[] bytes)
    {
        if (!path.EndsWith(".hex", StringComparison.OrdinalIgnoreCase)) return false;
        foreach (byte b in bytes)
        {
            if (b is (byte)' ' or (byte)'\t' or (byte)'\r' or (byte)'\n') continue;
            return b == (byte)':';
        }
        return false;
    }

    /// <summary>
    /// The size of the program an Intel HEX text holds: the data bytes of its data records (type 00),
    /// not the size of the text. Lines that are not records are skipped.
    /// </summary>
    public static int HexProgramSize(string hex)
    {
        int total = 0;
        foreach (string raw in hex.Split('\n'))
        {
            string line = raw.Trim();
            if (line.Length < 11 || line[0] != ':') continue;
            if (!int.TryParse(line.AsSpan(1, 2), System.Globalization.NumberStyles.HexNumber, null, out int count)) continue;
            if (line.Substring(7, 2) == "00") total += count;
        }
        return total;
    }

    /// <summary>Bytes as the RECEIVE applet takes them: hex digit pairs, 32 bytes to a line, then '.'.</summary>
    public static string ReceivePayload(byte[] bytes)
    {
        var sb = new StringBuilder(bytes.Length * 2 + bytes.Length / 16 + 4);
        for (int i = 0; i < bytes.Length; i++)
        {
            sb.Append(bytes[i].ToString("X2"));
            if (i % 32 == 31) sb.Append('\r');
        }
        sb.Append('.');
        return sb.ToString();
    }

    /// <summary>Takes text the board printed; returns text to type, or null.</summary>
    public string? OnOutput(string text)
    {
        if (Finished || text.Length == 0) return null;
        seen.Append(text);
        string all = seen.ToString();
        bool atPrompt = all.EndsWith("> ", StringComparison.Ordinal);
        switch (Stage)
        {
            case UploadStage.WaitingForPrompt:
                if (!atPrompt) return null;
                seen.Clear();
                if (FormatFirst)
                {
                    Stage = UploadStage.Formatting;
                    return "FORMAT\r";
                }
                Stage = UploadStage.Deleting;
                return $"DEL {Name}.COM\r";

            case UploadStage.Formatting:
                if (all.Contains("Y/N", StringComparison.Ordinal))
                {
                    seen.Clear();
                    return "Y";
                }
                if (!atPrompt) return null;
                seen.Clear();
                Stage = UploadStage.Deleting;
                return $"DEL {Name}.COM\r";

            case UploadStage.Deleting:
                if (!atPrompt || !all.Contains('\n')) return null;  // "FILE NOT FOUND" is fine
                seen.Clear();
                Stage = UploadStage.SentHexCommand;
                return $"HEX {Name}\r";

            case UploadStage.SentHexCommand:
                if (all.Contains("Y/N", StringComparison.Ordinal))
                {
                    seen.Clear();
                    return "Y";
                }
                if (all.Contains("READY FOR HEX", StringComparison.Ordinal)
                    || (all.Replace("\r", "").Contains($"HEX {Name}\n", StringComparison.Ordinal) && !atPrompt && !HasError(all)))
                {
                    seen.Clear();
                    Stage = UploadStage.SendingHex;
                    return hex;
                }
                if (atPrompt && all.Contains('\n'))
                    return Fail(all);
                return null;

            case UploadStage.SendingHex:
                if (!atPrompt) return null;
                if (HasError(all)) return Fail(all);
                seen.Clear();
                if (!Run)
                {
                    Stage = UploadStage.Running;    // installed; nothing is typed
                    return null;
                }
                Stage = Payload == null ? UploadStage.Running : UploadStage.WaitingForReady;
                return $"{RunCommand}\r";

            case UploadStage.WaitingForReady:
                if (all.Contains("READY", StringComparison.Ordinal))
                {
                    seen.Clear();
                    Stage = UploadStage.SendingPayload;
                    return Payload;
                }
                if (atPrompt && all.Contains('\n'))
                    return Fail(all);
                return null;

            case UploadStage.SendingPayload:
                if (!atPrompt) return null;
                ResultText = all.Replace("\r", "").Trim('\n', ' ', '>').Trim();
                if (ResultText.Contains("FAIL", StringComparison.Ordinal) || ResultText.Contains("ERROR", StringComparison.Ordinal))
                    return Fail(all);
                Stage = UploadStage.Running;
                return null;
        }
        return null;
    }

    /// <summary>The BIOSes' failure messages (ERROR …, BAD HEX, EEPROM FULL, DIRECTORY FULL, … NOT FOUND).</summary>
    private static bool HasError(string text) =>
        text.Contains("ERROR", StringComparison.Ordinal) || text.Contains("BAD HEX", StringComparison.Ordinal)
        || text.Contains("FULL", StringComparison.Ordinal) || text.Contains("NOT FOUND", StringComparison.Ordinal)
        || text.Contains("ILLEGAL", StringComparison.Ordinal) || text.Contains("EXPECTED", StringComparison.Ordinal);

    private string? Fail(string text)
    {
        FailureText = text.Replace("\r", "").Trim('\n', ' ', '>');
        Stage = UploadStage.Failed;
        return null;
    }
}
