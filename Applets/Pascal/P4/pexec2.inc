           11(*rdi*): case f of
                           inputadr: if usefile then readi(fin) else readi(input);
                           outputadr: errori(' read on output file     ');
                           prdadr: readi(prd);
                           prradr: errori(' read on prr file        ')
                      end;
           12(*rdr*): case f of
                           inputadr: if usefile then readr(fin) else readr(input);
                           outputadr: errori(' read on output file     ');
                           prdadr: readr(prd);
                           prradr: errori(' read on prr file        ')
                      end;
           13(*rdc*): case f of
                           inputadr: if usefile then readc(fin) else readc(input);
                           outputadr: errori(' read on output file     ');
                           prdadr: readc(prd);
                           prradr: errori(' read on prr file        ')
                      end;
           14(*sin*): errori(' sin not on this board   ');
           15(*cos*): errori(' cos not on this board   ');
           16(*exp*): errori(' exp not on this board   ');
           17(*log*): errori(' ln not on this board    ');
           18(*sqt*): errori(' sqrt not on this board  ');
           19(*atn*): errori(' arctan not on this board');
           20(*sav*): begin puti(f, np);
                         sp:= sp-2
                      end;
      end;(*case q*)
end;(*callsp*)

(* push n bytes from ad; pop n bytes to ad *)
procedure push(ad, n: integer);
var k: integer;
begin for k := 0 to n-1 do store[sp+k] := store[ad+k];
      sp := sp+n
end;

procedure pop(ad, n: integer);
var k: integer;
begin sp := sp-n;
      for k := 0 to n-1 do store[ad+k] := store[sp+k]
end;

(* the size of a value of the type a lod, ldo, str ... names, from its op: below 65 an
   integer's; from 65 five a kind, a r s b c *)
function tsize(t: integer): integer;
begin if t < 65 then tsize := 2
      else case (t-65) mod 5 of
             0: tsize := 2;
             1: tsize := 4;
             2: tsize := 6;
             3,4: tsize := 1
           end
end;

(* the relations: the size of their operands (p), then the order of two at sp, sp+n *)
function rsize: integer;
begin case p of
        0,1,5: rsize := 2;
        2: rsize := 4;
        3,6: rsize := 1;
        4: rsize := 6
      end
end;

function order(n: integer): integer;
var c, k, a1, a2: integer;
begin c := 0;
  case p of
    0,1: begin i1 := geti(sp); i2 := geti(sp+2);
           if i1 < i2 then c := -1 else if i1 > i2 then c := 1
         end;
    2: begin r1 := getr(sp); r2 := getr(sp+4);
         if r1 < r2 then c := -1 else if r1 > r2 then c := 1
       end;
    3,6: if store[sp] < store[sp+1] then c := -1
         else if store[sp] > store[sp+1] then c := 1;
    5: begin a1 := geti(sp); a2 := geti(sp+2); k := 0;
         while (c = 0) and (k < q) do
         begin if store[a1+k] < store[a2+k] then c := -1
               else if store[a1+k] > store[a2+k] then c := 1;
               k := k+1
         end
       end
  end;
  order := c
end;
