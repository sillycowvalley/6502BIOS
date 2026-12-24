program StrOvl;
{ Overlays with strings by value and a string result }
type s20 = string[20];
var g : s20;
overlay function up(s : s20) : s20;
var i : integer; r : s20;
begin r := ''; for i := 1 to length(s) do r := r + chr(ord(s[i]) - 32); up := r; end;
overlay procedure show(s : s20; var t : s20);
var a : s20;
  procedure put(x : s20); begin writeln('[', x + a, ']'); t := x; end;
begin a := s + '.'; put(s); put(a); end;
begin
  g := up('abc') + up('def'); show(g, g); writeln(g); show(up(up('z')), g);
  writeln(up('one'), up('two'));
end.
