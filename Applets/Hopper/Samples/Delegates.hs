program Delegates
{
    // A delegate holds a method; foreach visits a list, an array or a string
    uses "/Source/System/System"
    uses "/Source/System/IO"

    delegate int Operation(int a, int b);

    int Add(int a, int b) { return a + b; }
    int Subtract(int a, int b) { return a - b; }
    int Multiply(int a, int b) { return a * b; }

    int Fold(<int> values, Operation op)
    {
        int result = values[0];
        for (uint i = 1; i < values.Count; i++)
        {
            result = op(result, values[i]);
        }
        return result;
    }

    Hopper()
    {
        <int> values;
        foreach (var c in "12345")
        {
            values.Append(int(c) - int('0'));
        }
        <Operation> ops;
        ops.Append(Add);
        ops.Append(Subtract);
        ops.Append(Multiply);
        <string> names;
        names.Append("sum");
        names.Append("difference");
        names.Append("product");
        uint n = 0;
        foreach (var op in ops)
        {
            IO.WriteLn(names[n] + " " + Fold(values, op).ToString());
            n++;
        }
    }
}
