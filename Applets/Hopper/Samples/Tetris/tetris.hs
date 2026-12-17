program Tetris
{
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Screen"
    uses "/Source/System/Keyboard"
    uses "/Source/System/Colour"
    uses "/Source/System/Sound"
    uses "/Source/System/Time"
    uses "Shapes"
    uses "Noise"
    uses "Look"
    uses "Args"
    uses "Pilot"
    uses "Game"

    // On the Hopper 6502 board (ported from TTLSim's release card): the serial console through
    // this library's Screen (VT100) and Keyboard units, so the glyphs' look falls back to plain
    // characters and the sounds are silent; Pilot.Step works on its own copy of the board (a
    // value parameter cannot be changed). Built in the IDE and run as hvm tetris [-d] [-s seed]
    // [-l level]; HopperSampleTests plays it.
    //
    // tetris, the falling pieces, in Hopper: stack pieces of four squares
    // into lines in a well 10 wide and 20 deep, on the Reggie terminal.
    // It is the C game (stage_g_user\tetris.c, tetris(6)) ported: the
    // same pieces in the same order for a seed, the same rotation and its
    // one-column nudge, the same scoring, levels, speeds, keys, screen
    // and sounds, so a game played the same way goes the same way in
    // both. Its source is on the release card, compiled where it lies
    // (tetris(6)):
    //
    //     hc /usr/src/tetris/tetris.hs /usr/games/tetris
    //
    // **The units**: Game, the well, the keys and the frames; Shapes,
    // the pieces, their colours and their tests against the well; Look,
    // the screen; Noise, the sounds and the tune; Pilot, the demo's
    // player; Args, the arguments.
    //
    // **The Reggie terminal or nothing**: the full rows' white is one of
    // Hopper's own colours, LightestGray, which marks the program as
    // needing the Reggie terminal (Hopper_Editor_Project.md A18), so on
    // any other the VM says so and stops it, status 1, before it runs,
    // as the C stops itself.
    //
    // **Frames of two ticks**, 20 ms, by Ken's clock (Time.Millis): the
    // wait for the frame's tick, the sound's frames due by the clock, and
    // the screen's batch sent (Screen.Suspend and Resume), which sends
    // only the cells that changed. Gravity counts frames, two ticks each,
    // to the level's period, half a second a row at level 0 down to a
    // twentieth at 9, so what a game shows depends on its keys and its
    // frames, never on how long a frame's work took. Every key a frame
    // brings is acted on in order, but while full rows flash, while the
    // game stands paused and once it is over the keys wait, and the
    // first of them ends the flash, the pause or the game.
    //
    // **Held keys move on the game's own clock**, as the C's: the game
    // asks for key releases (Keyboard.Releases), so on the Reggie terminal
    // a held Left, Right or Down moves the piece every 2
    // frames, whatever the keyboard's repeat.
    //
    // `-d` plays a demo for a minute, each piece placed where the board
    // it leaves is best. `-s n` seeds the pieces' order, 1 when none is
    // given; `-l n` begins at level n.

    Hopper()
    {
        Game.Run();
    }
}
