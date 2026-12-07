namespace Hopper6502.Emu;

/// <summary>A board with a CompactFlash card (v2 and v3).</summary>
public interface ICompactFlashBoard
{
    /// <summary>The card.</summary>
    CompactFlash Card { get; }

    /// <summary>True while a card is in; without one its registers read 0xFF.</summary>
    bool CardInserted { get; set; }

    /// <summary>Loads the card's image from a file.</summary>
    void LoadCard(string path);

    /// <summary>Saves the card's image to a file.</summary>
    void SaveCard(string path);
}
