(* the relations' and ord's p for a type letter *)
function rel(c: char): integer;
begin
  case c of
    'a': rel := 0; 'i': rel := 1; 'r': rel := 2; 'b': rel := 3;
    's': rel := 4; 'm': rel := 5; 'c': rel := 6
  end
end;

(* lod, ldo, str ...: op for the type letter ch (i: op as it is) *)
procedure typ;
var t: integer;
begin
  t := -1;
  case ch of 'a': t := 0; 'r': t := 1; 's': t := 2; 'b': t := 3; 'c': t := 4
  end;
  if t >= 0 then
    case op of
      0: op := 105 + t; 1: op := 65 + t; 2: op := 70 + t; 3: op := 75 + t;
      6: op := 80 + t; 9: op := 85 + t; 10: op := 90 + t; 26: op := 95 + t;
      57: op := 100 + t
    end
end;

(* ldc's set: its members to ')', kept once among the constants *)
procedure setconst;
var s: settype; a, n: integer; same: boolean;
begin
  s := [];
  lp := 5;
  while lp < ll - 1 do begin n := num; if lp < ll then s := s + [n] end;
  sv.s := s; q := -1; n := 1;
  while (q < 0) and (n <= nsets) do
  begin a := setat[n] - (storetop - kmax); same := true;
    for i := 0 to 5 do if kb[a + i] <> sv.c[i] then same := false;
    if same then q := setat[n];
    n := n + 1
  end;
  if q < 0 then
  begin if nsets = maxsets then fail(6);
    a := konst(6);
    for i := 0 to 5 do kb[a + i] := sv.c[i];
    nsets := nsets + 1; setat[nsets] := kp; q := kp
  end
end;

(* the instruction on the line *)
procedure assemble;
var a, lb, ub: integer;
begin
  op := 0;
  while (op < 62) and ((mns[op*3+1] <> lin[1]) or (mns[op*3+2] <> lin[2])
    or (mns[op*3+3] <> lin[3])) do op := op + 1;
  if op = 62 then fail(5);
  ch := ' '; if ll > 4 then ch := lin[4];
  lp := 5; p := 0; q := 0;
  case op of
    17, 18, 19, 20, 21, 22: begin p := rel(ch); if ch = 'm' then q := num end;
    0, 2: begin typ; p := num; q := num end;
    4: begin p := num; q := num end;
    12, 13: begin p := num; q := labelled end;
    11: p := num;
    14: case ch of 'p': p := 0; 'i': p := 1; 'r': p := 2; 'c': p := 3;
          'b': p := 4; 'a': p := 5 end;
    5, 16, 55: q := num;
    1, 3, 9, 10, 57: begin typ; q := num end;
    23, 24, 25: q := labelled;
    15: begin q := 0;
          while (sps[q*3+1] <> lin[ll-3]) or (sps[q*3+2] <> lin[ll-2])
            or (sps[q*3+3] <> lin[ll-1]) do q := q + 1
        end;
    7: case ch of
         'i': begin p := 1; q := num end;
         'b': begin p := 3; q := num end;
         'n': ;
         'c': begin p := 6; while lin[lp] <> '''' do lp := lp + 1;
                q := ord(lin[lp + 1]) end;
         'r': fail(7);
         '(': begin op := 8; p := 4; setconst end
       end;
    26: begin typ; lb := num; ub := num;
          if op = 95 then q := lb
          else
          begin a := konst(4);
            iv.i := lb; kb[a] := iv.c[0]; kb[a+1] := iv.c[1];
            iv.i := ub; kb[a+2] := iv.c[0]; kb[a+3] := iv.c[1];
            q := kp
          end
        end;
    56: begin a := konst(ll - 6);   (* the characters, less the quotes *)
          for i := 0 to ll - 7 do kb[a + i] := lin[5 + i];
          q := kp
        end;
    6: typ;
    59: p := rel(ch)
  end;
  emit
end;

(* reads the P-code through: 1 for its labels, 2 for its instructions *)
procedure pass(n: integer);
var x, v: integer;
begin
  rlen := 0; rpos := 0; rblk := 0; reof := false;
  pc := begincode; seg := 1;
  repeat
    getline;
    if ll > 0 then
      case lin[0] of
        ' ': if n = 1 then pc := pc + 1 else assemble;
        'l': if n = 1 then
             begin lp := 1; x := num; v := pc;
               if lp < ll then if lin[lp] = '=' then v := num;
               if (x < 0) or (x > maxlabel) then fail(2);
               labv[x] := v
             end;
        'q': begin if seg = 1 then begin count := pc; pc := 0 end;
               seg := seg + 1 end;
        'i': ;
      end
  until reof or (seg = 3);
  if count > 16384 then fail(8)
end;

(* the last instructions, then name.j-: the header and the constants, to a
   block's end *)
procedure finish;
var a: integer;
begin
  if chunk > 0 then write4(chunk, (count - chunk * 1024) * 4);
  if count > 1024 then write4(0, 4096) else write4(0, count * 4);
  fname := oname + '.j-';
  assign(f, fname); rewrite(f);
  write(f, 'P4');
  iv.i := count; write(f, iv.c[0], iv.c[1]);
  iv.i := kp; write(f, iv.c[0], iv.c[1]);
  iv.i := storetop - kp; write(f, iv.c[0], iv.c[1]);
  iv.i := storetop; write(f, iv.c[0], iv.c[1]);
  iv.i := (storetop - kp + 255) div 256 + 1; (* the code's first block *)
  write(f, iv.c[0], iv.c[1]);
  for a := 12 to 255 do write(f, chr(0));
  for a := kp - (storetop - kmax) to kmax - 1 do write(f, kb[a]);
  for a := 1 to (256 - (storetop - kp) mod 256) mod 256 do write(f, chr(0));
  close(f)
end;
