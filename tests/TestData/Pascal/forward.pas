program Fwd;  { forward declarations, shl and shr, packed: PasTests.ForwardShiftsPacked }
var
  i, n, s : integer;
  a : packed array [1..4] of char;

function IsEven(k : integer) : boolean; forward;

function IsOdd(k : integer) : boolean;
begin
  if k = 0 then IsOdd := false else IsOdd := IsEven(k - 1)
end;

function IsEven;
var t : integer;
begin
  t := k;
  if t = 0 then IsEven := true else IsEven := IsOdd(t - 1)
end;

procedure Show(x, y : integer); forward;

procedure Twice(x : integer);
begin
  Show(x, x * 2)
end;

procedure Show;
begin
  WriteLn(x, ' ', y)
end;

begin
  WriteLn(IsEven(10), ' ', IsOdd(7), ' ', IsEven(3));
  Twice(21);
  n := 3;
  s := 5;
  WriteLn(1 shl 4, ' ', 256 shr 3, ' ', s shl n, ' ', (-1) shr 12, ' ', -1 shr 12, ' ', s shl 9, ' ', 1000 shr n);
  WriteLn(s shl 0, ' ', s shl 16, ' ', s shr 20, ' ', (-32767 - 1) shr 15, ' ', $1234 shl 8, ' ', $1234 shr 8);
  i := s shl n shl 1 + 1;
  WriteLn(i, ' ', (i shr 2) shl 2, ' ', i shl s, ' ', i shr s);
  for i := 1 to 4 do a[i] := Chr(Ord('a') + i);
  for i := 4 downto 1 do Write(a[i]);
  WriteLn
end.
