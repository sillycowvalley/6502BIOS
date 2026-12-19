
begin (* main *)
  rewrite(prr);
  load; (* assembles and stores code *)
  writeln(output); (* for testing *)
  pc := 0; sp := 0; mp := 0; np := kbase; ep := 14;
  store[inputadr] := ' '; (* the board: input^ would wait for a line typed *)
  store[prdadr] := prd^;
  interpreting := true;

  while interpreting do
  begin
    (*fetch*)
    op := ord(code[pc].op); p := ord(code[pc].p); q := code[pc].q;
    pc := pc+1;

    (*execute*)
    case op of

          0,105 (*lod*): begin ad := base(p) + q;
                      store[sp] := store[ad]; store[sp+1] := store[ad+1]; sp := sp+2
                     end;
          106,107,108,109: push(base(p) + q, tsize(op));

          1,65 (*ldo*): begin
                      store[sp] := store[q]; store[sp+1] := store[q+1]; sp := sp+2
                     end;
          66,67,68,69: push(q, tsize(op));

          2,70 (*str*): begin ad := base(p) + q; sp := sp-2;
                      store[ad] := store[sp]; store[ad+1] := store[sp+1]
                     end;
          71,72,73,74: pop(base(p) + q, tsize(op));

          3,75 (*sro*): begin sp := sp-2;
                      store[q] := store[sp]; store[q+1] := store[sp+1]
                     end;
          76,77,78,79: pop(q, tsize(op));

          4 (*lda*): begin puti(sp, base(p) + q); sp := sp+2
                     end;

          5 (*lao*): begin puti(sp, q); sp := sp+2
                     end;

          6,80,81,82,83,84 (*sto*): begin n := tsize(op);
                      ad := geti(sp-n-2); pop(ad, n); sp := sp-2
                     end;

          7 (*ldc*): if p=1 then
                      begin puti(sp, q); sp := sp+2
                      end else
                          if (p = 6) or (p = 3) then
                          begin store[sp] := chr(q); sp := sp+1
                          end
                          else (* load nil *)
                          begin puti(sp, nilval); sp := sp+2
                          end;

          8 (*lci*): if p = 2 then push(q, 4) else push(q, 6);

          9,85 (*ind*): begin ad := geti(sp-2) + q;
                      store[sp-2] := store[ad]; store[sp-1] := store[ad+1]
                     end;
          86,87,88,89: begin ad := geti(sp-2) + q; sp := sp-2;
                      push(ad, tsize(op))
                     end;

          10,90,91,92 (*inc*): puti(sp-2, geti(sp-2)+q);
          93 (*incb*): store[sp-1] := chr(1);
          94 (*incc*): store[sp-1] := chr(ord(store[sp-1])+q);

          11 (*mst*): begin (*p=level of calling procedure minus level of called
                              procedure + 1;  set dl and sl, increment sp*)
                       puti(sp+6, base(p));
                       puti(sp+8, mp);
                       puti(sp+10, ep);
                       sp := sp+14
                      end;

          12 (*cup*): begin (*p=bytes of parameters, q=entry point*)
                       mp := sp-(p+14);
                       puti(mp+12, pc);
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
                                 0: sp:= mp;
                                 1,5: sp:= mp+2;
                                 2: sp:= mp+4;
                                 3,4: sp:= mp+1
                            end;
                            pc := geti(mp+12);
                            ep := geti(mp+10);
                            mp:= geti(mp+8);
                      end;

          15 (*csp*): callsp;

          16 (*ixa*): begin
                       i := geti(sp-2);
                       sp := sp-2;
                       puti(sp-2, q*i+geti(sp-2))
                      end;

          17,18,19,20,21,22 (*equ ... les*):
                      begin n := rsize; sp := sp-2*n;
                       if p = 4 then
                       begin getset(sp); s1 := sv.s; getset(sp+6); s2 := sv.s;
                         case op of
                           17: b := s1 = s2;
                           18: b := s1 <> s2;
                           19: b := s1 >= s2;
                           21: b := s1 <= s2;
                           20,22: errori(' set inclusion           ')
                         end
                       end
                       else
                       begin if (p = 0) and (op > 18) then
                           errori(' <,<=,>,>= for address   ');
                         i := order(n);
                         case op of
                           17: b := i = 0;
                           18: b := i <> 0;
                           19: b := i >= 0;
                           20: b := i > 0;
                           21: b := i <= 0;
                           22: b := i < 0
                         end
                       end;
                       putb(sp, b); sp := sp+1
                      end;

          23 (*ujp*): pc := q;

          24 (*fjp*): begin sp := sp-1;
                       if store[sp] = chr(0) then pc := q
                      end;

          25 (*xjp*): begin sp := sp-2;
                       pc := geti(sp) + q
                      end;
