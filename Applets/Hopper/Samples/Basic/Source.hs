unit Source
{
    // The program's lines, by number (1 to LineLimit): TiggerBASIC's Source, in a dictionary
    // alone (its table of a flag a line is 10 KB on the 6502). Lines gives the numbers in order,
    // made again after a change; RUN, GOTO and the listing go by it.
    uses "/Source/System/System"

    const uint lineLimit = 9999;

    <uint, string> sourceLines;
    <uint> numbers;            // the line numbers in order
    bool changed = true;

    uint LineLimit { get { return lineLimit; } }

    // NEW: no program
    Clear()
    {
        sourceLines.Clear();
        changed = true;
    }

    bool LineExists(uint number) { return sourceLines.Contains(number); }

    string GetLine(uint number) { return sourceLines[number]; }

    // a line put in, or (empty) taken out
    Add(uint number, string text)
    {
        if (text.Length == 0)
        {
            if (sourceLines.Contains(number)) { sourceLines.Remove(number); }
        }
        else
        {
            sourceLines[number] = text;
        }
        changed = true;
    }

    // the line numbers, in order
    <uint> Lines
    {
        get
        {
            if (changed)
            {
                numbers.Clear();
                foreach (var entry in sourceLines)
                {
                    // in order: the dictionary keeps no order of its own
                    uint n = entry.key;
                    uint i = numbers.Count;
                    while ((i > 0) && (numbers[i - 1] > n)) { i--; }
                    numbers.Insert(i, n);
                }
                changed = false;
            }
            return numbers;
        }
    }
}
