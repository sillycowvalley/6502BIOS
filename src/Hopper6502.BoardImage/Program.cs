namespace Hopper6502;

/// <summary>
/// Writes the board page's release into a folder: bios.rom (BoardRelease.RomFile) and card.bin
/// (the card packed, ImagePacking). Exit code 1, with the reasons, if it does not build.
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
        var files = new CardWriter(card).Items();
        Console.WriteLine($"Board release: {files.Count(f => !f.IsFolder)} files, card packed to {packed.Length:N0} bytes, in {output}");
        return 0;
    }
}
