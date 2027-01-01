using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>
/// Writes the board page's release into a folder: bios.rom (BoardRelease.RomFile) and card.bin
/// (the card packed, ImagePacking), which the page carries; and in files/ what the page's
/// "Build your own" section offers: the BIOS ROM for 16, 14, 10 and 8 MHz (.bin, 8K from 0xE000), the bring-up ROMs and the GAL
/// files (zipped); and in docs/ the documents published as pages of their own (DocPage). With "programs" it writes programs.bin
/// alone, which the IDE in the browser carries: packing the programs takes a browser too long. Exit code 1, with the reasons, if it does not build.
/// </summary>
internal static class Program
{
    private static int Main(string[] args)
    {
        if (args.Length != 2 && !(args.Length == 3 && args[2] == "programs"))
        {
            Console.Error.WriteLine("usage: Hopper6502.BoardImage <repository folder> <output folder> [programs]");
            return 2;
        }
        string root = Path.GetFullPath(args[0]);
        string output = Path.GetFullPath(args[1]);
        if (args.Length == 3) return Programs(root, output);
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
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-16mhz.bin"), bios.Image);
        var slow = BiosAt(root, 8_000_000);
        var ten = BiosAt(root, 10_000_000);
        var fourteen = BiosAt(root, 14_745_600);
        if (slow == null || ten == null || fourteen == null) return 1;
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-14mhz.bin"), fourteen);
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-8mhz.bin"), slow);
        File.WriteAllBytes(Path.Combine(downloads, "hopper-bios-10mhz.bin"), ten);
        string board = Path.Combine(root, "Boards", "HopperSBCv2");
        Zip(Path.Combine(downloads, "hopper-bringup-roms.zip"), Directory.GetFiles(Path.Combine(board, "BringUp"), "*.hex").Order().Select(f => (Path.GetFileName(f), File.ReadAllBytes(f))));
        Zip(Path.Combine(downloads, "hopper-gal.zip"), Directory.GetFiles(Path.Combine(board, "GAL")).Order().Select(f => (Path.GetFileName(f), File.ReadAllBytes(f))));
        // the kitchen sink: everything above and the board's own files, in one download
        var sink = new List<(string, byte[])>
        {
            ("README.txt", System.Text.Encoding.ASCII.GetBytes(KitchenSinkReadMe)),
            ("hopper-bios-16mhz.bin", bios.Image),
            ("hopper-bios-14mhz.bin", fourteen),
            ("hopper-bios-10mhz.bin", ten),
            ("hopper-bios-8mhz.bin", slow),
        };
        foreach (string name in new[] { "HopperSBCv2.pdf", "HopperSBCv2_BOM.pdf", "HopperSBCv2.zip", "HopperSBCv2.epro2", "HopperSBCv2.md", "HopperSBCv2_Bring_Up.md" })
            sink.Add((name, File.ReadAllBytes(Path.Combine(board, name))));
        foreach (string f in Directory.GetFiles(Path.Combine(board, "Infographics"), "*.png").Order()) sink.Add((Path.GetFileName(f), File.ReadAllBytes(f)));
        foreach (string f in Directory.GetFiles(Path.Combine(board, "GAL")).Order()) sink.Add(("GAL/" + Path.GetFileName(f), File.ReadAllBytes(f)));
        foreach (string f in Directory.GetFiles(Path.Combine(board, "BringUp"), "*.hex").Order()) sink.Add(("BringUp/" + Path.GetFileName(f), File.ReadAllBytes(f)));
        Zip(Path.Combine(downloads, "hopper-kitchen-sink.zip"), sink);
        DocPage.WriteAll(root, Path.Combine(output, "docs"));
        var files = new CardWriter(card).Items();
        Console.WriteLine($"Board release: {files.Count(f => !f.IsFolder)} files, card packed to {packed.Length:N0} bytes, in {output}");
        return 0;
    }

