                else j:= k;
         for i := 0 to j-1 do write(f,store[ad+i].vc);
         sp:= sp-4
   end;(*writestr*)

   procedure getfile(var f: text);
      var ad: address;
   begin ad:=store[sp].va;
         get(f); store[ad].vc := f^;
         sp:=sp-1
   end;(*getfile*)

   procedure putfile(var f: text);
      var ad: address;
   begin ad:= store[sp].va;
         f^:= store[ad].vc; put(f);
         sp:= sp-1;
   end;(*putfile*)

begin (*callsp*)
      case q of
           0 (*get*): case store[sp].va of
                           5: getfile(input);
                           6: errori(' get on output file      ');
                           7: getfile(prd);
                           8: errori(' get on prr file         ')
                      end;
           1 (*put*): case store[sp].va of
                           5: errori(' put on read file        ');
                           6: putfile(output);
                           7: errori(' put on prd file         ');
                           8: putfile(prr)
                      end;
           2 (*rst*): begin
                        (*for testphase*)
                        np := store[sp].va; sp := sp-1
                      end;
           3 (*rln*): begin case store[sp].va of
                                 5: begin readln(input);
                                      store[inputadr].vc := input^
                                    end;
                                 6: errori(' readln on output file   ');
                                 7: begin readln(input);
                                      store[inputadr].vc := input^
                                    end;
                                 8: errori(' readln on prr file      ')
                            end;
                            sp:= sp-1
                      end;
           4 (*new*): begin ad:= np-store[sp].va;
                      (*top of stack gives the length in units of storage *)
                            if ad <= ep then
                              errori(' store overflow          ');
                            np:= ad; ad:= store[sp-1].va;
                            store[ad].va := np;
                            sp:=sp-2
                      end;
           5 (*wln*): begin case store[sp].va of
                                 5: errori(' writeln on input file   ');
                                 6: writeln(output);
                                 7: errori(' writeln on prd file     ');
                                 8: writeln(prr)
                            end;
                            sp:= sp-1
                      end;
           6 (*wrs*): case store[sp].va of
                           5: errori(' write on input file     ');
                           6: writestr(output);
                           7: errori(' write on prd file       ');
                           8: writestr(prr)
                      end;
           7 (*eln*): begin case store[sp].va of
                                 5: line:= eoln(input);
                                 6: errori(' eoln output file        ');
                                 7: line:=eoln(prd);
                                 8: errori(' eoln on prr file        ')
                            end;
                            store[sp].vb := line
                      end;
           8 (*wri*): begin case store[sp].va of
                                 5: errori(' write on input file     ');
                                 6: write(output,
                                      store[sp-2].vi: store[sp-1].vi);
                                 7: errori(' write on prd file       ');
                                 8: write(prr,
                                      store[sp-2].vi: store[sp-1].vi)
                            end;
                            sp:=sp-3
                      end;
           9 (*wrr*): begin case store[sp].va of
                                 5: errori(' write on input file     ');
                                 6: write(output,
                                      store[sp-2].vr: store[sp-1].vi);
                                 7: errori(' write on prd file       ');
                                 8: errori(' write real on prr file  ') (*16-bit board: write(prr,
                                      store[sp-2].vr: store[sp-1].vi)*)
                            end;
                            sp:=sp-3
                      end;
           10(*wrc*): begin case store[sp].va of
                                 5: errori(' write on input file     ');
                                 6: write(output,store[sp-2].vc:
                                      store[sp-1].vi);
                                 7: errori(' write on prd file       ');
                                 8: write(prr,chr(store[sp-2].vi):
                                      store[sp-1].vi);
                            end;
                            sp:=sp-3
                      end;
           11(*rdi*): case store[sp].va of
                           5: readi(input);
                           6: errori(' read on output file     ');
                           7: readi(prd);
                           8: errori(' read on prr file        ')
                      end;
           12(*rdr*): case store[sp].va of
                           5: readr(input);
                           6: errori(' read on output file     ');
                           7: readr(prd);
                           8: errori(' read on prr file        ')
