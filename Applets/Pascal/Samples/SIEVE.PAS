{ SIEVE.PAS - /usr/src/pas/sieve.pas for Turbo Pascal 3.01A, as run
  for Turbo_Pascal_Z80_Reference.md: Ken's listing as it stands, which
  v3 compiles unchanged. CR LF and a closing ^Z, as v3's editor writes
  a file. }
(* Eratosthenes Sieve Prime Number Program in PASCAL *)
{ The BYTE sieve: Jim Gilbreath, "A High-Level Language Benchmark",
  BYTE, September 1981, listing 2, in Bucky Pascal. One change: the
  listing sets the flags with FILLCHAR(FLAGS,SIZEOF(FLAGS),CHR(TRUE)),
  where CHR of a boolean is refused, as v3 refuses it, so a loop sets
  them. Ten iterations, and 1899 primes is correct (Reggie16_Sieve.md
  7.1). }
PROGRAM PRIME;

CONST
  SIZE = 8190;

VAR
  FLAGS : ARRAY [0..SIZE] OF BOOLEAN;
  I,PRIME,K,COUNT,ITER : INTEGER;

BEGIN
WRITELN('10 iterations');
FOR ITER := 1 TO 10 DO BEGIN
        COUNT := 0;
        FOR I := 0 TO SIZE DO
                FLAGS[I] := TRUE;
        FOR I := 0 TO SIZE DO
                IF FLAGS[I] THEN BEGIN
                        PRIME := I+I+3;
                        K := I + PRIME;
                        WHILE K <= SIZE DO BEGIN
                                FLAGS[K] := FALSE;
                                K := K + PRIME
                                END;
                        COUNT := COUNT + 1
                        (* WRITELN(PRIME) *)
                        END;
        END;
WRITELN(count,' primes')
END.