    /// <summary>programs.bin for the IDE in the browser: the programs for /bin, Hopper's VMs, and the BIOS for each clock, built (BuiltPrograms).</summary>
    private static int Programs(string root, string output)
    {
        var (programs, errors) = BinPrograms.Build(HostFiles.TryReadText, root);        // (several at once)
        foreach (string error in errors) Console.Error.WriteLine($"Hopper6502.BoardImage: error: {error}");
        if (errors.Count > 0 || programs.Count == 0) return 1;
        var sources = programs.Select(p => p.Source).Append(RomImage.FindApplet(Path.Combine("Hopper", "VM", "hvmd.asm"), root)!).Select(s => (s, (string[]?)null))
            .Concat(new[] { 16_000_000L, 14_745_600L, 10_000_000L, 8_000_000L }.Select(hz => (RomImage.FindDefaultBios(root)!, (string[]?)AssemblerOptions.HopperSbcV2DefinesFor(hz)))).ToList();
        byte[]? saved = BuiltPrograms.Save(root, sources, HostFiles.TryReadText);
        if (saved == null) return 1;
        Directory.CreateDirectory(output);
        File.WriteAllBytes(Path.Combine(output, "programs.bin"), saved);
        Console.WriteLine($"{sources.Count} programs built for the IDE in the browser, {saved.Length:N0} bytes, in {output}");
        return 0;
    }

    /// <summary>The v2 BIOS ROM built for a clock (8, 10 or 14.7456 MHz), or null after reporting why not.</summary>
    private static byte[]? BiosAt(string root, long clockHz)
    {
        var result = Assembler.Assemble(RomImage.FindDefaultBios(root)!, new AssemblerOptions
        {
            ReadFile = p => File.Exists(p) ? File.ReadAllText(p) : null,
            Defines = new List<string>(AssemblerOptions.HopperSbcV2DefinesFor(clockHz)),
        });
        if (result.Success) return result.Image;
        Console.Error.WriteLine($"Hopper6502.BoardImage: error: BIOS.asm at {clockHz / 1_000_000} MHz: {result.Messages.FirstOrDefault(m => !m.IsWarning)}");
        return null;
    }

    private const string KitchenSinkReadMe = """
        Hopper 6502 SBC v2: everything to build one and bring it up.

        HopperSBCv2.pdf                    the schematic
        HopperSBCv2_BOM.pdf                the bill of materials, one page
        HopperSBCv2.zip                    the Gerber and drill files: send this zip to the PCB maker as it is
        HopperSBCv2.md                     the board: parts, memory map, timing, in full
        HopperSBCv2_Bring_Up.md            the bring-up guide, stage by stage
        HopperSBCv2_Bring_Up_Cheat_Sheet.png  the bring-up on one page
        HopperSBCv2_Decoder_GAL.png        the decoder GAL on one page: its schematic and how it works
        HopperSBCv2_Wait_State_GAL.png     the wait state GAL on one page
        GAL/                               both GALs: .jed to program, .PLD the sources (stage 3)
        BringUp/                           the bring-up ROMs: Blink, BlinkStack, Echo and the rest (stages 4-6)
        hopper-bios-8mhz.bin               the BIOS ROM for the 8 MHz bring-up can (stage 7), 8K for 0xE000
        hopper-bios-10mhz.bin              the BIOS ROM for a 10 MHz can (slower GALs or SRAMs; HopperSBCv2.md)
        hopper-bios-14mhz.bin              the BIOS ROM for the 14 MHz can, 8K for 0xE000
        hopper-bios-16mhz.bin              the BIOS ROM for a 16 MHz can, past the CPU's 14 MHz rating (HopperSBCv2.md)
        HopperSBCv2.epro2                  the board in EasyEDA, to change it

        Fill the card from https://sillycowvalley.github.io/6502BIOS/ (Your own board: Install /bin,
        Install /usr, over the USB serial port), which also runs the same BIOS and card in the browser.

        """;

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
