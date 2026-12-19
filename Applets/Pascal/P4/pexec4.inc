          95 (*chka*): begin i := geti(sp-2);
                         if (i < np) or (i > (nilval-q)) then
                           errori(' bad pointer value       ')
                       end;
          96,97,
          26 (*chk*): begin i := geti(sp-2);
                        if (i < geti(q)) or (i > geti(q+2)) then
                          errori(' value out of range      ')
                      end;
          98,99 (*chkb, chkc*): begin i := ord(store[sp-1]);
                        if (i < geti(q)) or (i > geti(q+2)) then
                          errori(' value out of range      ')
                      end;

          27 (*eof*): begin sp := sp-2;
                       if geti(sp) = inputadr then
                       begin if usefile then putb(sp, eof(fin)) else putb(sp, eof(input)) end
                       else errori(' code in error           ');
                       sp := sp+1
                      end;

          28 (*adi*): begin sp := sp-2; puti(sp-2, geti(sp-2) + geti(sp)) end;
          29 (*adr*): begin sp := sp-4; putr(sp-4, getr(sp-4) + getr(sp)) end;
          30 (*sbi*): begin sp := sp-2; puti(sp-2, geti(sp-2) - geti(sp)) end;
          31 (*sbr*): begin sp := sp-4; putr(sp-4, getr(sp-4) - getr(sp)) end;

          32 (*sgs*): begin i := geti(sp-2); sp := sp-2;
                       if (i < 0) or (i > 47) then errori(' set element out of range');
                       sv.s := [i]; putset(sp); sp := sp+6
                      end;

          33 (*flt*): begin r1 := geti(sp-2); sp := sp-2; putr(sp, r1); sp := sp+4 end;

          34 (*flo*): begin r1 := getr(sp-4); r2 := geti(sp-6);
                       putr(sp-6, r2); putr(sp-2, r1); sp := sp+2
                      end;

          35 (*trc*): begin r1 := getr(sp-4); sp := sp-4; puti(sp, trunc(r1)); sp := sp+2 end;

          36 (*ngi*): puti(sp-2, -geti(sp-2));
          37 (*ngr*): putr(sp-4, -getr(sp-4));
          38 (*sqi*): puti(sp-2, sqr(geti(sp-2)));
          39 (*sqr*): putr(sp-4, sqr(getr(sp-4)));
          40 (*abi*): puti(sp-2, abs(geti(sp-2)));
          41 (*abr*): putr(sp-4, abs(getr(sp-4)));

          42 (*not*): store[sp-1] := chr(1 - ord(store[sp-1]));

          43 (*and*): begin sp := sp-1;
                       if store[sp] = chr(0) then store[sp-1] := chr(0)
                      end;

          44 (*ior*): begin sp := sp-1;
                       if store[sp] <> chr(0) then store[sp-1] := chr(1)
                      end;

          45,46,47 (*dif, int, uni*):
                      begin sp := sp-6; getset(sp); s2 := sv.s; getset(sp-6);
                       case op of
                         45: sv.s := sv.s - s2;
                         46: sv.s := sv.s * s2;
                         47: sv.s := sv.s + s2
                       end;
                       putset(sp-6)
                      end;

          48 (*inn*): begin getset(sp-6); i := geti(sp-8); sp := sp-8;
                       if (i >= 0) and (i <= 47) then putb(sp, i in sv.s)
                       else putb(sp, false);
                       sp := sp+1
                      end;

          49 (*mod*): begin sp := sp-2; puti(sp-2, geti(sp-2) mod geti(sp)) end;

          50 (*odd*): begin sp := sp-2; putb(sp, odd(geti(sp))); sp := sp+1 end;

          51 (*mpi*): begin sp := sp-2; puti(sp-2, geti(sp-2) * geti(sp)) end;
          52 (*mpr*): begin sp := sp-4; putr(sp-4, getr(sp-4) * getr(sp)) end;
          53 (*dvi*): begin sp := sp-2; puti(sp-2, geti(sp-2) div geti(sp)) end;
          54 (*dvr*): begin sp := sp-4; putr(sp-4, getr(sp-4) / getr(sp)) end;

          55 (*mov*): begin i1 := geti(sp-4); i2 := geti(sp-2); sp := sp-4;
                       for i := 0 to q-1 do store[i1+i] := store[i2+i]
                       (* q is a number of bytes *)
                      end;

          56 (*lca*): begin puti(sp, q); sp := sp+2 end;

          100,101,102,
          57 (*dec*): puti(sp-2, geti(sp-2)-q);
          103 (*decb*): store[sp-1] := chr(0);
          104 (*decc*): store[sp-1] := chr(ord(store[sp-1])-q);

          58 (*stp*): interpreting := false;

          59 (*ord*): if (p = 3) or (p = 6) then
                      begin puti(sp-1, ord(store[sp-1])); sp := sp+1
                      end;

          60 (*chr*): begin i := geti(sp-2); sp := sp-2;
                       store[sp] := chr(i); sp := sp+1
                      end;

          61 (*ujc*): errori(' case - error            ');
    end
