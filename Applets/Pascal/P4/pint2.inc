                       'l': begin read(prd,x);
                                  if not eoln(prd) then read(prd,ch);
                                  if ch='=' then read(prd,labelvalue)
                                            else labelvalue:= pc;
                                  update(x); readln(prd);
                            end;
                       'q': begin again := false; readln(prd) end;
                       ' ': begin read(prd,ch); assemble end
                  end;
            end
   end; (*generate*)

   (* removed unused variables [sam] *)
   procedure assemble; (*translate symbolic code into machine code and store*)
      (* this label no longer needed *)
      (*label 1;*)   (*goto 1 for instructions without code generation*)
      var name :alfa;  (*b :boolean;*)  r :real;  s :settype;
          (*c1 :char;*)  i,s1,lb,ub :integer;

      procedure lookup(x: labelrg); (* search in label table*)
      begin case labeltab[x].st of
                entered: begin q := labeltab[x].val;
                           labeltab[x].val := pc
                         end;
                defined: q:= labeltab[x].val
            end(*case label..*)
      end;(*lookup*)

      procedure labelsearch;
         var x: labelrg;
      begin while (ch<>'l') and not eoln(prd) do read(prd,ch);
            read(prd,x); lookup(x)
      end;(*labelsearch*)

      procedure getname;
      begin  word[1] := ch;
         read(prd,word[2],word[3]);
         if not eoln(prd) then read(prd,ch) (*next character*);
         name := word (*pack(word,1,name)*)
      end; (*getname*)

      procedure typesymbol;
        var i: integer;
      begin
        if ch <> 'i' then
          begin
            case ch of
              'a': i := 0;
              'r': i := 1;
              's': i := 2;
              'b': i := 3;
              'c': i := 4;
            end;
            op := cop[op]+i;
          end;
      end (*typesymbol*) ;

   begin  p := 0;  q := 0;  op := 0;
      getname;
      instr[duminst] := name;
      while instr[op]<>name do op := op+1;
      if op = duminst then errorl(' illegal instruction     ');

(*;writeln('assemble: op: ', name:0, ' fc: ', ch, ' (', op:1, ')');*)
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

          7 (*ldc*): begin case ch of  (*get q*)
                           'i': begin  p := 1;  read(prd,i);
                                   if abs(i)>=largeint then
                                   begin  op := 8;
                                      store[icp].vi := i;  q := maxstk;
                                      repeat  q := q+1  until store[q].vi=i;
                                      if q=icp then
                                      begin  icp := icp+1;
                                        if icp=overi then
                                          errorl(' integer table overflow  ');
                                      end
                                   end  else q := i
                                end;

                           'r': begin  op := 8; p := 2;
                                   read(prd,r);
                                   store[rcp].vr := r;  q := overi;
                                   repeat  q := q+1  until store[q].vr=r;
                                   if q=rcp then
                                   begin  rcp := rcp+1;
                                     if rcp = overr then
                                       errorl(' real table overflow     ');
                                   end
                                end;

                           'n': ; (*p,q = 0*)

                           'b': begin p := 3;  read(prd,q)  end;

                           'c': begin p := 6;
                                  repeat read(prd,ch); until ch <> ' ';
                                  if ch <> '''' then
                                    errorl(' illegal character       ');
                                  read(prd,ch);  q := ord(ch);
