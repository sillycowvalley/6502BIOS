{ nrl.pas - NRL, Noel's Retro Lab's loop test: ten passes, each summing
  1 to 1000, a dot for each and the sum last, 500500 (Reggie16_NRL.md).
  An integer stops at 32767, so the sum is a longint, Turbo Pascal 4's
  two-word integer (Ken_Pascal_Project.md A168).

      pas /usr/src/pas/nrl.pas /nrl
      time /nrl }
program NRL;

var
  i, j : integer;
  s : longint;

begin
  for i := 1 to 10 do
  begin
    s := 0;
    for j := 1 to 1000 do
      s := s + j;
    Write('.')
  end;
  WriteLn(s)
end.
