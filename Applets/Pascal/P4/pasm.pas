{$S+}
(* pasm name: Pascal-P4's P-code (name.p4) into the code file name.bin for
   prun (Applets/Pascal/Docs/P4.md): its pieces name.j- (the header and the
   constants), name.j0 ... (the instructions, 4 KB each), for a store of
   storetop bytes, then joined into name.bin and deleted by the "join -d" it
   chains. The P-code is read a piece at a time (ReadAt), twice: first for its
   labels, then for its instructions *)

program pasm(input, output);

label 1;
const storetop    = 10240;   (* prun's store *)
      maxlabel    = 2047;
      kmax        = 4096;    (* the constants' most bytes *)
      maxsets     =  100;
      begincode   =    3;
      mns : string[186] = 'lodldostrsroldalaostoldc...indincmstcupentretcspixaequneqgeqgrtleqlesujpfjpxjpchkeofadiadrsbisbrsgsfltflotrcngingrsqisqrabiabrnotandiordifintuniinnmododdmpimprdvidvrmovlcadecstpordchrujc';
      sps : string[63] =
        'getputrstrlnnewwlnwrselnwriwrrwrcrdirdrrdcsincosexplogsqtatnsav';

type  settype     = set of 0..47;

var   pname, oname, fname : string;
      rb          : array[0..2047] of char;   (* the P-code read so far *)
      rlen, rpos, rblk : integer;
      reof        : boolean;
      lin         : array[0..255] of char;    (* a line of it *)
      ll, lp      : integer;
      labv        : array[0..maxlabel] of integer;
      kb          : array[0..4095] of char;   (* the constants: the store's
                                                 last kmax bytes *)
      kp          : integer;                  (* the first constant's
                                                 address *)
      setat       : array[1..maxsets] of integer;
      nsets       : integer;
      buf0, bufc  : array[0..4095] of char;   (* the first 1,024 instructions;
                                                 the 1,024 being made *)
      chunk       : integer;
      pc, count, op, p, q, seg, i, j, k : integer;
      ch          : char;
      iv          : record case integer of 0: (i: integer);
                      1: (c: array[0..1] of char) end;
      sv          : record case integer of 0: (s: settype);
                      1: (c: array[0..5] of char) end;
      f           : text;

{$I pasm1.inc}
{$I pasm2.inc}

begin
  if ParamCount < 1 then begin writeln('usage: pasm name'); goto 1 end;
  oname := ParamStr(1);
  pname := oname + '.p4';
  for i := 0 to maxlabel do labv[i] := -1;
  pass(1);
  if seg < 3 then fail(1);
  kp := storetop; nsets := 0; chunk := 0;
  pass(2);
  finish;
  writeln(oname, ': ', count, ' instructions, ', storetop - kp,
    ' bytes of constants');
  fname := '@join -d ' + oname + '.bin -p ' + oname + '.j';
  Chain(fname);
1:
end.
