{ NRLR.PAS - /usr/src/pas/nrl.pas for Turbo Pascal 3.01A, as run for
  Turbo_Pascal_Z80_Reference.md: v3 has no longint, so the sum is v3's
  own six-byte real, written with no decimals, 500500. What a v3
  programmer would write; it does more than Ken's 32-bit add.
  CR LF and a closing ^Z, as v3's editor writes a file. }
program NRL;

var
  i, j : integer;
  s : real;

begin
  for i := 1 to 10 do
  begin
    s := 0;
    for j := 1 to 1000 do
      s := s + j;
    Write('.')
  end;
  WriteLn(s:6:0)
end.
