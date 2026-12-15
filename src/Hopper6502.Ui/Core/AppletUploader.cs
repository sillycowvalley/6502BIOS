using System.Text;

namespace Hopper6502;

/// <summary>Where an applet upload has got to.</summary>
public enum UploadStage { WaitingForPrompt, Formatting, Deleting, SentHexCommand, SendingHex, WaitingForReady, SendingPayload, Running, Failed }

/// <summary>
/// Types an applet into the BIOS the way a person would at a terminal (Docs/Shell.md), in the
/// board's shell (<see cref="BiosShell"/>): waits for the prompt, on v3 deletes any old
/// <c>NAME.COM</c> (on v2 answers hex's "overwrite?" question instead), sends <c>hex name</c>,
/// sends the Intel HEX once the BIOS has taken the command, waits for the prompt again (an error
/// message there means it failed) and then runs the applet by typing its name (and any
/// arguments). An unformatted disk is first prepared with <c>format</c> (and y). With a payload, it then waits for the applet to print <c>READY</c>, sends
/// the payload and waits for the prompt (Copy File to Board, with the RECEIVE applet). Without
/// running, it stops at the prompt after the upload (Copy File to Board with a .hex file).
/// Feed it what the board prints; send what it returns.
/// UI-free.
/// </summary>
public sealed class AppletUploader
{
    private readonly StringBuilder seen = new();
    private readonly string hex;

    /// <summary>An upload of an applet's Intel HEX under a file name.</summary>
    /// <param name="name">The applet's name (on v2 its file name; on v3 NAME.COM on the disk).</param>
    /// <param name="hex">Its Intel HEX.</param>
    /// <param name="formatFirst">Format the disk first (it holds no file system).</param>
    /// <param name="arguments">Typed after the name to run it, such as HELLO for <c>VM HELLO</c>.</param>
    /// <param name="payload">Sent when the applet prints READY; the upload ends at the next prompt.</param>
    /// <param name="run">Run the applet after the upload (false: only install it).</param>
    /// <param name="shell">The board's shell: v2's Unix-style shell (the default) or v3's.</param>
    public AppletUploader(string name, string hex, bool formatFirst = false, string? arguments = null, string? payload = null, bool run = true, BiosShell? shell = null)
    {
        Run = run;
        Name = name;
        this.hex = hex;
        Shell = shell ?? BiosShell.Unix;
        FormatFirst = formatFirst;
        Arguments = Shell.Arguments(arguments);
        Payload = payload;
    }

    /// <summary>The shell typed into.</summary>
    public BiosShell Shell { get; }

    /// <summary>The program's file name on the disk (v2: the name; v3: NAME.COM).</summary>
    public string FileName => Shell.ProgramFile(Name);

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

    /// <summary>True when the disk holds no file system and is formatted before the upload.</summary>
    public bool FormatFirst { get; }

    /// <summary>The applet's name, as typed at the prompt.</summary>
    public string Name { get; }

    public UploadStage Stage { get; private set; } = UploadStage.WaitingForPrompt;

    /// <summary>What the BIOS said when the upload failed.</summary>
    public string FailureText { get; private set; } = "";

    /// <summary>True once the upload is over, run or failed.</summary>
    public bool Finished => Stage is UploadStage.Running or UploadStage.Failed;

    /// <summary>A program's name on the board, from its own (<see cref="BiosShell.ProgramName"/>; v2 unless a shell is given).</summary>
    public static string FileNameFor(string programName, BiosShell? shell = null) => (shell ?? BiosShell.Unix).ProgramName(programName);

    /// <summary>True if <see cref="FileNameFor"/> had to drop letters or digits from the name.</summary>
    public static bool IsShortened(string programName, BiosShell? shell = null) => (shell ?? BiosShell.Unix).IsShortened(programName);

    /// <summary>A data file's name on the board, from a host file's (<see cref="BiosShell.DataFileName"/>; v2 unless a shell is given).</summary>
    public static string BoardFileName(string hostFileName, BiosShell? shell = null) => (shell ?? BiosShell.Unix).DataFileName(hostFileName);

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
        bool atPrompt = Shell.EndsWithPrompt(all);
        switch (Stage)
        {
            case UploadStage.WaitingForPrompt:
                if (!atPrompt) return null;
                seen.Clear();
                if (FormatFirst)
                {
                    Stage = UploadStage.Formatting;
                    return Shell.Format + "\r";
                }
                return AfterFormat();

            case UploadStage.Formatting:
                if (all.Contains("Y/N", StringComparison.OrdinalIgnoreCase))
                {
                    seen.Clear();
                    return Shell.Yes;
                }
                if (!atPrompt) return null;
                seen.Clear();
                return AfterFormat();

            case UploadStage.Deleting:
                if (!atPrompt || !all.Contains('\n')) return null;  // "FILE NOT FOUND" is fine
                seen.Clear();
                Stage = UploadStage.SentHexCommand;
                return Shell.Hex(Name) + "\r";

            case UploadStage.SentHexCommand:
                if (all.Contains("Y/N", StringComparison.OrdinalIgnoreCase))
                {
                    seen.Clear();
                    return Shell.Yes;
                }
                // the BIOS took the command: its echo, or (after "overwrite?") "send hex:"
                bool taken = all.Replace("\r", "").Contains(Shell.Hex(Name) + "\n", StringComparison.Ordinal)
                    || all.Contains("SEND HEX:", StringComparison.OrdinalIgnoreCase);
                if (taken && !atPrompt && !HasError(all))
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
                if (all.Contains("ready", StringComparison.OrdinalIgnoreCase))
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
                ResultText = PromptRemoved(all.Replace("\r", "")).Trim('\n', ' ', '>').Trim();
                if (ResultText.Contains("fail", StringComparison.OrdinalIgnoreCase) || ResultText.Contains("error", StringComparison.OrdinalIgnoreCase))
                    return Fail(all);
                Stage = UploadStage.Running;
                return null;
        }
        return null;
    }

    /// <summary>True when the program is on the card already (no Intel HEX): it is only run.</summary>
    public bool OnCard => hex.Length == 0;

    /// <summary>After the format (or without one): v3 deletes the old copy first; v2 goes straight to hex.</summary>
    private string AfterFormat()
    {
        if (OnCard)
        {
            Stage = UploadStage.Running;
            return $"{RunCommand}\r";
        }
        string? delete = Shell.Delete(Name);
        if (delete != null)
        {
            Stage = UploadStage.Deleting;
            return delete + "\r";
        }
        Stage = UploadStage.SentHexCommand;
        return Shell.Hex(Name) + "\r";
    }

    /// <summary>The BIOSes' failure messages (ERROR …, BAD HEX, DISK FULL, DIRECTORY FULL, … NOT FOUND), either case.</summary>
    private static bool HasError(string text) => BiosShell.HasError(text);

    /// <summary>Text without the prompt's line at its end.</summary>
    private string PromptRemoved(string text)
    {
        if (!Shell.IsUnix) return text;
        int line = text.TrimEnd().LastIndexOf('\n');
        return line >= 0 ? text[..line] : (Shell.EndsWithPrompt(text) ? "" : text);
    }

    private string? Fail(string text)
    {
        FailureText = PromptRemoved(text.Replace("\r", "")).Trim('\n', ' ', '>');
        Stage = UploadStage.Failed;
        return null;
    }
}
