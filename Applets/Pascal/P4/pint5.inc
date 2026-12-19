                      end;
           13(*rdc*): case store[sp].va of
                           5: readc(input);
                           6: errori(' read on output file     ');
                           7: readc(prd);
                           8: errori(' read on prr file        ')
                      end;
           14(*sin*): errori(' sin not on this board   '); (*16-bit board: store[sp].vr:= sin(store[sp].vr);*)
           15(*cos*): errori(' cos not on this board   '); (*16-bit board: store[sp].vr:= cos(store[sp].vr);*)
           16(*exp*): errori(' exp not on this board   '); (*16-bit board: store[sp].vr:= exp(store[sp].vr);*)
           17(*log*): errori(' ln not on this board    '); (*16-bit board: store[sp].vr:= ln(store[sp].vr);*)
           18(*sqt*): errori(' sqrt not on this board  '); (*16-bit board: store[sp].vr:= sqrt(store[sp].vr);*)
           19(*atn*): errori(' arctan not on this board'); (*16-bit board: store[sp].vr:= arctan(store[sp].vr);*)
           20(*sav*): begin ad:=store[sp].va;
                         store[ad].va := np;
                         sp:= sp-1
                      end;
      end;(*case q*)
end;(*callsp*)

begin (* main *)
  (* Must comment out the next for self compile *)
  rewrite(prr);
  load; (* assembles and stores code *)
  writeln(output); (* for testing *)
  pc := 0; sp := -1; mp := 0; np := maxstk+1; ep := 5;
  store[inputadr].vc := ' '; (* the board: input^ would wait for a line typed *)
  store[prdadr].vc := prd^;
  interpreting := true;

  while interpreting do
  begin
    (*fetch*)
    with code[pc div 2] do
      if odd(pc) then
      begin op := op2; p := p2; q := q2
      end else
      begin op := op1; p := p1; q := q1
      end;
    pc := pc+1;

    (*execute*)
    case op of

          105,106,107,108,109,
          0 (*lod*): begin  ad := base(p) + q;
                      sp := sp+1;
                      store[sp] := store[ad]
                     end;

          65,66,67,68,69,
          1 (*ldo*): begin
                      sp := sp+1;
                      store[sp] := store[q]
                     end;

          70,71,72,73,74,
          2 (*str*): begin  store[base(p)+q] := store[sp];
                      sp := sp-1
                     end;

          75,76,77,78,79,
          3 (*sro*): begin  store[q] := store[sp];
                      sp := sp-1
                     end;

          4 (*lda*): begin sp := sp+1;
                      store[sp].va := base(p) + q
                     end;

          5 (*lao*): begin sp := sp+1;
                      store[sp].va := q
                     end;

          80,81,82,83,84,
          6 (*sto*): begin
                      store[store[sp-1].va] := store[sp];
                      sp := sp-2;
                     end;

          7 (*ldc*): begin sp := sp+1;
                      if p=1 then
                      begin store[sp].vi := q;
                      end else
                          if p = 6 then store[sp].vc := chr(q)
                          else
                            if p = 3 then store[sp].vb := q = 1
                            else (* load nil *) store[sp].va := maxstr
                     end;

          8 (*lci*): begin sp := sp+1;
                      store[sp] := store[q]
                     end;

          85,86,87,88,89,
          9 (*ind*): begin ad := store[sp].va + q;
                      (* q is a number of storage units *)
                      store[sp] := store[ad]
                     end;

          (* These were broken out according to type *)
          90,91,92,
          10 (*inc*): store[sp].vi := store[sp].vi+q;
          93 (*incb*): store[sp].vb := succ(store[sp].vb);
          94 (*incc*): store[sp].vc := chr(ord(store[sp].vc)+q);

          11 (*mst*): begin (*p=level of calling procedure minus level of called
                              procedure + 1;  set dl and sl, increment sp*)
                       (* then length of this element is
                          max(intsize,realsize,boolsize,charsize,ptrsize *)
                       store[sp+2].vm := base(p);
                       (* the length of this element is ptrsize *)
                       store[sp+3].vm := mp;
                       (* idem *)
                       store[sp+4].vm := ep;
                       (* idem *)
                       sp := sp+5
                      end;

          12 (*cup*): begin (*p=no of locations for parameters, q=entry point*)
                       mp := sp-(p+4);
                       store[mp+4].vm := pc;
                       pc := q
                      end;

          13 (*ent*): if p = 1 then
                        begin sp := mp + q; (*q = length of dataseg*)
                          if sp > np then errori(' store overflow          ');
                        end
                      else
                        begin ep := sp+q;
                          if ep > np then errori(' store overflow          ');
                        end;
                        (*q = max space required on stack*)

          14 (*ret*): begin case p of
                                 0: sp:= mp-1;
                                 1,2,3,4,5: sp:= mp
                            end;
                            pc := store[mp+4].vm;
                            ep := store[mp+3].vm;
                            mp:= store[mp+2].vm;
                      end;

          15 (*csp*): callsp;

          16 (*ixa*): begin
                       i := store[sp].vi;
                       sp := sp-1;
