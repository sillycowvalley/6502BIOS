procedure fail(n: integer);
begin
  case n of
    1: writeln('not P-code');
    2: writeln('label out of range');
    3: writeln('label not defined');
    4: writeln('too many constants');
    5: writeln('unknown instruction');
    6: writeln('too many sets');
    7: writeln('real constants not taken');
    8: writeln('too many instructions')
  end;
  goto 1
end;

(* instructions c * 1024 on (n bytes: buf0 for the first 1,024, else bufc) to
   the file name.jC *)
procedure write4(c, n: integer);
var a: integer;
begin
  fname := oname + '.j';
  if c < 10 then fname := fname + chr(48 + c)
  else fname := fname + chr(55 + c);
  assign(f, fname); rewrite(f);
  if c = 0 then for a := 0 to n - 1 do write(f, buf0[a])
  else for a := 0 to n - 1 do write(f, bufc[a]);
  close(f)
end;

(* the next line into lin[0..ll-1], without its line end *)
procedure getline;
var c: char; done: boolean;
begin ll := 0; done := false;
  while not done do
  begin
    if rpos = rlen then
    begin rlen := ReadAt(pname, rblk, rb[0], 2048); rblk := rblk + 8;
      rpos := 0;
      if rlen = 0 then begin reof := true; done := true end
    end;
    if not done then
    begin c := rb[rpos]; rpos := rpos + 1;
      if c = chr(10) then done := true
      else if (c <> chr(13)) and (ll < 255) then
        begin lin[ll] := c; ll := ll + 1 end
    end
  end
end;

(* the next integer on the line from lp *)
function num: integer;
var v: integer; neg: boolean;
begin
  while (lp < ll) and (lin[lp] <> '-') and ((lin[lp] < '0') or (lin[lp] > '9'))
    do lp := lp + 1;
  neg := false;
  if lp < ll then if lin[lp] = '-' then begin neg := true; lp := lp + 1 end;
  v := 0;
  while (lp < ll) and (lin[lp] >= '0') and (lin[lp] <= '9') do
  begin v := v * 10 + ord(lin[lp]) - 48; lp := lp + 1 end;
  if neg then num := -v else num := v
end;

(* a label's value *)
function labelled: integer;
begin i := num;
  if (i < 0) or (i > maxlabel) then fail(2);
  if labv[i] < 0 then fail(3);
  labelled := labv[i]
end;

(* n bytes of constants: kp moves down; C: their place in kb *)
function konst(n: integer): integer;
begin kp := kp - n;
  if kp < storetop - kmax then fail(4);
  konst := kp - (storetop - kmax)
end;

(* instruction pc: op, p, q *)
procedure emit;
var a: integer;
begin
  iv.i := q;
  if pc < 1024 then
  begin a := pc * 4;
    buf0[a] := chr(op); buf0[a+1] := chr(p);
    buf0[a+2] := iv.c[0]; buf0[a+3] := iv.c[1]
  end
  else
  begin
    if pc div 1024 <> chunk then
    begin if chunk > 0 then write4(chunk, 4096); chunk := pc div 1024
    end;
    a := (pc mod 1024) * 4;
    bufc[a] := chr(op); bufc[a+1] := chr(p);
    bufc[a+2] := iv.c[0]; bufc[a+3] := iv.c[1]
  end;
  pc := pc + 1
end;
