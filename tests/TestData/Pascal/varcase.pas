program VarCase;  { var parameters and case: PasTests.VarParametersAndCase checks what it prints }
var
  g, h : integer;
  c : char;
  t : array [1..3] of integer;
  f : array [0..3] of char;
  k : integer;

procedure Swap(var a, b : integer);
var x : integer;
begin
  x := a; a := b; b := x
end;

procedure Inc2(var n : integer; by : integer);
begin
  n := n + by
end;

procedure Twice(var n : integer);
begin
  Inc2(n, n)
end;

procedure Up(var ch : char);
begin
  ch := Chr(Ord(ch) - 32)
end;

function Kind(n : integer) : integer;
begin
  case n of
    0: Kind := 10;
    1, 2: Kind := 20;
    3..5: Kind := 30;
    -9..-1, 100: Kind := 40
  else
    Kind := 50
  end
end;

procedure Local;
var a, b : integer;
begin
  a := 1; b := 2;
  Swap(a, b);
  WriteLn(a, ' ', b)
end;

begin
  g := 3; h := 4;
  Swap(g, h);
  WriteLn(g, ' ', h);
  Inc2(g, 10);
  Twice(g);
  WriteLn(g);
  t[1] := 7; t[2] := 8; t[3] := 9;
  Swap(t[1], t[3]);
  WriteLn(t[1], t[2], t[3]);
  c := 'q';
  Up(c);
  f[2] := 'z';
  Up(f[2]);
  WriteLn(c, f[2]);
  Local;
  for k := -2 to 7 do Write(Kind(k), ' ');
  WriteLn(Kind(100), ' ', Kind(-10));
  c := 'b';
  case c of
    'a': WriteLn('A');
    'b', 'c': begin Write('B'); WriteLn('C') end;
  end;
  case g * 2 of
    56: WriteLn('fifty-six')
  else
    WriteLn('other'); WriteLn('two')
  end
end.
