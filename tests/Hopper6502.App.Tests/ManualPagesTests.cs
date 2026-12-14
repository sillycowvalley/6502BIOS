using System.Text.RegularExpressions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The manual (Docs/Man/manN/name.N, which Install /usr puts in /usr/man for man) describes the
/// programs /bin holds: every one has its page, and the shell's own commands are in sh(1). A
/// program and its page state one interface, so where the program states its own (a
/// <c>"usage: ..."</c> string in its source) the SYNOPSIS of the page of the command it names
/// reads the same, as one of its forms (forms are separated by <c>.br</c>). The SYNOPSIS is read
/// as man shows it without its fonts: lines joined by single spaces, .B and .I joining their
/// arguments with spaces and the two-font macros (.BR, .RI, ...) with none, the escapes taken out.
/// A page uses only the macros man knows, and a reference to another page, <c>name(n)</c>, names
/// a page that is there.
/// </summary>
public class ManualPagesTests
{
    private static string ManRoot => Path.Combine(TestPaths.Root, "Docs", "Man");

    private static string PagePath(string name, int section) => Path.Combine(ManRoot, $"man{section}", $"{name}.{section}");

    private static IEnumerable<string> AllPages() =>
        Directory.GetDirectories(ManRoot, "man*").SelectMany(Directory.GetFiles).OrderBy(p => p, StringComparer.Ordinal);

    /// <summary>The programs Install /bin puts in /bin: (name, source).</summary>
    private static List<(string Name, string Source)> Programs() =>
        BinPrograms.Sources().Select(s => (BiosShell.Unix.ProgramName(BuildService.DeclaredName(File.ReadAllText(s)) ?? Path.GetFileNameWithoutExtension(s)), s)).ToList();

    private static readonly HashSet<string> Macros = new(StringComparer.Ordinal)
    {
        "TH", "SH", "SS", "PP", "LP", "P", "TP", "IP", "RS", "RE", "B", "I", "BR", "RB", "BI", "IB", "IR", "RI", "nf", "fi", "br", "sp",
    };

    [Fact]
    public void EveryProgramInBinHasAPage()
    {
        var programs = Programs();
        Assert.True(programs.Count >= 21, $"{programs.Count} programs");
        string[] missing = programs.Where(p => !File.Exists(PagePath(p.Name, 1))).Select(p => p.Name).ToArray();
        Assert.True(missing.Length == 0, "no page in Docs/Man/man1 for " + string.Join(", ", missing));
        Assert.True(File.Exists(PagePath("sh", 1)), "no page for the shell's own commands, sh(1)");
    }

    [Fact]
    public void EachSynopsisReadsAsTheProgramsUsage()
    {
        int checkedUsages = 0;
        foreach (var (_, source) in Programs())
        {
            foreach (Match m in Regex.Matches(File.ReadAllText(source), "\"usage: ([^\"]*)\""))
            {
                string usage = m.Groups[1].Value.Replace("\\n", "").Trim();
                string command = usage.Split(' ')[0];
                string page = PagePath(command, 1);
                Assert.True(File.Exists(page), $"{Path.GetFileName(source)}: no page for {command}");
                var forms = Synopsis(File.ReadAllText(page));
                Assert.True(forms.Contains(usage), $"{command}(1): SYNOPSIS reads \"{string.Join("\" / \"", forms)}\", the program \"{usage}\"");
                checkedUsages++;
            }
        }
        Assert.True(checkedUsages >= 3, $"{checkedUsages} usage messages");
    }

    [Fact]
    public void PagesUseOnlyMansMacros()
    {
        foreach (string page in AllPages())
        {
            string[] lines = File.ReadAllText(page).Replace("\r", "").Split('\n');
            Assert.StartsWith(".TH ", lines[0]);
            foreach (string line in lines.Where(l => l.StartsWith('.')))
            {
                string name = line[1..].Split(' ')[0];
                Assert.True(Macros.Contains(name) || name.StartsWith("\\\"", StringComparison.Ordinal),
                    $"{Path.GetFileName(page)}: man does not know .{name}");
            }
            Assert.DoesNotContain(lines, l => l.Length > 160);                // man's word buffer
        }
    }

    [Fact]
    public void ReferencesNamePagesThatAreThere()
    {
        foreach (string page in AllPages())
        {
            foreach (Match m in Regex.Matches(File.ReadAllText(page), @"^\.[BI]R (\S+) \((\d)\)", RegexOptions.Multiline))
            {
                Assert.True(File.Exists(PagePath(m.Groups[1].Value, int.Parse(m.Groups[2].Value))),
                    $"{Path.GetFileName(page)} refers to {m.Groups[1].Value}({m.Groups[2].Value}), which has no page");
            }
        }
    }

    [Fact]
    public void InstallUsrSendsThePages()
    {
        var files = UsrFiles.Find();
        foreach (string page in Directory.GetFiles(Path.Combine(ManRoot, "man1")))
        {
            Assert.Contains(files, f => f.Path == "/usr/man/man1/" + Path.GetFileName(page));
        }
        Assert.Contains("/usr/man/man1", UsrFiles.Folders);
    }

    /// <summary>The SYNOPSIS's forms, as man shows them without fonts.</summary>
    public static List<string> Synopsis(string page)
    {
        var forms = new List<string>();
        var words = new List<string>();
        bool inSynopsis = false;
        foreach (string line in page.Replace("\r", "").Split('\n'))
        {
            if (line.StartsWith(".SH", StringComparison.Ordinal))
            {
                if (inSynopsis) break;
                inSynopsis = line.Trim() == ".SH SYNOPSIS";
                continue;
            }
            if (!inSynopsis) continue;
            if (line.StartsWith('.'))
            {
                string name = line[1..].Split(' ')[0];
                var args = Arguments(line[(1 + name.Length)..]);
                if (name == "br")
                {
                    forms.Add(string.Join(" ", words));
                    words.Clear();
                }
                else if (name is "B" or "I") words.Add(string.Join(" ", args.Select(Text)));
                else if (Macros.Contains(name) && name.Length == 2 && name.All(c => c is 'B' or 'I' or 'R')) words.Add(string.Concat(args.Select(Text)));
            }
            else if (line.Length > 0) words.Add(Text(line));
        }
        forms.Add(string.Join(" ", words));
        return forms.Select(f => Regex.Replace(f, " +", " ").Trim()).ToList();
    }

    private static List<string> Arguments(string rest)
    {
        var args = new List<string>();
        foreach (Match m in Regex.Matches(rest, "\"([^\"]*)\"?|(\\S+)")) args.Add(m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value);
        return args;
    }

    private static string Text(string s) =>
        Regex.Replace(s, @"\\f[BIRP]", "").Replace("\\-", "-").Replace("\\e", "\\").Replace("\\&", "").Replace("\\ ", " ");
}
