namespace Hopper6502;

/// <summary>
/// The visitor's card and the release it came from. The release (the BIOS ROM and a card with
/// /bin and /usr, <see cref="BoardRelease"/>) is carried inside the page; the visitor's card is
/// kept in the browser's IndexedDB (<see cref="ImageStore"/>, in a database of the page's own),
/// so their files are there on the next visit. A first visit starts from the release card.
/// </summary>
public sealed class BoardDrive
{
    /// <summary>The page's IndexedDB database (the IDE's is "hopper6502").</summary>
    public const string Database = "hopper6502-board";

    /// <summary>The card's name in it.</summary>
    public const string CardName = "card";

    private readonly byte[] packedRelease;

    private BoardDrive(byte[] rom, int romOrigin, byte[] packedRelease, byte[] card, bool firstVisit)
    {
        Rom = rom;
        RomOrigin = romOrigin;
        this.packedRelease = packedRelease;
        Card = card;
        FirstVisit = firstVisit;
    }

    public byte[] Rom { get; }
    public int RomOrigin { get; }

    /// <summary>The card the board starts with.</summary>
    public byte[] Card { get; private set; }

    /// <summary>True when the browser kept no card: the release card it starts with.</summary>
    public bool FirstVisit { get; }

    /// <summary>False when the browser keeps nothing (a private window may refuse): files last for the visit.</summary>
    public bool Kept => ImageStore.Ready;

    /// <summary>A fresh copy of the release card.</summary>
    public byte[] ReleaseCard() => ImagePacking.Unpack(packedRelease) ?? throw new InvalidDataException("The page's card is damaged.");

    public static async Task<BoardDrive> OpenAsync()
    {
        var (rom, origin) = BoardRelease.ReadRomFile(Resource("release/bios.rom"));
        byte[] packed = Resource("release/card.bin");
        var images = await ImageStore.LoadAllAsync(Database);
        bool first = !images.TryGetValue(CardName, out var card) || card.Length != BoardRelease.CardSectors * CardWriter.SectorSize;
        var drive = new BoardDrive(rom, origin, packed, first ? Array.Empty<byte>() : card!, first);
        if (first) drive.Card = drive.ReleaseCard();
        return drive;
    }

    /// <summary>Keeps a card in the browser; the reason it could not, or null.</summary>
    public Task<string?> SaveAsync(byte[] card) => ImageStore.SaveAsync(CardName, card);

    /// <summary>The card with /bin and /usr the release's and the visitor's other files kept (<see cref="BoardRelease.Refresh"/>).</summary>
    public (byte[] Card, List<string> LeftOut) Refresh(byte[] card) => BoardRelease.Refresh(card, ReleaseCard());

    private static byte[] Resource(string name)
    {
        using var stream = typeof(BoardDrive).Assembly.GetManifestResourceStream(name) ?? throw new InvalidOperationException($"{name} is not in the page.");
        using var copy = new MemoryStream();
        stream.CopyTo(copy);
        return copy.ToArray();
    }
}
