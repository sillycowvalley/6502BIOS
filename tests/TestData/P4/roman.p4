l3
 ent 1 l4
 ent 2 l5
 ldci 1
 sroi 18
l6
 ldoi 18
 sroi 20
 ldoi 20
i   10
 ldci 10
 lda 0 15
 csp         wri
 ldcc ' '
 ldci 1
 lda 0 15
 csp         wrc
l7
 ldoi 20
 ldci 1000
 geqi
i   20
 fjp l8
 ldcc 'm'
 ldci 1
 lda 0 15
 csp         wrc
 ldoi 20
 ldci 1000
 sbi
 sroi 20
 ujp l7
l8
i   30
 ldoi 20
 ldci 500
 geqi
 fjp l9
 ldcc 'd'
 ldci 1
 lda 0 15
 csp         wrc
 ldoi 20
 ldci 500
i   40
 sbi
 sroi 20
l9
l10
 ldoi 20
 ldci 100
 geqi
 fjp l11
 ldcc 'c'
 ldci 1
 lda 0 15
 csp         wrc
i   50
 ldoi 20
 ldci 100
 sbi
 sroi 20
 ujp l10
l11
 ldoi 20
 ldci 50
 geqi
 fjp l12
 ldcc 'l'
i   60
 ldci 1
 lda 0 15
 csp         wrc
 ldoi 20
 ldci 50
 sbi
 sroi 20
l12
l13
 ldoi 20
 ldci 10
 geqi
i   70
 fjp l14
 ldcc 'x'
 ldci 1
 lda 0 15
 csp         wrc
 ldoi 20
 ldci 10
 sbi
 sroi 20
 ujp l13
l14
i   80
 ldoi 20
 ldci 5
 geqi
 fjp l15
 ldcc 'v'
 ldci 1
 lda 0 15
 csp         wrc
 ldoi 20
 ldci 5
i   90
 sbi
 sroi 20
l15
l16
 ldoi 20
 ldci 1
 geqi
 fjp l17
 ldcc 'i'
 ldci 1
 lda 0 15
 csp         wrc
i  100
 ldoi 20
 ldci 1
 sbi
 sroi 20
 ujp l16
l17
 lda 0 15
 csp         wln
 ldci 2
 ldoi 18
 mpi
i  110
 sroi 18
 ldoi 18
 ldci 5000
 grti
 fjp l6
 retp
l4=22
l5=32
q
i    0
 mst 0
 cup 0 l3
 stp
q
