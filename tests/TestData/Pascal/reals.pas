program Reals;
{ Reals: constants, typed constants, Round, Int, Frac, Sqrt, Str, Val, files }
const pi = 3.14159265; e = 2.71828; neg = -1.5; big = 1E10; tiny = 2.5e-3;
type ar = array[1..3] of real;
const t : real = 1.25; a : ar = (0.1, -2, 3e2);
var r, s : real; i : integer; l : longint; str1 : string[20]; code : integer; f : text;
function half(x : real) : real; begin half := x / 2; end;
begin
  r := 1.5; writeln(r:0:3, ' ', pi:0:6, ' ', e:0:5, ' ', neg:6:1, '|', big:0:0, ' ', tiny:0:4);
  writeln(t:0:2, a[1]:5:1, a[2]:6:1, a[3]:6:1); a[2] := a[2] * 1.5; writeln(a[2]:0:2);
  writeln(r + 1:0:2, r * 2.5:7:2, 2 * r - 0.25:7:2, half(3):6:2, half(-pi):8:4);
  i := 7; r := i; writeln(r:0:1); r := -3; writeln(r:0:1); r := 100000; writeln(r:0:0); r := i / 2; writeln(r:0:2);
  if r = 3.5 then writeln('eq'); if r > 3.4999 then writeln('gt'); if 3 < r then writeln('lt'); if r <= -1 then writeln('bad');
  writeln(round(2.5), round(-2.5), round(0.49999997), round(2.4999), round(-0.4), round(1234.5), round(32767.2), round(i));
  writeln(int(3.75):0:2, int(-3.75):7:2, int(0.5):5:1, int(123456.7):9:1, int(1e9):12:0, int(-1.0):5:1, int(65536.5):8:1, int(256.25):6:1);
  writeln(frac(3.75):0:2, frac(-3.75):7:2, frac(0.5):5:1, frac(5):5:1);
  writeln(sqrt(2):0:7, sqrt(4):5:1, sqrt(0.25):5:2, sqrt(0):4:1, sqrt(1e10):9:1, sqrt(3):10:7, sqrt(-1):6:1, sqrt(sqr(3.0) + sqr(4.0)):5:1);
  str(pi:8:3, str1); writeln('[', str1, ']'); str(r, str1); writeln('[', str1, ']'); str(-0.5:0:1, str1); writeln(str1);
  val('3.25', r, code); writeln(r:0:3, ' ', code); val('-12e2', r, code); writeln(r:0:1, ' ', code); val('1.2x', r, code); writeln(r:0:1, ' ', code);
  val('', r, code); writeln(code); val('1e', r, code); writeln(code); val('1.5E+3', a[3], code); writeln(a[3]:0:1, code); val('x', r, code); writeln(code);
  val('12', i, code); writeln(i, code); val('70000', l, code); writeln(l, code);
  assign(f, 'r.txt'); rewrite(f); writeln(f, pi:9:4, '|', r); close(f); reset(f); readln(f, str1); writeln(str1); close(f);
  r := 0.1; s := 0; for i := 1 to 10 do s := s + r; writeln(s:0:6); case trunc(2.9) of 2 : writeln('two'); end;
  r := 12345678901.0; writeln(r:0:0); r := 4294967296; writeln(r:0:0); writeln(abs(-1.5):0:1, sqr(1.5):5:2, -r:0:0);
  writeln('[', 1e10:15:0, ']', -4e9:14:1, '|', 1e20:24:1, '|', 1/0:6:1, sqrt(-1):8:2, 1.5e38*10:7:1, 1e30:0:0);
  for i := 1 to 3 do write(a[i]:0:1, ' '); writeln(1.5 + 2.25:0:2, ' ', 7 / 2:0:1);
end.
