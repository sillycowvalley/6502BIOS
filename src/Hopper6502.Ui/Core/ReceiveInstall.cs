using System.Text;

namespace Hopper6502;

/// <summary>
/// Install /bin and Install /usr on the v2 board, typed as a person would at a terminal: formats a
/// blank card first if asked, makes the folders with <c>mkdir</c> (one that exists is fine),
/// for Install /usr removes the unit images an older Install /usr left in <c>/usr/include</c> (found
/// with <c>ls</c>, removed with <c>rm</c>; none is the usual case), installs <c>/bin/receive</c> with the
/// BIOS's <c>hex</c> if given its Intel HEX, then types
/// <c>receive</c> and, when the board says ready, sends the files packed (<see cref="PackedTransfer"/>),
/// one at a time: the next only once the board says "saved" for the last, so nothing arrives while
/// the board writes the card (a USB adapter may ignore CTS), and the stream's end after the last.
/// Done when the prompt comes back with every file saved. Stops at the first error: after receive's
/// "bad data" or "save failed" it sends only the end, which ends receive's reading of the rest. Board text passes through. The same for the emulated board and the real one. UI-free.
/// </summary>
public sealed class ReceiveInstall
{
    private enum Step { Format, Folders, Listing, Removing, ReceiverCommand, ReceiverHex, Command, Stream, Finished }

    private readonly IReadOnlyList<PackedFile> files;
    private readonly IReadOnlyList<string> folders;
    private readonly string? receiverHex;
    private readonly bool formatFirst;
    private readonly bool removeOldImages;
    private readonly List<string> includeFolders = new();   // the folders ls found in /usr/include
    private readonly List<string> oldImages = new();        // the old files found
    private int removed;                                    // of oldImages, given to rm so far
    private int listed;                                     // -1: /usr/include, else includeFolders[listed]
    private readonly StringBuilder seen = new();
    private Step step;
    private int folder;
    private int saved;
    private bool failed;            // receive reported an error: nothing more is sent
    private string? echo;           // the command typed last, until the board has echoed it

    /// <param name="files">The files, sent in this order.</param>
    /// <param name="folders">Made first, each after the one it goes in.</param>
    /// <param name="receiverHex">The Intel HEX of receive, installed as /bin/receive first (null: the card has it).</param>
    /// <param name="formatFirst">The card holds no file system: format it first.</param>
    /// <param name="removeOldImages">After the folders, remove the unit images an older Install /usr
    /// left in /usr/include (<see cref="OldImages"/>).</param>
    public ReceiveInstall(IReadOnlyList<PackedFile> files, IReadOnlyList<string>? folders = null, string? receiverHex = null, bool formatFirst = false, bool removeOldImages = false)
    {
        this.files = files;
        this.folders = folders ?? Array.Empty<string>();
        this.receiverHex = receiverHex;
        this.formatFirst = formatFirst;
        this.removeOldImages = removeOldImages;
        records = files.Select(f => PackedTransfer.Escaped(PackedTransfer.Record(f))).ToArray();
    }

    /// <summary>Install /usr: the folders, the old images' removal, then the files (data files).</summary>
    public static ReceiveInstall Usr(IReadOnlyList<UsrFile> files) =>
        new(files.Select(f => new PackedFile(f.Path, 0, f.Data)).ToList(), UsrFiles.Folders, removeOldImages: true);

    /// <summary>
    /// The files an Install /usr before the images moved to /usr/lib (Docs/AsmUnits.md) left on
    /// the card, found among the names <c>ls</c> printed: <c>/usr/include/images</c> and every
    /// <c>/usr/include/folder/name.u</c>. Nothing else is ever removed.
    /// </summary>
    public IReadOnlyList<string> OldImages => oldImages;

