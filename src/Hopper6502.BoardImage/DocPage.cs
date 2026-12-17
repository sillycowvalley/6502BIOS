using System.Net;
using Markdig;
using Markdig.Extensions.AutoIdentifiers;
using Markdig.Syntax;
using Markdig.Syntax.Inlines;

namespace Hopper6502;

/// <summary>
/// A document of the repository as a page of its own on the public site (docs/), made from its
/// Markdown each time the board page is built, so the page always follows the document. Plain
/// HTML and CSS, no script; light or dark as the reader's system is; readable on a phone.
/// The repository is private: a link into it (another .md, a source file) becomes its text,
/// unless the site publishes that document too (<see cref="Pages"/>); links within the page and
/// to other sites stay. The Open issues section (the repository's working list) is left out.
/// </summary>
public static class DocPage
{
    /// <summary>The documents published, by their path in the repository, and their page in docs/.</summary>
    public static readonly (string Source, string Page)[] Pages =
    {
        ("Applets/C/Docs/CC.md", "cc.html"),
        ("Applets/C/Docs/CProject.md", "c.html"),
        ("Docs/Asm.md", "asm.html"),
        ("Docs/API.md", "api.html"),
        ("Docs/Shell.md", "shell.html"),
    };

    /// <summary>Writes every page of <see cref="Pages"/> into the folder (docs/ of the site).</summary>
    public static void WriteAll(string root, string folder)
    {
        Directory.CreateDirectory(folder);
        foreach (var (source, page) in Pages)
            File.WriteAllText(Path.Combine(folder, page), Render(File.ReadAllText(Path.Combine(root, source)), source));
    }

    /// <summary>The page for a document: <paramref name="source"/> is its path in the repository, which relative links start from.</summary>
    public static string Render(string markdown, string source)
    {
        var pipeline = new MarkdownPipelineBuilder()
            .UsePipeTables()
            .DisableHtml()
            .UseAutoIdentifiers(AutoIdentifierOptions.GitHub)
            .Build();
        var document = Markdown.Parse(markdown, pipeline);
        // the Open issues section is the repository's working list, not for the public page
        for (int i = 0; i < document.Count; i++)
        {
            if (document[i] is not HeadingBlock { Level: 2 } open || HeadingText(open) != "Open issues") continue;
            document.RemoveAt(i);
            while (i < document.Count && document[i] is not HeadingBlock { Level: <= 2 }) document.RemoveAt(i);
            i--;
        }
        foreach (var link in document.Descendants<LinkInline>().ToList())
        {
            if (link.IsImage || link.Url == null) continue;
            string? target = Target(link.Url, source);
            if (target != null) { link.Url = target; continue; }
            // a link into the private repository: its text alone
            var inline = link.FirstChild;
            while (inline != null)
            {
                var next = inline.NextSibling;
                inline.Remove();
                link.InsertBefore(inline);
                inline = next;
            }
            link.Remove();
        }
        var heading = document.Descendants<HeadingBlock>().FirstOrDefault(h => h.Level == 1);
        string title = heading == null ? source : HeadingText(heading);
        string body = document.ToHtml(pipeline)
            .Replace("<table>", "<div class=\"table\"><table>")
            .Replace("</table>", "</table></div>");
        return $"""
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="color-scheme" content="light dark">
            <title>{WebUtility.HtmlEncode(title)}</title>
            <link rel="icon" type="image/png" href="../hopper.png">
            <style>
            {Style}
            </style>
            </head>
            <body>
            <nav><a href="../">Hopper 6502 SBC</a></nav>
            <main>
            {body}
            </main>
            </body>
            </html>

            """;
    }

    private static string HeadingText(HeadingBlock heading) =>
        heading.Inline == null ? "" : string.Concat(heading.Inline.Descendants<LiteralInline>().Select(l => l.Content.ToString())).Trim();

    /// <summary>
    /// Where a link goes on the public page: a link within the page or to another site as it is,
    /// a published document's page, or null (a link into the private repository).
    /// </summary>
    public static string? Target(string url, string source)
    {
        if (url.StartsWith('#') || url.StartsWith("http://", StringComparison.Ordinal) || url.StartsWith("https://", StringComparison.Ordinal)
            || url.StartsWith("mailto:", StringComparison.Ordinal))
            return url;
        int hash = url.IndexOf('#');
        string path = hash < 0 ? url : url[..hash];
        string anchor = hash < 0 ? "" : url[hash..];
        string folder = Path.GetDirectoryName(source)?.Replace('\\', '/') ?? "";
        string full = Path.GetRelativePath("/", Path.GetFullPath(Path.Combine("/", folder, path))).Replace('\\', '/');
        foreach (var (published, page) in Pages)
            if (string.Equals(published, full, StringComparison.Ordinal)) return page + anchor;
        return null;
    }

    private const string Style = """
        :root { --text: #1F2328; --muted: #59636E; --back: #FFFFFF; --code: #F3F4F6; --line: #D1D9E0; --head: #F6F8FA; --link: #0969DA; }
        @media (prefers-color-scheme: dark) {
          :root { --text: #E6EDF3; --muted: #9198A1; --back: #0D1117; --code: #161B22; --line: #3D444D; --head: #151B23; --link: #4493F8; }
        }
        * { box-sizing: border-box; }
        html { -webkit-text-size-adjust: 100%; }
        body { margin: 0; background: var(--back); color: var(--text);
               font: 16px/1.6 "Segoe UI", system-ui, -apple-system, Roboto, Helvetica, Arial, sans-serif; }
        nav { max-width: 920px; margin: 0 auto; padding: 12px 16px 0; font-size: 14px; }
        main { max-width: 920px; margin: 0 auto; padding: 0 16px 48px; }
        a { color: var(--link); text-decoration: none; }
        a:hover { text-decoration: underline; }
        h1, h2, h3 { line-height: 1.25; margin: 1.6em 0 0.6em; }
        h1 { font-size: 2em; margin-top: 0.6em; padding-bottom: 0.3em; border-bottom: 1px solid var(--line); }
        h2 { font-size: 1.5em; padding-bottom: 0.3em; border-bottom: 1px solid var(--line); }
        h3 { font-size: 1.2em; }
        p, ul, ol, .table, pre { margin: 0 0 1em; }
        ul, ol { padding-left: 1.6em; }
        li + li { margin-top: 0.25em; }
        code { font: 0.875em/1.5 Consolas, "SF Mono", Menlo, "DejaVu Sans Mono", monospace; background: var(--code);
               padding: 0.15em 0.35em; border-radius: 4px; overflow-wrap: anywhere; }
        pre { background: var(--code); border: 1px solid var(--line); border-radius: 6px; padding: 12px 14px; overflow-x: auto; line-height: 1.4; }
        pre code { background: none; padding: 0; font-size: 0.85em; line-height: 1.4; overflow-wrap: normal; white-space: pre; }
        .table { overflow-x: auto; }
        table { border-collapse: collapse; font-size: 0.92em; }
        th, td { border: 1px solid var(--line); padding: 6px 10px; text-align: left; vertical-align: top; }
        th { background: var(--head); }
        tr:nth-child(even) td { background: var(--head); }
        td code, th code { overflow-wrap: normal; white-space: nowrap; }
        @media (max-width: 600px) {
          body { font-size: 15px; }
          h1 { font-size: 1.6em; }
          h2 { font-size: 1.3em; }
          th, td { padding: 5px 7px; }
          td code, th code { white-space: normal; overflow-wrap: anywhere; }
          td:first-child code { white-space: nowrap; overflow-wrap: normal; }
        }
        """;
}
