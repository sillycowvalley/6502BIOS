using System.Security.Cryptography;

namespace Hopper6502;

/// <summary>
/// Which release built a drive's /bin and /usr, for the board page's "newer release" notice
/// (Docs/BoardPage.md). A release's stamp is a short hash of what Refresh would put on a drive:
/// the BIOS ROM and the release card. The page carries its own stamp; the drive keeps the stamp
/// of the release that last filled it (its first boot, Refresh, Pave over). The page is always
/// the newest release published, so a drive whose stamp differs, or that has none (kept before
/// stamps), was filled by an older one. A publish that changes neither (documents only) keeps
/// the stamp, so it asks for no Refresh. UI-free.
/// </summary>
public sealed class ReleaseStamp
{
    /// <param name="page">This release's stamp (<see cref="Of"/>).</param>
    /// <param name="drive">The stamp the drive keeps, or null if it keeps none.</param>
    public ReleaseStamp(string page, string? drive)
    {
        Page = page;
        Drive = drive;
    }

    /// <summary>The stamp of a release: the first 12 hex digits of SHA-256 over its ROM and its packed card.</summary>
    public static string Of(byte[] rom, byte[] packedCard)
    {
        using var sha = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        sha.AppendData(rom);
        sha.AppendData(packedCard);
        return Convert.ToHexString(sha.GetHashAndReset())[..12].ToLowerInvariant();
    }

    public string Page { get; }

    public string? Drive { get; private set; }

    /// <summary>True when a newer release is out than the one that filled the drive.</summary>
    public bool NewerRelease => Drive != Page;

    /// <summary>The drive now holds this release's /bin and /usr (its first boot, Refresh, Pave over).</summary>
    public void Filled() => Drive = Page;
}
