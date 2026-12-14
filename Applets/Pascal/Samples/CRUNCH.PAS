{ CRUNCH.PAS - /usr/src/pas/crunch.pas, Interface Age's Cruncher, for
  Turbo Pascal 3.01A, as run for Turbo_Pascal_Z80_Reference.md: Ken's
  listing as it stands. CR LF and a closing ^Z, as v3's editor writes
  a file. }
{ crunch.pas - Interface Age's benchmark program, June 1980: the Prime
  Number Cruncher (Reggie16_Interface_Age.md). For each N to 1000 the K
  from 2 to 500, L = N div K: L of 0 is a prime, printed; L of 1 goes
  on; N not L times K goes on; and N that is L times K is not a prime.
  An integer is whole, so M > L is L * K short of N, and the K loop is
  a while, which Pascal can leave.

      pas /usr/src/pas/crunch.pas /crunch
      time /crunch }
program Cruncher;

var
  n, k, l : integer;
  composite, done : boolean;

begin
  WriteLn('Starting:');
  for n := 1 to 1000 do
  begin
    composite := false;
    done := false;
    k := 2;
    while not done and (k <= 500) do
    begin
      l := n div k;
      if l = 0 then
        done := true
      else if (l <> 1) and (l * k = n) then
      begin
        composite := true;
        done := true
      end
      else
        k := k + 1
    end;
    if not composite then
      Write(n, ' ')
  end;
  WriteLn(Chr(7));
  WriteLn('Finished.')
end.
