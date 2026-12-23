program Builtins;
{ Hi, Lo, Swap, UpCase, SizeOf, FillChar, Move, Random, Delay, the screen and Halt(3) }
type col = (red, green, blue); rec = record a : integer; b : array[1..5] of char end; s9 = string[9];
var i, j, n, lo1, hi1 : integer; c : char; a : array[1..300] of char; b : array[1..300] of char; r : rec; q : array[1..3] of rec;
  s : s9; x : real; k : col; l : longint; ok : boolean; t0 : longint;
begin
  WriteLn(Hi(513), ' ', Lo(513), ' ', Swap(513), ' ', Hi($C001), ' ', Swap(255));
  i := 513; WriteLn(Hi(i), ' ', Lo(i), ' ', Swap(i) + 1);
  WriteLn(SizeOf(integer), SizeOf(real), SizeOf(col), SizeOf(k), ' ', SizeOf(rec), ' ', SizeOf(q), ' ', SizeOf(q[1]), ' ', SizeOf(q[2].b), ' ', SizeOf(s9), ' ', SizeOf(s), ' ', SizeOf(a), ' ', SizeOf(l), SizeOf(r.a));
  c := 'z'; WriteLn(UpCase(c), UpCase('a'), UpCase('['), UpCase('5'));
  FillChar(a, SizeOf(a), 'x'); a[300] := 'e'; Move(a, b, 300);
  WriteLn(b[1], b[256], b[299], b[300]);
  for i := 1 to 300 do a[i] := Chr(i mod 200 + 32);
  b := a; Move(a[1], a[3], 298); ok := true;
  for i := 3 to 300 do if a[i] <> b[i - 2] then ok := false; WriteLn(ok);
  a := b; Move(a[3], a[1], 298); ok := true;
  for i := 1 to 298 do if a[i] <> b[i + 2] then ok := false; WriteLn(ok);
  s := 'abcdefghi'; FillChar(s[3], 4, '*'); WriteLn(s); FillChar(s, SizeOf(s), 0);
  WriteLn(Length(s)); FillChar(r, SizeOf(r), 0); WriteLn(r.a);
  FillChar(q[2].b, 5, 65); WriteLn(q[2].b);
  lo1 := 100; hi1 := -1; n := 0; for i := 1 to 2000 do begin j := Random(6); n := n + j;
  if j < lo1 then lo1 := j; if j > hi1 then hi1 := j end;
  WriteLn(lo1, ' ', hi1, ' ', (n > 4700) and (n < 5300));
  ok := true; x := 0; for i := 1 to 200 do begin x := Random;
  if (x < 0) or (x >= 1) then ok := false end; WriteLn(ok, ' ', x:5:3);
  Randomize; i := Random(10); t0 := Millis; Delay(50); l := Millis - t0;
  WriteLn((l >= 50) and (l < 60));
  ClrScr; GotoXY(10, 5); ClrEol; WriteLn; if n > 0 then Halt(n div n + 2); WriteLn('no')
end.
