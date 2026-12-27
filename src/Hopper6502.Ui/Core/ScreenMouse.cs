using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The PC's mouse over the Screen window, as the mouse of the board's keyboard and mouse card, moved so that a
/// program's pointer lands on the dot under the PC's. A mouse sends how far it moved, not where it is, and a program
/// adds that up, stopping at the screen's edges (Applets/Screen/Mouse.asm). So the pointer is first sent past the top left
/// corner, which puts it at 0, 0 wherever it was, and from there on this knows where it is. A program that takes
/// the mouse begins from a place of its own, so the pointer goes by the corner again (<see cref="Program"/>). From Ida's
/// VideoMouse (TTLSim). UI-free.
/// </summary>
public sealed class ScreenMouse
{
    private (int X, int Y) at;
    private (int X, int Y)? wanted;
    private int buttons;
    private bool known;
    private object? program;

    /// <summary>
    /// Says which program has the mouse now, by anything that changes when another takes it
    /// (<see cref="EmulatorSession.MouseProgram"/> and the session). Say it before a report is sent.
    /// </summary>
    public void Program(object? now)
    {
        if (Equals(now, program)) return;
        program = now;
        known = false;
    }

    /// <summary>The PC's mouse is over a dot of the screen; <see cref="Send"/> takes the pointer there.</summary>
    public void Point(int x, int y) =>
        wanted = (Math.Clamp(x, 0, VideoCard.Width - 1), Math.Clamp(y, 0, VideoCard.Height - 1));

    /// <summary>
    /// Sends the last place pointed at. It waits while the card still has reports to send, as a mouse puts
    /// all its motion since the last report in the next: sent one by one, the PC's many moves would leave the pointer behind.
    /// </summary>
    public void Send(InputCard card)
    {
        if (card.Pending == 0) Go(card);
    }

    /// <summary>A button down or up (0 the left, 1 the right, 2 the middle), at the place pointed at.</summary>
    public void Button(InputCard card, int button, bool down)
    {
        Go(card);
        buttons = down ? buttons | 1 << button : buttons & ~(1 << button);
        card.MouseButton(button, down);
    }

    /// <summary>The wheel turned, in notches away from the user.</summary>
    public void Wheel(InputCard card, int notches)
    {
        Go(card);
        if (notches != 0) card.MouseMove(0, 0, Math.Clamp(notches, -127, 127));
    }

    /// <summary>Every button up, as when the window closes with one held.</summary>
    public void Release(InputCard card)
    {
        for (int button = 0; button < 3; button++)
            if ((buttons >> button & 1) != 0) Button(card, button, false);
    }

    private void Go(InputCard card)
    {
        if (wanted is not { } dot) return;
        wanted = null;
        if (!known && buttons == 0)
        {
            card.MouseMove(-VideoCard.Width, -VideoCard.Height);
            at = (0, 0);
            known = true;
        }
        if (dot != at) card.MouseMove(dot.X - at.X, dot.Y - at.Y);
        at = dot;
    }
}
