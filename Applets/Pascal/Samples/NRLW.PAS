{ NRLW.PAS - /usr/src/pas/nrl.pas for Turbo Pascal 3.01A, as run for
  Turbo_Pascal_Z80_Reference.md: v3 has no longint, so the sum is two
  integers, ten-thousands and units, the carry taken by hand: a 16-bit
  add and a compare a step, less than Ken's 32-bit add. It prints
  500500 as Ken's does. CR LF and a closing ^Z, as v3's editor writes
  a file. }
program NRL;

var
  i, j : integer;
  hi, lo : integer;

begin
  for i := 1 to 10 do
  begin
    hi := 0;
    lo := 0;
    for j := 1 to 1000 do
    begin
      lo := lo + j;
      if lo >= 10000 then
      begin
        lo := lo - 10000;
        hi := hi + 1
      end
    end;
    Write('.')
  end;
  if hi > 0 then
  begin
    Write(hi);
    if lo < 1000 then Write('0');
    if lo < 100 then Write('0');
    if lo < 10 then Write('0')
  end;
  WriteLn(lo)
end.
