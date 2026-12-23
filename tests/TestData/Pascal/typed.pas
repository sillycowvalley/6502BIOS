program Typed;
{ typed constants: numbers and arrays, in routines and overlays too }
type s5 = string[5]; m = array[1..2, 0..2] of integer; day = (mon, tue, wed); big = array[1..200] of integer;
const
  n : integer = 5; neg : integer = -2; hx : integer = $C000; l : longint = 100000; sl : longint = -7; c : char = 'x'; b : boolean = true; d : day = tue;
  two = 2;
  a : array[1..3] of integer = (10, 20, two * 15);
  la : array[-1..1] of longint = (-1, 70000, 3);
  ch : array[1..5] of char = 'hello'; cl : array[1..3] of char = ('a', 'b', #67);
  g : m = ((1, 2, 3), (4, 5, 6)); cg : array[1..2] of array[1..2] of char = ('ab', 'cd');
  days : array[mon..wed] of integer = (31, 28, SizeOf(m)); t5 : s5 = 'abc'; t9 : string[9] = 'z';
var i, sum : integer;
procedure Count;
const calls : integer = 0; w : array[0..1] of integer = (7, 8);
begin calls := calls + 1; w[1] := w[1] + 1; Write(calls, ':', w[0], w[1], ' ') end;
overlay procedure O; const k : integer = 9; z : string[3] = 'ovl'; begin k := k + 1; Write(k, z, ' ') end;
function Fact(n : integer) : integer; const depth : integer = 0; begin depth := depth + 1; if n < 2 then Fact := depth else Fact := Fact(n - 1) end;
begin
  WriteLn(n, ' ', neg, ' ', hx, ' ', l, ' ', sl, ' ', c, ' ', b, ' ', Ord(d));
  for i := 1 to 3 do Write(a[i], ' '); for i := -1 to 1 do Write(la[i], ' '); WriteLn(ch, cl);
  sum := 0; for i := 0 to 2 do sum := sum + g[1, i] * 10 + g[2, i];
  WriteLn(sum, ' ', cg[2][1], ' ', days[mon], ' ', days[wed], ' ', t5, t9);
  n := n + 1; a[2] := n; WriteLn(n, ' ', a[2]); Count; Count; O; O;
  WriteLn(Fact(4), ' ', SizeOf(a), SizeOf(t5), SizeOf(n));
end.
