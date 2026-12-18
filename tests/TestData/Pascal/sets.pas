program Sets;  { sets: PasTests.Sets }
type
  Sym = (ident, number, plus, minus, times, semi, comma, eofsy);
  Syms = set of Sym;
  Chars = set of char;
var
  s, t : Syms;
  letters, digits : Chars;
  c : char;
  n, i : integer;
  small : set of 0..15;
  r : record a : Syms; b : integer end;

function Count(x : Syms) : integer;
var k : Sym; m : integer;
begin
  m := 0;
  for k := ident to eofsy do if k in x then m := m + 1;
  Count := m
end;

procedure Show(x : Syms);
var k : Sym;
begin
  for k := ident to eofsy do if k in x then Write(Ord(k));
  WriteLn
end;

procedure Skip(fsys : Syms; sy : Sym);
begin
  if not (sy in fsys) then Write('-') else Write('+');
  if sy in fsys + [semi] then WriteLn('!') else WriteLn('.')
end;

begin
  s := [plus, minus];
  t := s + [times..comma];
  Show(t);
  WriteLn(Count(t), ' ', Count([]), ' ', Count(t - s), ' ', Count(t * [minus, semi, eofsy]));
  Skip(s, plus);
  Skip(s, semi);
  Skip([ident], number);
  letters := ['a'..'z', 'A'..'Z', '_'];
  digits := ['0'..'9'];
  n := 0;
  for c := ' ' to '~' do if c in letters + digits then n := n + 1;
  WriteLn(n);
  small := [1, 3, 15];
  i := 0;
  for n := 0 to 20 do if n in small then i := i + n;
  WriteLn(i, ' ', 300 in small, ' ', -1 in small);
  r.a := [ident] + t;
  r.b := 7;
  Show(r.a);
  WriteLn(s = [minus, plus], ' ', s <> t, ' ', s <= t, ' ', t <= s, ' ', t >= s, ' ', [] <= s);
  if (r.b = 7) and (eofsy in r.a + [eofsy]) and not ('x' in digits) then WriteLn('ok')
end.
