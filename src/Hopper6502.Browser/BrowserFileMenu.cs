using System.IO.Compression;
using System.Text;
using Avalonia.Controls;
using Avalonia.Platform.Storage;

namespace Hopper6502;

/// <summary>
/// What only the browser's File menu has: the ways in and out of the browser. Open from this
/// computer takes files, or a zip of them, into your folder; Download this file and Download all
/// my files (a zip) save to the computer. The files kept in the browser go if its site data is
/// cleared, so a zip is the way to keep them.
/// </summary>
public static class BrowserFileMenu
{
    public static void Extend(MenuItem file, MainView view, BrowserFileStore store)
    {
        var upload = new MenuItem { Header = "Open from This _Computer…" };
        upload.Click += async (_, _) => await OpenFromComputer(view, store);
        var downloadOne = new MenuItem { Header = "_Download This File…" };
        downloadOne.Click += async (_, _) => await DownloadThis(view);
        var downloadAll = new MenuItem { Header = "Download All _My Files (zip)…" };
        downloadAll.Click += async (_, _) => await DownloadAll(view, store);

        // after Close: the ways in and out of the browser
        int at = file.Items.IndexOf(file.Items.OfType<MenuItem>().First(m => m.Header is "_Close")) + 1;
        foreach (var item in new Control[] { new Separator(), upload, downloadOne, downloadAll }.Reverse())
            file.Items.Insert(at, item);
    }

    /// <summary>Where files from the computer go: the active file's folder if it is yours, else /Projects.</summary>
    private static string TargetFolder(MainView view, BrowserFileStore store)
    {
        string? folder = view.ActiveDocument?.Path is { } path ? Path.GetDirectoryName(path) : null;
        return folder != null && store.FolderExists(folder) && !store.IsReadOnly(folder + "/x") ? folder : BrowserFileStore.ProjectsFolder;
    }

    private static async Task OpenFromComputer(MainView view, BrowserFileStore store)
    {
        var top = TopLevel.GetTopLevel(view)!;
        var picked = await top.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions
        {
            Title = "Open files from this computer",
            AllowMultiple = true,
            FileTypeFilter = new[]
            {
                new FilePickerFileType("Hopper Assembly, or a zip of files") { Patterns = new[] { "*.asm", "*.zip" } },
                new FilePickerFileType("All files") { Patterns = new[] { "*" } },
            },
        });
        string folder = TargetFolder(view, store);
        string? open = null;
        foreach (var file in picked)
        {
            try
            {
                byte[] bytes = await ReadBytes(file);
                if (file.Name.EndsWith(".zip", StringComparison.OrdinalIgnoreCase))
                {
                    using var zip = new ZipArchive(new MemoryStream(bytes), ZipArchiveMode.Read);
                    int count = 0;
                    foreach (var entry in zip.Entries.Where(e => e.Name.Length > 0))
                    {
                        using var stream = entry.Open();
                        using var memory = new MemoryStream();
                        await stream.CopyToAsync(memory);
                        // a zip from Download All My Files keeps its folders (Projects/...); loose files go in the folder
                        string relative = entry.FullName.Replace('\\', '/').TrimStart('/');
                        string path = relative.Contains('/') && !BrowserFileStore.IsBuiltIn("/" + relative)
                            ? "/" + relative : Path.Combine(folder, relative);
                        store.CreateFolder(Path.GetDirectoryName(path)!);
                        store.WriteBytes(path, memory.ToArray());
                        if (open == null && path.EndsWith(".asm", StringComparison.OrdinalIgnoreCase)) open = path;
                        count++;
                    }
                    view.Report($"Added {count} file(s) from {file.Name}.");
                }
                else
                {
                    string path = FreeName(store, Path.Combine(folder, file.Name), bytes);
                    store.WriteBytes(path, bytes);
                    if (path.EndsWith(".asm", StringComparison.OrdinalIgnoreCase)) open = path;
                    view.Report($"Added {path}.");
                }
            }
            catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException)
            {
                view.Report($"Could not add {file.Name}: {ex.Message}", MessageLevel.Error);
            }
        }
        if (open != null) view.OpenFile(open);
    }

    /// <summary>The path, or Name (2).asm and so on when another file with other contents has it.</summary>
    private static string FreeName(BrowserFileStore store, string path, byte[] bytes)
    {
        if (!store.FileExists(path) || store.ReadBytes(path).AsSpan().SequenceEqual(bytes)) return path;
        string folder = Path.GetDirectoryName(path)!, stem = Path.GetFileNameWithoutExtension(path), extension = Path.GetExtension(path);
        for (int n = 2; ; n++)
        {
            string next = Path.Combine(folder, $"{stem} ({n}){extension}");
            if (!store.FileExists(next)) return next;
        }
    }

    private static async Task DownloadThis(MainView view)
    {
        if (view.ActiveDocument is not { } doc) return;
        var top = TopLevel.GetTopLevel(view)!;
        if (await Host.Platform.SaveToComputerAsync(top, "Save to this computer", doc.FileName, Encoding.UTF8.GetBytes(doc.Text)) is { } said)
            view.Report(said);
    }

    private static async Task DownloadAll(MainView view, BrowserFileStore store)
    {
        var files = store.UserFiles().ToList();
        if (files.Count == 0)
        {
            view.Report("There are no files of yours in this browser yet (the built-in BIOS, Applets and so on are in the IDE itself).");
            return;
        }
        using var memory = new MemoryStream();
        using (var zip = new ZipArchive(memory, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (string path in files)
            {
                var entry = zip.CreateEntry(path.TrimStart('/'), CompressionLevel.Optimal);
                await using var stream = entry.Open();
                await stream.WriteAsync(store.ReadBytes(path));
            }
        }
        var top = TopLevel.GetTopLevel(view)!;
        if (await Host.Platform.SaveToComputerAsync(top, "Save to this computer", $"Hopper 6502 files {DateTime.Now:yyyy-MM-dd}.zip", memory.ToArray()) is { } said)
            view.Report(said);
    }

    private static async Task<byte[]> ReadBytes(IStorageFile file)
    {
        await using var stream = await file.OpenReadAsync();
        using var memory = new MemoryStream();
        await stream.CopyToAsync(memory);
        return memory.ToArray();
    }
}
