program StrFuncs;
{ Functions of a string or a char on either side of + and the comparisons }
type s9 = string[9];
var s : s9; i : integer;
function c(i : integer) : char; begin c := chr(64 + i); end;
function f(i : integer) : s9; begin f := c(i) + 'z'; end;
begin
  s := 'Bz'; i := 2;
  writeln(c(1) + c(2), c(1) + f(2), f(1) + c(2), c(3) + s, s + c(3), c(1) + (c(2) + c(3)));
  if c(2) + 'z' = f(2) then writeln('1');
  if c(2) < f(2) then writeln('2');
  if c(3) > f(2) then writeln('3');
  if s = f(i) then writeln('4');
  if f(i) <> s then writeln('no');
  if (c(1) + f(1)) + (f(2) + (c(3) + f(3))) = 'AAzBzCCz' then writeln('5');
  s := concat(c(1), c(2), f(3), 'q'); writeln(s, length(f(4)), copy(f(5) + f(6), 2, 2), pos(c(6), f(6)));
  if s[1] = 'A' then if s[1] < s then if s > s[1] then if s[2] + '' = s[2] then if f(1) > s[1] then writeln('6');
  writeln(f(1):5);
end.
