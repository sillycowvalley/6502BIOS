program Struct;  { arrays and records of anything: PasTests.Structures }
type
  Name = packed array [1..4] of char;
  Grid = array [1..3, 1..4] of integer;
  Inner = record
    a, b : integer;
  end;
  Outer = record
    id : Name;
    inn : Inner;
    vals : array [0..2] of longint;
    case kind : integer of
      1 : (n : integer; c : char);
      2 : (lo, hi : char)
  end;
  Table = array [1..3] of Outer;

var
  g, h : Grid;
  o : Outer;
  t : Table;
  i, j, k : integer;
  total : longint;

function Sum(x : Grid) : integer;  { a copy: x is its own }
var r, c, s : integer;
begin
  s := 0;
  r := 1;
  while r <= 3 do
  begin
    c := 1;
    while c <= 4 do
    begin
      s := s + x[r, c];
      x[r, c] := 0;
      c := c + 1
    end;
    r := r + 1
  end;
  Sum := s
end;

procedure Fill(var x : Grid; base : integer);
var r, c : integer;
begin
  r := 1;
  while r <= 3 do
  begin
    c := 1;
    while c <= 4 do
    begin
      x[r][c] := base + r * 10 + c;
      c := c + 1
    end;
    r := r + 1
  end
end;

procedure Local;
var
  w : array [1..5] of Inner;
  q : Inner;
  n : integer;
begin
  n := 1;
  while n <= 5 do
  begin
    w[n].a := n;
    w[n].b := n * n;
    n := n + 1
  end;
  q := w[4];
  w[1] := q;
  WriteLn(w[1].a, ' ', w[1].b, ' ', w[5].b, ' ', q.a + q.b)
end;

procedure Show(r : Outer);
begin
  Write(r.id[1], r.id[4], ' ', r.inn.a, ' ', r.inn.b, ' ', r.vals[2], ' ', r.kind);
  if r.kind = 1 then WriteLn(' ', r.n, ' ', r.c) else WriteLn(' ', r.lo, r.hi)
end;

begin
  Fill(g, 100);
  WriteLn(g[1, 1], ' ', g[3, 4], ' ', g[2][3]);
  h := g;
  h[2, 2] := -5;
  WriteLn(Sum(h), ' ', h[2, 2], ' ', g[2, 2]);
  for i := 1 to 3 do
    for j := 1 to 4 do
      g[i, j] := i * j;
  k := 0;
  for i := 1 to 3 do
    for j := 1 to 4 do
      k := k + g[i, j];
  WriteLn(k);
  o.id[1] := 'a'; o.id[2] := 'b'; o.id[3] := 'c'; o.id[4] := 'd';
  o.inn.a := 7;
  o.inn.b := o.inn.a * 6;
  o.vals[0] := 100000;
  o.vals[2] := o.vals[0] * 3;
  o.kind := 1;
  o.n := 513;
  o.c := 'z';
  Show(o);
  t[2] := o;
  t[2].kind := 2;
  t[3].inn := t[2].inn;
  t[3].inn.b := t[3].inn.b + 1;
  Show(t[2]);
  WriteLn(t[3].inn.a, ' ', t[3].inn.b, ' ', t[2].inn.b, ' ', Ord(t[2].lo), ' ', Ord(t[2].hi));
  total := 0;
  for i := 0 to 2 do total := total + t[2].vals[i];
  WriteLn(total);
  Local
end.
