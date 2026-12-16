unit Bool
{
    // bool's members.

    string ToString(bool this)
    {
        if (this)
        {
            return "true";
        }
        return "false";
    }
}
