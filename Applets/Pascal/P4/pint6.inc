                       store[sp].va := q*i+store[sp].va;
                      end;

          17 (*equ*): begin  sp := sp-1;
                       case p of
                         1: store[sp].vb := store[sp].vi = store[sp+1].vi;
                         0: store[sp].vb := store[sp].va = store[sp+1].va;
                         6: store[sp].vb := store[sp].vc = store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr = store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb = store[sp+1].vb;
                         4: store[sp].vb := store[sp].vs = store[sp+1].vs;
                         5: begin  compare;
                               store[sp].vb := b;
                            end;
                       end; (*case p*)
                      end;

          18 (*neq*): begin  sp := sp-1;
                       case p of
                         0: store[sp].vb := store[sp].va <> store[sp+1].va;
                         1: store[sp].vb := store[sp].vi <> store[sp+1].vi;
                         6: store[sp].vb := store[sp].vc <> store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr <> store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb <> store[sp+1].vb;
                         4: store[sp].vb := store[sp].vs <> store[sp+1].vs;
                         5: begin  compare;
                               store[sp].vb := not b;
                            end
                       end; (*case p*)
                      end;

          19 (*geq*): begin  sp := sp-1;
                       case p of
                         0: errori(' <,<=,>,>= for address   ');
                         1: store[sp].vb := store[sp].vi >= store[sp+1].vi;
                         6: store[sp].vb := store[sp].vc >= store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr >= store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb >= store[sp+1].vb;
                         4: store[sp].vb := store[sp].vs >= store[sp+1].vs;
                         5: begin compare;
                              store[sp].vb := b or
                                (store[i1+i].vi >= store[i2+i].vi)
                            end
                       end; (*case p*)
                      end;

          20 (*grt*): begin  sp := sp-1;
                       case p of
                         0: errori(' <,<=,>,>= for address   ');
                         1: store[sp].vb := store[sp].vi > store[sp+1].vi;
                         6: store[sp].vb := store[sp].vc > store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr > store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb > store[sp+1].vb;
                         4: errori(' set inclusion           ');
                         5: begin  compare;
                              store[sp].vb := not b and
                                (store[i1+i].vi > store[i2+i].vi)
                            end
                       end; (*case p*)
                      end;

          21 (*leq*): begin  sp := sp-1;
                       case p of
                         0: errori(' <,<=,>,>= for address   ');
                         1: store[sp].vb := store[sp].vi <= store[sp+1].vi;
                         6: store[sp].vb := store[sp].vc <= store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr <= store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb <= store[sp+1].vb;
                         4: store[sp].vb := store[sp].vs <= store[sp+1].vs;
                         5: begin  compare;
                              store[sp].vb := b or
                                (store[i1+i].vi <= store[i2+i].vi)
                            end;
                       end; (*case p*)
                      end;

          22 (*les*): begin  sp := sp-1;
                       case p of
                         0: errori(' <,<=,>,>= for address   ');
                         1: store[sp].vb := store[sp].vi < store[sp+1].vi;
                         6: store[sp].vb := store[sp].vc < store[sp+1].vc;
                         2: store[sp].vb := store[sp].vr < store[sp+1].vr;
                         3: store[sp].vb := store[sp].vb < store[sp+1].vb;
                         5: begin  compare;
                              store[sp].vb := not b and
                                (store[i1+i].vi < store[i2+i].vi)
                            end
                       end; (*case p*)
                      end;

          23 (*ujp*): pc := q;

          24 (*fjp*): begin  if not store[sp].vb then pc := q;
                       sp := sp-1
                      end;

          25 (*xjp*): begin
                       pc := store[sp].vi + q;
                       sp := sp-1
                      end;

          95 (*chka*): if (store[sp].va < np) or
                          (store[sp].va > (maxstr-q)) then
                         errori(' bad pointer value       ');
          (* expanded these cases per type *)
          96,97,
          26 (*chk*): if (store[sp].vi < store[q-1].vi) or
                         (store[sp].vi > store[q].vi) then
                        errori(' value out of range      ');
          98 (*chkb*): if (store[sp].vb < store[q-1].vb) or
                          (store[sp].vb > store[q].vb) then
                        errori(' value out of range      ');
          99 (*chkc*): if (store[sp].vc < store[q-1].vc) or
