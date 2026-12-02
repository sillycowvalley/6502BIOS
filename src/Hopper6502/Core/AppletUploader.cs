using System.Text;

namespace Hopper6502;

/// <summary>Where an applet upload has got to.</summary>
public enum UploadStage { WaitingForPrompt, Formatting, SentHexCommand, SendingHex, Running, Failed }

/// <summary>
/// Types an applet into the BIOS the way a person would at a terminal (Docs/Shell.md): waits
/// for the <c>&gt; </c> prompt, sends <c>HEX NAME</c>, answers Y if the BIOS asks to overwrite,
/// sends the Intel HEX when it says <c>READY FOR HEX</c>, waits for the prompt again and then
/// runs the applet by typing its name. A blank EEPROM is first prepared with <c>FORMAT</c> (and Y).
/// Feed it what the board prints; send what it returns.
/// UI-free.
/// </summary>
public sealed class AppletUploader
{
    private readonly StringBuilder seen = new();
    private readonly string hex;

    /// <summary>An upload of an applet's Intel HEX under a file name (NAME.COM on the EEPROM).</summary>
    public AppletUploader(string name, string hex, bool formatFirst = false)
    {
        Name = name;
        this.hex = hex;
        FormatFirst = formatFirst;
    }

    /// <summary>True when the EEPROM is blank and is formatted before the upload.</summary>
    public bool FormatFirst { get; }

    /// <summary>The applet's name, as typed at the prompt.</summary>
    public string Name { get; }

    public UploadStage Stage { get; private set; } = UploadStage.WaitingForPrompt;

    /// <summary>What the BIOS said when the upload failed.</summary>
    public string FailureText { get; private set; } = "";

    /// <summary>True once the upload is over, run or failed.</summary>
    public bool Finished => Stage is UploadStage.Running or UploadStage.Failed;

    /// <summary>
    /// A file name the BIOS accepts for a program: letters and digits, upper case, at most 8
    /// characters (NAME.COM must fit the 13-character limit), from the program's name.
    /// </summary>
    public static string FileNameFor(string programName)
    {
        var sb = new StringBuilder();
        foreach (char c in programName.ToUpperInvariant())
        {
            if (char.IsAsciiLetterOrDigit(c)) sb.Append(c);
            if (sb.Length == 8) break;
        }
        if (sb.Length == 0 || !char.IsAsciiLetter(sb[0])) sb.Insert(0, 'A');
        return sb.Length > 8 ? sb.ToString(0, 8) : sb.ToString();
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
                Stage = UploadStage.SentHexCommand;
                return $"HEX {Name}\r";

            case UploadStage.Formatting:
                if (all.Contains("Y/N", StringComparison.Ordinal))
                {
                    seen.Clear();
                    return "Y";
                }
                if (!atPrompt) return null;
                seen.Clear();
                Stage = UploadStage.SentHexCommand;
                return $"HEX {Name}\r";

            case UploadStage.SentHexCommand:
                if (all.Contains("Y/N", StringComparison.Ordinal))
                {
                    seen.Clear();
                    return "Y";
                }
                if (all.Contains("READY FOR HEX", StringComparison.Ordinal))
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
                if (!all.Contains("HEX:", StringComparison.Ordinal) || all.Contains("ERROR", StringComparison.Ordinal))
                    return Fail(all);
                seen.Clear();
                Stage = UploadStage.Running;
                return $"{Name}\r";
        }
        return null;
    }

    private string? Fail(string text)
    {
        FailureText = text.Replace("\r", "").Trim('\n', ' ', '>');
        Stage = UploadStage.Failed;
        return null;
    }
}
