program Enums;  { enumerations and subranges: PasTests.EnumsAndSubranges }
type
  Colour = (Red, Green, Blue, Yellow);
  Digit = 0..9;
  Upper = 'A'..'Z';
  Warm = Red..Blue;
  Counts = array [Colour] of integer;
var
  c, d : Colour;
  w : Warm;
  i : Digit;
  u : Upper;
  n : integer;
  k : Counts;
  seen : array [char] of boolean;
  flags : array [boolean] of integer;
  sq : array [Digit] of integer;
  pair : array [Red..Green] of char;
  mode : (Off, Slow, Fast);

function Next(x : Colour) : Colour;
begin
  if x = Yellow then Next := Red else Next := Succ(x)
end;

procedure Bump(var t : integer);
begin
  t := t + 1
end;

begin
  c := Green;
  d := Pred(Yellow);
  WriteLn(Ord(c), ' ', Ord(d), ' ', Ord(Yellow), ' ', c < d, ' ', d >= Yellow, ' ', c <> d);
  for c := Red to Yellow do k[c] := Ord(c) * 10;
  WriteLn(k[Red], ' ', k[Green], ' ', k[Blue], ' ', k[Yellow]);
  c := Blue;
  for n := 1 to 6 do
  begin
    Bump(k[c]);
    c := Next(c)
  end;
  WriteLn(k[Red], ' ', k[Green], ' ', k[Blue], ' ', k[Yellow], ' ', Ord(c));
  case c of
    Red: WriteLn('red');
    Green, Blue: WriteLn('green or blue');
  else WriteLn('yellow')
  end;
  for i := 0 to 9 do sq[i] := i * i;
  WriteLn(sq[3], ' ', sq[9]);
  for u := 'A' to 'Z' do seen[u] := Odd(Ord(u));
  WriteLn(seen['A'], ' ', seen['B'], ' ', seen['a']);
  flags[false] := 7;
  flags[true] := 8;
  WriteLn(flags[1 > 2], flags['x' = 'x']);
  pair[Red] := 'r';
  pair[Green] := 'g';
  w := Green;
  WriteLn(pair[Red], pair[w], ' ', Ord(w));
  mode := Fast;
  if mode > Slow then WriteLn('fast ', Ord(mode));
  i := 7;
  u := 'Q';
  WriteLn(i + 1, ' ', u, Chr(Ord(u) + 1))
end.
