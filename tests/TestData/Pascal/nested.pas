program Nested;  { outer routines' variables, for over any variable: PasTests.NestedAndFor }
var
  g, n : integer;
  big : array [1..300] of integer;
  w : char;
function Outer(a : integer; var r : integer) : integer;
var
  x, total : integer;
  name : array [1..3] of char;
  procedure Add(k : integer);
  var j : integer;
    procedure Deep;
    begin
      total := total + k + a;
      r := r + 1
    end;
  begin
    for j := 1 to k do Deep;
    x := x + j
  end;
  function Twice : integer;
  begin
    Twice := a * 2 + name[2]
  end;
begin
  total := 0;
  x := 0;
  r := 0;
  name[1] := 'a';
  name[2] := Chr(3);
  name[3] := 'c';
  Add(2);
  Add(3);
  Outer := total * 100 + x + Twice
end;
function Fact(k : integer) : integer;
  function Below : integer;
  begin
    if k <= 1 then Below := 1 else Below := Fact(k - 1)
  end;
begin
  Fact := k * Below
end;
procedure Loops;
var i, j, s, lim : integer;
  c : char;
begin
  s := 0;
  lim := 4;
  for i := 1 to lim do
    for j := i downto 1 do s := s + j;
  Write(s, ' ', i, ' ');
  s := 0;
  for i := 5 to 4 do s := s + 1;
  for c := 'a' to 'e' do Write(c);
  for i := lim * 2 downto lim do s := s + i;
  WriteLn(' ', s)
end;
begin
  WriteLn(Outer(10, n), ' ', n);
  WriteLn(Fact(7));
  Loops;
  for g := 1 to 300 do big[g] := g;
  n := 0;
  for g := 300 downto 1 do n := n + big[g] div 3;
  WriteLn(n);
  for w := 'x' to 'z' do Write(w);
  WriteLn
end.
