program Alpha;  { packed arrays of char as names, goto: PasTests.CharArraysAndGoto }
label 2, 3;
type
  Alfa = packed array [1..8] of char;
  Node = record name : Alfa; n : integer end;
var
  a, b : Alfa;
  words : array [1..4] of Alfa;
  nd : Node;
  i, j, k : integer;

function Find(x : Alfa) : integer;
label 1;
var m : integer;
begin
  Find := 0;
  for m := 1 to 4 do
    if words[m] = x then begin Find := m; goto 1 end;
  1:
end;

procedure Sort;
var p, q : integer; t : Alfa;
begin
  for p := 1 to 3 do
    for q := p + 1 to 4 do
      if words[q] < words[p] then
      begin
        t := words[p];
        words[p] := words[q];
        words[q] := t
      end
end;

begin
  words[1] := 'while   ';
  words[2] := 'begin   ';
  words[3] := 'repeat  ';
  words[4] := 'end     ';
  a := 'repeat  ';
  b := a;
  WriteLn(Find(a), ' ', Find('end     '), ' ', Find('until   '), ' ', a = b, ' ', a <> words[1], ' ', a > 'begin   ', ' ', a <= 'begin   ');
  Sort;
  for i := 1 to 4 do begin for j := 1 to 8 do Write(words[i][j]); Write('|') end;
  WriteLn;
  nd.name := 'node    ';
  if nd.name >= 'node    ' then WriteLn('ge');
  k := 0;
  i := 0;
  2: i := i + 1;
  k := k + i;
  if i < 10 then goto 2;
  WriteLn(k);
  goto 3;
  WriteLn('skipped');
  3: WriteLn('done')
end.
