program Ptrs;  { pointers, New, Dispose, Mark, Release, nil and with: PasTests.PointersAndWith }
type
  Link = ^Node;
  Node = record
    val : integer;
    name : packed array [1..3] of char;
    next : Link
  end;
  Pair = record a, b : integer end;
var
  head, p, q : Link;
  i, sum : integer;
  pr : Pair;
  m : ^integer;

procedure Push(v : integer);
var n : Link;
begin
  New(n);
  n^.val := v;
  n^.next := head;
  with n^ do
  begin
    name[1] := Chr(Ord('a') + v);
    name[2] := 'x';
    name[3] := name[1]
  end;
  head := n
end;

function Count(l : Link) : integer;
var c : integer;
begin
  c := 0;
  while l <> nil do
  begin
    c := c + l^.val;
    l := l^.next
  end;
  Count := c
end;

begin
  head := nil;
  for i := 1 to 5 do Push(i);
  WriteLn(Count(head), ' ', head^.val, ' ', head^.next^.val, ' ', head^.name[1], head^.name[2], head^.next^.name[3]);
  p := head^.next;
  head^.next := p^.next;
  Dispose(p);
  WriteLn(Count(head));
  with pr do begin a := 3; b := a * 4 end;
  WriteLn(pr.a + pr.b);
  Mark(q);
  New(m);
  m^ := 1234;
  WriteLn(m^ + 1);
  Release(q);
  sum := 0;
  p := head;
  while p <> nil do with p^ do begin sum := sum + val; p := next end;
  WriteLn(sum, ' ', p = nil, ' ', head <> nil)
end.
