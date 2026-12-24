program Locals;
{ Strings in routines: variables, value parameters, results; each call has its own }
type str20 = string[20];
     str5 = string[5];
var g : str20; p, q : ^str20; i : integer;

procedure plain;
var s : str20; t : string[3]; n : integer;
begin
  s := 'hello'; t := 'abcdef'; n := 7;
  s := s + ' ' + t;
  writeln(s, '|', t, '|', n, '|', length(s));
  s[1] := 'J'; writeln(s[1], s[2], s);
  insert('XX', s, 3); delete(s, 1, 1); writeln(s:12, '|');
  str(n:4, t); writeln(t, '|');
  if s = 'eXXllo abc' then writeln('eq') else writeln('ne');
end;

procedure count(n : integer; s : str20);
var mine : str5;
begin
  mine := s;
  s := s + '*';
  if n > 0 then count(n - 1, s);
  writeln(n, ' ', s, ' ', mine);
end;

function rev(s : str20) : str20;
begin
  if length(s) <= 1 then rev := s
  else rev := rev(copy(s, 2, 20)) + s[1];
end;

function pad(s : str20; n : integer) : str20;
var r : str20;
begin
  r := s;
  while length(r) < n do r := r + '.';
  pad := r;
  if n = 3 then exit;
  pad := '<' + r + '>';
end;

procedure bang(var s : str20);
begin s := s + '!'; end;

function letter(i : integer) : char;
var t : str5;
begin t := 'abcde'; letter := t[i]; end;

procedure outer(p : str20);
var o : str20;
  procedure inner;
  var q : str5;
  begin
    q := 'in';
    o := o + q + p;
    p[1] := 'Z';
    o[2] := p[1];
    bang(o);
    writeln(o, length(o), ' ', p, pos('in', o), o[1]);
    if o > p then writeln('gt');
  end;
begin
  o := 'out'; inner; bang(o); bang(p); writeln(o, ' ', p);
end;

procedure fwd(s : str20; k : integer); forward;
procedure other(z : str20);
var y : str5;
begin y := z; if length(z) < 6 then fwd(z + y, 1); writeln('other ', z, y); end;
procedure fwd;
var w : str5;
begin w := 'w'; writeln('fwd ', s, w, k); if k > 0 then other(s + 'q'); end;

begin
  new(p); q := p; dispose(p);
  plain; count(3, 'a'); g := 'abcdef';
  writeln(rev(g)); writeln(rev('x' + g) + rev('123') + '-' + rev(rev(g)));
  writeln(pad('q', 5), pad('q', 3), pad('q', 0));
  if pad('a', 4) = pad('a', 4) then writeln('same');
  if pad('a', 4) < rev('zz') then writeln('less') else writeln('more');
  g := 'a' + (pad('b', 3) + (rev('cd') + ('e' + rev('fg')))); writeln(g);
  writeln(letter(1) + letter(2) + 'x' + letter(3), length(rev(g)), pos('g', rev(g)));
  outer('par'); fwd('F', 1);
  count(0, 'c'); count(1, letter(3));
  g := 'loc'; insert(rev(g), g, 2); writeln(g);
  for i := 1 to 1000 do g := pad(rev('ab'), 4);
  new(p); if p = q then writeln(g, ' given back') else writeln('leak');
end.
