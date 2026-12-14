namespace Hopper6502;

/// <summary>
/// Writes the board page's release into a folder: bios.rom (BoardRelease.RomFile) and card.bin
/// (the card packed, ImagePacking), which the page carries; and in files/ what the page's
/// "Build your own" section offers: the BIOS ROM for 14 and 8 MHz (.bin, 8K from 0xE000), the
/// card as an image to write to a CompactFlash card (zipped), the bring-up ROMs and the GAL
/// files (zipped). Exit code 1, with the reasons, if it does not build.
/// </summary>
internal static class Program
{
    private static int Main(string[] args)
    {
        if (args.Length != 2)
        {
            Console.Error.WriteLine("usage: Hopper6502.BoardImage <repository folder> <output folder>");
            return 2;
        }
        string root = Path.GetFullPath(args[0]);
        string output = Path.GetFullPath(args[1]);
        var (bios, card, errors) = BoardRelease.Build(root);
        if (bios == null || card == null)
        {
            foreach (string error in errors) Console.Error.WriteLine($"Hopper6502.BoardImage: error: {error}");
            return 1;
        }
        Directory.CreateDirectory(output);
        File.WriteAllBytes(Path.Combine(output, "bios.rom"), BoardRelease.RomFile(bios));
        byte[] packed = ImagePacking.Pack(card);
        File.WriteAllBytes(Path.Combine(output, "card.bin"), packed);
        string downloads = Path.Combine(output, "files");
        Directory.CreateDirectory(downloads);
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-14mhz.bin"), bios.Image);
        var slow = Hopper6502.Asm.Assembler.Assemble(RomImage.FindDefaultBios(root)!, new Hopper6502.Asm.AssemblerOptions
        {
            ReadFile = p => File.Exists(p) ? File.ReadAllText(p) : null,
            Defines = new List<string>(Hopper6502.Asm.AssemblerOptions.HopperSbcDefinesFor(2, 8_000_000)),
        });
        if (!slow.Success)
        {
            Console.Error.WriteLine($"Hopper6502.BoardImage: error: BIOS.asm at 8 MHz: {slow.Messages.FirstOrDefault(m => !m.IsWarning)}");
            return 1;
        }
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-8mhz.bin"), slow.Image);
        Zip(Path.Combine(downloads, "hopper-card.zip"), new[] { ("hopper-card.img", card) });
        string board = Path.Combine(root, "Boards", "HopperSBCv2");
        Zip(Path.Combine(downloads, "hopper-bringup-roms.zip"), Directory.GetFiles(Path.Combine(board, "BringUp"), "*.hex").Order().Select(f => (Path.GetFileName(f), File.ReadAllBytes(f))));
        Zip(Path.Combine(downloads, "hopper-gal.zip"), Directory.GetFiles(Path.Combine(board, "GAL")).Order().Select(f => (Path.GetFileName(f), File.ReadAllBytes(f))));
        var files = new CardWriter(card).Items();
        Console.WriteLine($"Board release: {files.Count(f => !f.IsFolder)} files, card packed to {packed.Length:N0} bytes, in {output}");
        return 0;
    }

    private static void Zip(string path, IEnumerable<(string Name, byte[] Bytes)> entries)
    {
        File.Delete(path);
        using var zip = System.IO.Compression.ZipFile.Open(path, System.IO.Compression.ZipArchiveMode.Create);
        foreach (var (name, bytes) in entries)
        {
            using var stream = zip.CreateEntry(name, System.IO.Compression.CompressionLevel.SmallestSize).Open();
            stream.Write(bytes);
        }
    }
}