    /// <summary>The names ls printed (a folder's with "/" after it), without the prompt's line.</summary>
    private static IEnumerable<string> Listed(string text) =>
        text.Split('\n').SkipLast(1).SelectMany(l => l.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries));

    private static bool IsName(string name) => name.Length > 0 && name.All(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-');

    /// <summary>
    /// Install /bin: receive with hex, then every other program (executable) through it. Null if
    /// receive is not among the programs.
    /// </summary>
    public static ReceiveInstall? Bin(IReadOnlyList<BinProgram> programs, bool formatFirst = false)
    {
        var receiver = programs.FirstOrDefault(p => p.Name == "receive");
        if (receiver == null) return null;
        var rest = programs.Where(p => p != receiver).Select(p => new PackedFile("/bin/" + p.Name, CardWriter.Executable, p.Result.Image)).ToList();
        return new ReceiveInstall(rest, null, receiver.Result.ToIntelHex(), formatFirst);
    }

    /// <summary>The files sent through receive (not receive itself).</summary>
    public IReadOnlyList<PackedFile> Files => files;

    /// <summary>The bytes the stream puts on the line.</summary>
    public int StreamLength => records.Sum(r => r.Length) + 1;

    private readonly byte[][] records;     // each file as it goes on the line

    /// <summary>True once every file is on the board.</summary>
    public bool Done => step == Step.Finished && Error == null;

    /// <summary>Why it stopped, or null.</summary>
    public string? Error { get; private set; }

    /// <summary>True while it is still installing.</summary>
    public bool Running => step != Step.Finished && Error == null;

    /// <summary>Files saved so far (receive's "saved" lines).</summary>
    public int Installed => saved;

    /// <summary>For the status line: "Installing /usr/src/c/hello.c (1 of 20)".</summary>
    public string Progress => step switch
    {
        Step.Format => "Formatting the card",
        Step.Folders => $"Making {folders[folder]}",
        Step.Listing or Step.Removing => "Removing old unit images from /usr/include",
        Step.ReceiverCommand or Step.ReceiverHex => "Installing /bin/receive",
        Step.Command => "Starting receive",
        Step.Stream when saved < files.Count => $"Installing {files[saved].Path} ({saved + 1} of {files.Count})",
        _ => $"Installed {files.Count} files.",
    };

    /// <summary>The bytes that start it.</summary>
    public byte[] Start()
    {
        if (formatFirst)
        {
            step = Step.Format;
            return Type(Step.Format, BiosShell.Unix.Format);
        }
        return AfterFormat();
    }

    private byte[] AfterFormat()
    {
        folder = 0;
        return folders.Count > 0 ? Type(Step.Folders, "mkdir " + folders[0]) : AfterFolders();
    }

    private byte[] AfterFolders()
    {
        if (!removeOldImages) return AfterRemoving();
        listed = -1;
        return Type(Step.Listing, "ls /usr/include");
    }

    // rm as many as fit the shell's line (63 characters) at a time
    private byte[] NextRemove()
    {
        if (removed == oldImages.Count) return AfterRemoving();
        var line = new StringBuilder("rm");
        int first = removed;
        while (removed < oldImages.Count && (removed == first || line.Length + 1 + oldImages[removed].Length <= BiosShell.Unix.MaxLine))
            line.Append(' ').Append(oldImages[removed++]);
        return Type(Step.Removing, line.ToString());
    }

    private byte[] AfterRemoving() => receiverHex != null ? Type(Step.ReceiverCommand, BiosShell.Unix.Hex("/bin/receive")) : AfterReceiver();

    private byte[] AfterReceiver()
    {
        if (files.Count == 0)
        {
            step = Step.Finished;
            return Array.Empty<byte>();
        }
        return Type(Step.Command, "receive");
    }

    private byte[] Type(Step next, string line)
    {
        step = next;
        seen.Clear();
        echo = line;
        return Encoding.ASCII.GetBytes(line + "\r");
    }

    private void Clear()
    {
        seen.Clear();
        echo = null;
    }

    private byte[] Fail(string error)
    {
        Error = error;
        return Array.Empty<byte>();
    }

    /// <summary>A byte from the board (show it). Returns what to send back, if anything.</summary>
    public byte[] OnReceived(byte b)
    {
        if (!Running) return Array.Empty<byte>();
        seen.Append((char)b);
        if (b != (byte)'\n' && b != (byte)' ' && b != (byte)'?' && b != (byte)':') return Array.Empty<byte>();   // nothing to decide yet
        string text = seen.ToString().Replace("\r", "");
        if (echo != null)
        {
            // what the board says to this command comes after its echo (a prompt before it is an
            // earlier command's)
            int at = text.IndexOf(echo + "\n", StringComparison.Ordinal);
            if (at < 0) return Array.Empty<byte>();
            text = text[(at + echo.Length + 1)..];
        }
        bool atPrompt = BiosShell.Unix.EndsWithPrompt(text);
        switch (step)
        {
            case Step.Format:
                if (text.Contains("y/n", StringComparison.OrdinalIgnoreCase))
                {
                    Clear();
                    return Encoding.ASCII.GetBytes(BiosShell.Unix.Yes);
                }
                if (!atPrompt) return Array.Empty<byte>();
                if (BiosShell.HasError(text)) return Fail($"format: {text.Trim()}");
                return AfterFormat();

            case Step.Folders:
                if (!atPrompt) return Array.Empty<byte>();
                if (text.Contains("not found", StringComparison.OrdinalIgnoreCase)) return Fail("mkdir is not in /bin: Install /bin first.");
                folder++;                                                       // "file exists" is fine
                return folder < folders.Count ? Type(Step.Folders, "mkdir " + folders[folder]) : AfterFolders();

            case Step.Listing:
                if (!atPrompt) return Array.Empty<byte>();
                var names = Listed(text).ToList();                              // an error prints no such names
                if (listed < 0)
                {
                    includeFolders.AddRange(names.Where(n => n.EndsWith('/') && IsName(n[..^1])).Select(n => n[..^1]));
                    if (names.Contains("images")) oldImages.Add("/usr/include/images");
                }
                else
                {
                    string at = "/usr/include/" + includeFolders[listed] + "/";
                    oldImages.AddRange(names.Where(n => n.EndsWith(".u", StringComparison.Ordinal) && n.Length > 2 && IsName(n)).Select(n => at + n));
                }
                listed++;
                return listed < includeFolders.Count ? Type(Step.Listing, $"ls /usr/include/{includeFolders[listed]}") : NextRemove();

            case Step.Removing:
                // rm reports a file it cannot remove and goes on: nothing here stops the install
                return atPrompt ? NextRemove() : Array.Empty<byte>();

            case Step.ReceiverCommand:
                if (text.EndsWith("(y/n)? ", StringComparison.OrdinalIgnoreCase))
                {
                    Clear();
                    return Encoding.ASCII.GetBytes(BiosShell.Unix.Yes);
                }
                if (text.EndsWith("send hex:\n", StringComparison.OrdinalIgnoreCase))
                {
                    step = Step.ReceiverHex;
                    Clear();
                    return Encoding.ASCII.GetBytes(receiverHex!);
                }
                if (atPrompt) return Fail($"hex /bin/receive: {text.Trim()}");
                return Array.Empty<byte>();

            case Step.ReceiverHex:
                if (!BiosShell.Unix.EndsWithPrompt(text)) return Array.Empty<byte>();
                if (BiosShell.HasError(text)) return Fail($"hex /bin/receive: {text.Trim()}");
                return AfterReceiver();

            case Step.Command:
                if (text.EndsWith("ready\n", StringComparison.OrdinalIgnoreCase))
                {
                    step = Step.Stream;
                    Clear();
                    return records[0];
                }
                if (!atPrompt) return Array.Empty<byte>();
                if (text.Contains("not found", StringComparison.OrdinalIgnoreCase)) return Fail("receive is not in /bin: Install /bin first.");
                if (text.Contains("usage", StringComparison.OrdinalIgnoreCase)) return Fail("/bin/receive is an older one that takes only hex: Install /bin first.");
                return Fail($"receive: {text.Trim()}");

            default:
                if (b == (byte)'\n')
                {
                    int line = text.TrimEnd('\n').LastIndexOf('\n');
                    string last = text[(line + 1)..].TrimEnd('\n');
                    if (failed) return Array.Empty<byte>();
                    if (last.StartsWith("saved ", StringComparison.Ordinal))
                    {
                        saved++;
                        return saved < files.Count ? records[saved] : new[] { PackedTransfer.End };
                    }
                    if (last.Length == 0) return Array.Empty<byte>();
                    // an error: send nothing more; receive reads to the end after these two
                    failed = true;
                    bool draining = last.StartsWith("bad data ", StringComparison.Ordinal) || last.StartsWith("save failed ", StringComparison.Ordinal);
                    return draining ? new[] { PackedTransfer.End } : Array.Empty<byte>();
                }
                if (!atPrompt) return Array.Empty<byte>();
                string said = OtherLines(text);
                if (saved != files.Count || said.Length > 0)
                    return Fail($"receive stopped after {saved} of {files.Count} files: {said}");
                step = Step.Finished;
                return Array.Empty<byte>();
        }
    }

    // what receive said besides its "saved" lines (an error), without the prompt
    private static string OtherLines(string text) =>
        string.Join(" ", text.Split('\n').SkipLast(1).Select(l => l.Trim()).Where(l => l.Length > 0 && !l.StartsWith("saved ", StringComparison.Ordinal)));
}
