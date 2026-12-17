using System.Text.RegularExpressions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The documents the public site publishes as pages of their own (DocPage, docs/ beside the board
/// page): each page is served, made from its document as it is now, with every heading, table and
/// code block but those of its Open issues section, and no link into the private repository.
/// </summary>
public partial class DocPageTests
{
    [GeneratedRegex("href=\"([^\"]*)\"")]
    private static partial Regex Href();

    [GeneratedRegex("id=\"([^\"]*)\"")]
    private static partial Regex Id();

    public static IEnumerable<object[]> Pages() => DocPage.Pages.Select(p => new object[] { p.Source, p.Page });

    [Theory]
    [MemberData(nameof(Pages))]
    public void ThePageIsWrittenFromTheDocumentAsItIsNow(string source, string page)
    {
        string folder = Path.Combine(Path.GetTempPath(), "hopper-docpages-" + Guid.NewGuid().ToString("N"));
        try
        {
            DocPage.WriteAll(TestPaths.Root, folder);
            string markdown = File.ReadAllText(Path.Combine(TestPaths.Root, source));
            Assert.Equal(DocPage.Render(markdown, source), File.ReadAllText(Path.Combine(folder, page)));
        }
        finally { if (Directory.Exists(folder)) Directory.Delete(folder, true); }
    }

    [Theory]
    [MemberData(nameof(Pages))]
    public void ThePageHasEveryHeadingTableAndCodeBlock(string source, string page)
    {
        string markdown = File.ReadAllText(Path.Combine(TestPaths.Root, source)).Replace("\r", "");
        string html = DocPage.Render(markdown, source);
        var all = markdown.Split('\n');
        int open = Array.FindIndex(all, l => l.TrimEnd() == "## Open issues");
        int next = open < 0 ? -1 : Array.FindIndex(all, open + 1, l => l.StartsWith("# ", StringComparison.Ordinal) || l.StartsWith("## ", StringComparison.Ordinal));
        var lines = open < 0 ? all : all.Take(open).Concat(next < 0 ? Array.Empty<string>() : all.Skip(next)).ToArray();
        int fences = lines.Count(l => l.TrimStart().StartsWith("```", StringComparison.Ordinal));
        int tables = lines.Count(l => Regex.IsMatch(l, @"^\s*\|?\s*:?-{3,}:?\s*\|"));
        int headings = lines.Count(l => Regex.IsMatch(l, "^#{1,6} "));
        Assert.True(fences % 2 == 0, $"{source}: an unclosed code block");
        Assert.Equal(fences / 2, Regex.Matches(html, "<pre>").Count);
        Assert.Equal(tables, Regex.Matches(html, "<table>").Count);
        Assert.Equal(headings, Regex.Matches(html, "<h[1-6] id=").Count);
        Assert.Contains("<title>", html);
        Assert.DoesNotContain("<script", html);
        Assert.DoesNotContain("id=\"open-issues\"", html);
        Assert.False(string.IsNullOrWhiteSpace(page));
    }

    [Theory]
    [MemberData(nameof(Pages))]
    public void EveryLinkWorksOnThePublicSite(string source, string page)
    {
        string html = DocPage.Render(File.ReadAllText(Path.Combine(TestPaths.Root, source)), source);
        var ids = Id().Matches(html).Select(m => m.Groups[1].Value).ToHashSet();
        var published = DocPage.Pages.Select(p => p.Page).ToHashSet();
        foreach (Match m in Href().Matches(html))
        {
            string href = m.Groups[1].Value;
            if (href.StartsWith('#')) Assert.True(ids.Contains(href[1..]), $"{page}: no heading for {href}");
            else if (href.StartsWith("https://", StringComparison.Ordinal) || href == "../" || href == "../hopper.png") { }
            else
            {
                string other = href.Split('#')[0];
                Assert.True(published.Contains(other), $"{page}: {href} is not on the public site");
                if (!href.Contains('#')) continue;
                var (otherSource, _) = DocPage.Pages.First(p => p.Page == other);
                string otherHtml = DocPage.Render(File.ReadAllText(Path.Combine(TestPaths.Root, otherSource)), otherSource);
                Assert.True(otherHtml.Contains($"id=\"{href.Split('#')[1]}\""), $"{page}: no heading for {href}");
            }
        }
    }

    [Fact]
    public void TheBoardPageServesAndListsEveryPage()
    {
        string project = File.ReadAllText(Path.Combine(TestPaths.Root, "src", "Hopper6502.Board.Browser", "Hopper6502.Board.Browser.csproj"));
        string view = File.ReadAllText(Path.Combine(TestPaths.Root, "src", "Hopper6502.Board.Browser", "BoardView.cs"));
        foreach (var (source, page) in DocPage.Pages)
        {
            Assert.True(File.Exists(Path.Combine(TestPaths.Root, source)), source);
            Assert.Contains($@"$(BoardReleaseFolder)docs\{page}", project);
            Assert.Contains($"\"docs/{page}\"", view);
        }
    }
}
