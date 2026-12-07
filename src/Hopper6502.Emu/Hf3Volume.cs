using System.Text;

namespace Hopper6502.Emu;

/// <summary>A file in an HF3 volume.</summary>
public sealed record Hf3File(string Name, int Length, bool IsExecutable, int FirstCluster, int Entry);

/// <summary>
/// The v3 board's HF3 file system (Docs/FileSystem.md) in a 512K flash image (<see cref="Sst39Flash.Data"/>),
/// read and written as the BIOS does: 4K clusters 1-120 (flash 0x00000-0x07FFF and 0x10000-0x7FFFF), and
/// four 4K metadata slots at 0x08000-0x0BFFF. The newest slot whose signature and checksum are good holds
/// the header, the cluster table and the directory; every change is written as a new slot. UI-free.
/// </summary>
public sealed class Hf3Volume
{
    /// <summary>Clusters for file data.</summary>
    public const int Clusters = 120;

    /// <summary>A cluster's size (a flash sector).</summary>
    public const int ClusterSize = 0x1000;

    /// <summary>Directory entries.</summary>
    public const int Entries = 64;

    /// <summary>The metadata's size: header 16, table 128, directory 64 x 32.</summary>
    public const int MetadataSize = 0x890;

    /// <summary>Where the first metadata slot is in the flash.</summary>
    public const int SlotBase = 0x08000;

    private const int TableOffset = 16;
    private const int DirectoryOffset = 144;
    private const int EntrySize = 32;

    private readonly byte[] flash;
    private byte[] meta = new byte[MetadataSize];

    /// <param name="flash">The flash's 512K, changed in place by the writing methods.</param>
    public Hf3Volume(byte[] flash)
    {
        if (flash.Length != Sst39Flash.Size) throw new ArgumentException("A v3 flash image is 512K.", nameof(flash));
        this.flash = flash;
        Slot = FindSlot();
        if (Slot >= 0) meta = flash.AsSpan(SlotBase + Slot * ClusterSize, MetadataSize).ToArray();
    }

    /// <summary>The slot (0-3) the metadata was read from, or -1 when the flash holds no file system.</summary>
    public int Slot { get; private set; }

    /// <summary>True when a valid slot was found.</summary>
    public bool IsFormatted => Slot >= 0;

    /// <summary>The metadata's sequence number (increments with every commit).</summary>
    public uint Sequence => BitConverter.ToUInt32(meta, 3);

    /// <summary>The flash address of a cluster (1-120).</summary>
    public static int ClusterAddress(int cluster)
    {
        if (cluster < 1 || cluster > Clusters) throw new ArgumentOutOfRangeException(nameof(cluster));
        int sector = cluster - 1;
        if (sector >= 8) sector += 8;
        return sector * ClusterSize;
    }

    /// <summary>A cluster's table entry: 0 free, 0xFF the last of its file, else the next cluster.</summary>
    public int Table(int cluster) => meta[TableOffset + cluster];

    /// <summary>Free clusters in the table.</summary>
    public int FreeClusters => Enumerable.Range(1, Clusters).Count(c => Table(c) == 0);

    /// <summary>Free bytes, as DIR and MEM report them.</summary>
    public long FreeBytes => (long)FreeClusters * ClusterSize;

    /// <summary>The files, in directory order.</summary>
    public IReadOnlyList<Hf3File> Files
    {
        get
        {
            var files = new List<Hf3File>();
            if (!IsFormatted) return files;
            for (int e = 0; e < Entries; e++)
            {
                int at = DirectoryOffset + e * EntrySize;
                if (meta[at] == 0) continue;
                int n = 0;
                while (n < 16 && meta[at + n] != 0) n++;
                string name = Encoding.ASCII.GetString(meta, at, n);
                int length = meta[at + 18] | meta[at + 19] << 8 | meta[at + 20] << 16;
                files.Add(new Hf3File(name, length, (meta[at + 16] & 0x80) != 0, meta[at + 17], e));
            }
            return files;
        }
    }

    /// <summary>The file's bytes, or null if there is no such file.</summary>
    public byte[]? Read(string name)
    {
        var file = Find(name);
        if (file == null) return null;
        var data = new byte[file.Length];
        int cluster = file.FirstCluster, done = 0;
        while (done < data.Length)
        {
            int n = Math.Min(ClusterSize, data.Length - done);
            Array.Copy(flash, ClusterAddress(cluster), data, done, n);
            done += n;
            cluster = Table(cluster);
        }
        return data;
    }

    /// <summary>Writes an empty file system (keeping the sequence number running), as FORMAT does.</summary>
    public void Format()
    {
        uint sequence = Sequence;
        meta = new byte[MetadataSize];
        meta[0] = (byte)'H';
        meta[1] = (byte)'F';
        meta[2] = (byte)'3';
        BitConverter.GetBytes(sequence).CopyTo(meta, 3);
        meta[TableOffset] = 0xFF;
        for (int c = Clusters + 1; c < 128; c++) meta[TableOffset + c] = 0xFF;
        Commit();
    }

