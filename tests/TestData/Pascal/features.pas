program Features;  { pas's features at work: PasTests.Features checks what it prints }
const
  Ten = 10;
  Greeting = 'Hello';
  Letters : string[5] = 'abcde';
var
  i, j, n : integer;
  c : char;
  b, d : boolean;
  l, m : longint;
  r : real;
  a : array [1..5] of integer;
  w : array [-2..2] of char;

procedure Show(x : integer; y : integer);
begin
  Write(x, ',', y, ' ')
end;

function Twice(x : integer) : integer;
begin
  Twice := x * 2
end;

function Fact(k : integer) : longint;
begin
  if k <= 1 then Fact := 1 else Fact := k * Fact(k - 1)
end;

function Max(p, q : integer) : integer;
var t : integer;
begin
  t := p;
  if q > t then t := q;
  Max := t
end;

begin
  WriteLn(Greeting, ' ', Ten);
  for i := 1 to 5 do a[i] := i * i;
  for i := 5 downto 1 do Write(a[i], ' ');
  WriteLn;
  Show(3, -4);
  WriteLn(Twice(21), ' ', Max(7, 9), ' ', Max(-7, -9));
  WriteLn(Fact(10));
  c := 'A';
  c := Succ(c);
  WriteLn(c, Ord(c), ' ', Chr(Ord(c) + 1), ' ', Letters[2]);
  b := true; d := not b;
  WriteLn(b, ' ', d, ' ', b and d, ' ', b or d);
  n := 0;
  repeat n := n + 3 until n > 10;
  WriteLn(n, ' ', n div 4, ' ', n mod 4, ' ', -n div 4, ' ', Odd(n), ' ', Abs(-5), ' ', Sqr(6));
  l := 100000; m := l * 3 + 7;
  WriteLn(m, ' ', m div 1000, ' ', m mod 1000);
  if (l > 99999) and not (m < 0) then WriteLn('ok1');
  if (n = 3) or (n = 12) then WriteLn('ok2') else WriteLn('bad2');
  j := 0;
  while (j < 100) and (j <> 50) do j := j + 7;
  WriteLn(j);
  WriteLn(i:5, '|', 'x':3, '|', true:6, '|', l:8);
  r := 1;
  for i := 1 to 10 do r := r * 2;
  WriteLn(r:8:1, ' ', r / 3:7:3);
  for i := -2 to 2 do w[i] := Chr(Ord('m') + i);
  for i := -2 to 2 do Write(w[i]);
  WriteLn;
  WriteLn(i = 2, ' ', a[2] + a[3] * 2);
end.
