10 REM The primes to N by the sieve: ?I is 1 while I may be prime
20 N=50
30 FOR I=0 TO N: ?I=1: NEXT I
40 C=0
50 FOR I=2 TO N
60 IF ?I=0 GOTO 100
70 C=C+1: PRINT I;
80 PRINT " ";: J=I+I
90 IF J<=N THEN DO: ?J=0: J=J+I: UNTIL J>N
100 NEXT I
110 PRINT
120 PRINT "PRIMES ",C
