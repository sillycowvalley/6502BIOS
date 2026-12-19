      procedure ldconst; (* ldc: its p and q, a real or a set among the constants *)
      var i, s1: integer; r: real; s: settype;
      begin case ch of  (*get q*)
                           'i': begin  p := 1;  read(prd,q) end;

                           'r': begin  op := 8; p := 2;
                                   read(prd,r);
                                   konst(4); putr(kp, r); q := kp; kp := kp+4
                                end;

                           'n': ; (*p,q = 0*)

                           'b': begin p := 3;  read(prd,q)  end;

                           'c': begin p := 6;
                                  repeat read(prd,ch); until ch <> ' ';
                                  if ch <> '''' then
                                    errorl(' illegal character       ');
                                  read(prd,ch);  q := ord(ch);
                                  read(prd,ch);
                                  if ch <> '''' then
                                    errorl(' illegal character       ');
                                end;
                           '(': begin  op := 8;  p := 4;
                                   s := [ ];  read(prd,ch);
                                   while ch<>')' do
                                   begin read(prd,s1,ch); s := s + [s1]
                                   end;
                                   sv.s := s; i := 1; q := -1;
                                   while i <= nsets do
                                   begin getset(setat[i]);
                                     if sv.s = s then begin q := setat[i]; i := nsets end;
                                     i := i+1
                                   end;
                                   if q = -1 then
                                   begin if nsets = maxsets then
                                       errorl(' set table overflow      ');
                                     konst(6); sv.s := s; putset(kp);
                                     nsets := nsets+1; setat[nsets] := kp;
                                     q := kp; kp := kp+6
                                   end
                                end
                           end (*case*)
                     end;

   begin  p := 0;  q := 0;  op := 0;
      getname;
      instr[duminst] := name;
      while instr[op]<>name do op := op+1;
      if op = duminst then errorl(' illegal instruction     ');

      case op of  (* get parameters p,q *)

          (*equ,neq,geq,grt,leq,les*)
          17,18,19,
          20,21,22: begin case ch of
                              'a': ; (*p = 0*)
                              'i': p := 1;
                              'r': p := 2;
                              'b': p := 3;
                              's': p := 4;
                              'c': p := 6;
                              'm': begin p := 5;
                                     read(prd,q)
                                   end
                          end
                    end;

          (*lod,str*)
          0,2: begin typesymbol; read(prd,p,q)
               end;

          4  (*lda*): read(prd,p,q);

          12 (*cup*): begin read(prd,p); labelsearch end;

          11 (*mst*): read(prd,p);

          14 (*ret*): case ch of
                            'p': p:=0;
                            'i': p:=1;
                            'r': p:=2;
                            'c': p:=3;
                            'b': p:=4;
                            'a': p:=5
                      end;

          (*lao,ixa,mov*)
          5,16,55: read(prd,q);

          (*ldo,sro,ind,inc,dec*)
          1,3,9,10,57: begin typesymbol; read(prd,q)
                       end;

          (*ujp,fjp,xjp*)
          23,24,25: labelsearch;

          13 (*ent*): begin read(prd,p); labelsearch end;

          15 (*csp*): begin for i:=1 to 9 do read(prd,ch); getname;
                           while name<>sptable[q] do  q := q+1
                      end;

          7 (*ldc*): ldconst;

           26 (*chk*): begin typesymbol;
                         read(prd,lb,ub);
                         if op = 95 then q := lb
                         else
                         begin konst(4); puti(kp, lb); puti(kp+2, ub);
                           q := kp; kp := kp+4
                         end
                       end;

           56 (*lca*): begin q := kp; (* the characters to the line's end, less the quote *)
                         while not eoln(prd) do
                         begin read(prd,ch); konst(1);
                           store[kp] := ch; kp := kp+1
                         end;
                         kp := kp-1
                       end;

          6 (*sto*): typesymbol;

          27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,
          48,49,50,51,52,53,54,58, 60:  ;

          59 (*ord*): begin case ch of
                              'i': p := 1;
                              'r': p := 2;
                              'b': p := 3;
                              's': p := 4;
                              'c': p := 6;
                          end
                    end;

          61 (*ujc*): ; (*must have same length as ujp*)

      end; (*case*)

      if (p < 0) or (p > 255) then errorl(' p out of range          ');
      (* store instruction *)
      code[pc].op := chr(op); code[pc].p := chr(p); code[pc].q := q;
      pc := pc+1;
      if pc > pcmax then errorl(' program too long        ');
      readln(prd);
   end; (*assemble*)

begin (*load*)
   init;
   generate;
   pc := 0;
   generate;
end; (*load*)
