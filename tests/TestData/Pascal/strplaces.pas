program StrPlaces;
{ A routine's strings in files, Insert, Str and Val, an outer routine's, 255 characters long }
type s20 = string[20];
const hello : s20 = 'typed';
var f : text; g : string; i, e : integer; big : longint;
function name : s20; begin name := 'places.txt'; end;
function wide(c : char; n : integer) : string;
var w : string;
begin w := ''; while length(w) < n do w := w + c; wide := w; end;
procedure files;
var l, n : s20; k, code : integer; r : longint;
const own : s20 = 'own';
  procedure deep(x : s20);
  var y : s20;
    procedure deeper;
    begin
      insert('<', n, 1); delete(l, 1, 1); str(k, y); val('77', k, code);
      x := x + y + own; writeln(l, n, x, y, k, code, sizeof(y), sizeof(x), sizeof(l));
      y := l[1] + x[2] + own[1] + hello; y[1] := l[2]; writeln(y, length(l), length(x));
      if l = n then writeln('?'); if l < n then writeln('lt') else writeln('ge');
    end;
  begin deeper; deeper; writeln(x, y); end;
begin
  n := name; k := 5;
  assign(f, n); rewrite(f); writeln(f, 'line one'); writeln(f, name, hello:8, wide('w', 3)); close(f);
  assign(f, name); reset(f); readln(f, l); write(l, '|'); readln(f, l); writeln(l); close(f);
  deep(l); writeln(n, l, k);
  str(123456, l); val(l, r, code); writeln(r, code);
end;
{$S+}
begin
  files;
  g := wide('x', 255); writeln(length(g), length(g + 'y'), length(copy(wide('y', 255), 250, 255)));
  g := name; case length(name) of 6 : writeln('six'); end;
  for i := 1 to length(name) do write(copy(name, i, 1), '.'); writeln;
  if name = '' then writeln('empty'); writeln(wide('q', 0), '|', wide('q', 0) = '');
end.
