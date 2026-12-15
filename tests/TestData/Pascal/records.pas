program Records;  { records: PasTests.Records checks what it prints }
type
  Point = record
    x, y : integer;
    tag : char
  end;
  Pt = Point;
  Row = array [1..4] of Point;
  Score = integer;
var
  p, q : Point;
  r : Pt;
  pts : Row;
  big : array [0..2] of record
    n : longint;
    ok : boolean;
    v : real
  end;
  s : Score;
  i : integer;

procedure Move(var a : Point; dx, dy : integer);
begin
  a.x := a.x + dx;
  a.y := a.y + dy
end;

procedure Show(var a : Point);
begin
  WriteLn(a.tag, '(', a.x, ',', a.y, ')')
end;

procedure Bump(var n : integer);
begin
  n := n + 100
end;

begin
  p.x := 3; p.y := 4; p.tag := 'P';
  q := p;
  q.tag := 'Q';
  Move(q, 10, 20);
  Show(p); Show(q);
  r := q;
  r.tag := 'R';
  Show(r);
  for i := 1 to 4 do
  begin
    pts[i].x := i * 10;
    pts[i].y := -i;
    pts[i].tag := Chr(Ord('a') + i - 1)
  end;
  pts[2] := p;
  for i := 1 to 4 do Show(pts[i]);
  Move(pts[3], 1, 1);
  Show(pts[3]);
  Bump(pts[4].x);
  Bump(p.y);
  WriteLn(pts[4].x, ' ', p.y);
  big[1].n := 100000;
  big[1].ok := true;
  big[2].v := 5 / 2;
  big[2].n := big[1].n * 3;
  WriteLn(big[1].n, ' ', big[1].ok, ' ', big[0].ok, ' ', big[2].v:4:1, ' ', big[2].n);
  s := pts[1].x + pts[2].y;
  WriteLn(s)
end.