    /// <summary>Saves a file (replacing one of that name), as a save through the BIOS does.</summary>
    public void Write(string name, byte[] data, bool executable = false)
    {
        if (!IsFormatted) throw new InvalidOperationException("The flash holds no file system: format it first.");
        name = name.ToUpperInvariant();
        if (name.Length is 0 or > 13) throw new ArgumentException("A name is 1-13 characters.", nameof(name));
        var old = Find(name);
        int entry = old?.Entry ?? Enumerable.Range(0, Entries).FirstOrDefault(e => meta[DirectoryOffset + e * EntrySize] == 0, -1);
        if (entry < 0) throw new InvalidOperationException("DIRECTORY FULL");
        int needed = (data.Length + ClusterSize - 1) / ClusterSize;
        var free = Enumerable.Range(1, Clusters).Where(c => Table(c) == 0).Take(needed).ToList();
        if (free.Count < needed) throw new InvalidOperationException("DISK FULL");
        for (int i = 0; i < free.Count; i++)
        {
            int address = ClusterAddress(free[i]);
            Array.Fill(flash, (byte)0xFF, address, ClusterSize);
            Array.Copy(data, i * ClusterSize, flash, address, Math.Min(ClusterSize, data.Length - i * ClusterSize));
            meta[TableOffset + free[i]] = (byte)(i + 1 < free.Count ? free[i + 1] : 0xFF);
        }
        if (old != null) FreeChain(old.FirstCluster);
        int at = DirectoryOffset + entry * EntrySize;
        Array.Clear(meta, at, EntrySize);
        Encoding.ASCII.GetBytes(name).CopyTo(meta, at);
        meta[at + 16] = (byte)(executable ? 0x80 : 0);
        meta[at + 17] = (byte)(free.Count > 0 ? free[0] : 0);
        meta[at + 18] = (byte)data.Length;
        meta[at + 19] = (byte)(data.Length >> 8);
        meta[at + 20] = (byte)(data.Length >> 16);
        Commit();
    }

    /// <summary>Deletes a file. Out: false if there is none of that name.</summary>
    public bool Delete(string name)
    {
        var file = Find(name);
        if (file == null) return false;
        Array.Clear(meta, DirectoryOffset + file.Entry * EntrySize, EntrySize);
        FreeChain(file.FirstCluster);
        Commit();
        return true;
    }

    /// <summary>The file of that name (any case), or null.</summary>
    public Hf3File? Find(string name) =>
        Files.FirstOrDefault(f => string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase));

    /// <summary>
    /// Checks the volume: every file's chain is as long as the file, ends with 0xFF and shares no
    /// cluster; no cluster is taken that no file holds; the reserved table entries hold 0xFF.
    /// Throws <see cref="InvalidDataException"/> on the first problem.
    /// </summary>
    public void Check()
    {
        if (!IsFormatted) throw new InvalidDataException("no valid metadata slot");
        var owner = new Dictionary<int, string>();
        foreach (var file in Files)
        {
            int cluster = file.FirstCluster;
            int clusters = (file.Length + ClusterSize - 1) / ClusterSize;
            if (clusters == 0 && cluster != 0) throw new InvalidDataException($"{file.Name}: empty file with a cluster");
            for (int i = 0; i < clusters; i++)
            {
                if (cluster < 1 || cluster > Clusters) throw new InvalidDataException($"{file.Name}: chain ends early");
                if (!owner.TryAdd(cluster, file.Name)) throw new InvalidDataException($"cluster {cluster} in {file.Name} and {owner[cluster]}");
                int next = Table(cluster);
                if (i == clusters - 1 && next != 0xFF) throw new InvalidDataException($"{file.Name}: chain does not end with 0xFF");
                cluster = next;
            }
        }
        for (int c = 1; c <= Clusters; c++)
        {
            if (Table(c) != 0 && !owner.ContainsKey(c)) throw new InvalidDataException($"cluster {c} taken but in no file");
        }
        if (Table(0) != 0xFF) throw new InvalidDataException("table entry 0 is not 0xFF");
        for (int c = Clusters + 1; c < 128; c++)
        {
            if (Table(c) != 0xFF) throw new InvalidDataException($"reserved table entry {c} is not 0xFF");
        }
    }

    private void FreeChain(int cluster)
    {
        for (int guard = 0; cluster >= 1 && cluster <= Clusters && guard < Clusters; guard++)
        {
            int next = Table(cluster);
            meta[TableOffset + cluster] = 0;
            cluster = next;
        }
    }

    /// <summary>The checksum: the 16-bit sum of the metadata's bytes, with bytes 14-15 as zero.</summary>
    public static int Checksum(ReadOnlySpan<byte> metadata)
    {
        int sum = 0;
        for (int i = 0; i < MetadataSize; i++) if (i != 14 && i != 15) sum += metadata[i];
        return sum & 0xFFFF;
    }

    /// <summary>Writes the metadata to the next slot (sequence + 1), as the BIOS's commit does.</summary>
    private void Commit()
    {
        uint sequence = Sequence + 1;
        BitConverter.GetBytes(sequence).CopyTo(meta, 3);
        int sum = Checksum(meta);
        meta[14] = (byte)sum;
        meta[15] = (byte)(sum >> 8);
        int slot = (int)(sequence & 3);
        int address = SlotBase + slot * ClusterSize;
        Array.Fill(flash, (byte)0xFF, address, ClusterSize);
        meta.CopyTo(flash, address);
        Slot = slot;
    }

    private int FindSlot()
    {
        int best = -1;
        uint bestSequence = 0;
        for (int slot = 0; slot < 4; slot++)
        {
            var span = flash.AsSpan(SlotBase + slot * ClusterSize, MetadataSize);
            if (span[0] != 'H' || span[1] != 'F' || span[2] != '3') continue;
            if (Checksum(span) != (span[14] | span[15] << 8)) continue;
            uint sequence = BitConverter.ToUInt32(span[3..7]);
            if (best < 0 || sequence > bestSequence)
            {
                best = slot;
                bestSequence = sequence;
            }
        }
        return best;
    }
}
