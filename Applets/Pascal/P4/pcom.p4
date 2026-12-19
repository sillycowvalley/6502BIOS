l3
 ent 1 l4
 ent 2 l5
 loda 0 14
 loda 0 14
 inda 0
 stoa
 retp
l4=16
l5=26
l6
i   10
 ent 1 l7
 ent 2 l8
 loda 0 14
 stra 0 14
 retp
l7=16
l8=20
l9
 ent 1 l10
 ent 2 l11
 ldoi 301
 ldci 0
 grti
i   20
 fjp l12
 ldoi 45
 ldci 6
 lda 1 15
 csp         wri
 lca' ****  '
 ldci 9
 ldci 7
 lda 1 15
 csp         wrs
i   30
 ldci 0
 stri 0 24
 ldci 1
 stri 0 22
 ldci 1
 stri 0 14
 ldoi 301
 stri 0 26
l13
 lodi 0 14
 lodi 0 26
i   40
 leqi
 fjp l14
 lao 303
 lodi 0 14
 deci 1
 ixa 4
 stra 0 28
 loda 0 28
 indi 0
 stri 0 20
i   50
 loda 0 28
 indi 2
 stri 0 18
 lodi 0 20
 lodi 0 24
 equi
 fjp l15
 ldcc ','
 ldci 1
 lda 1 15
i   60
 csp         wrc
 ujp l16
l15
l17
 lodi 0 22
 lodi 0 20
 lesi
 fjp l18
 ldcc ' '
 ldci 1
 lda 1 15
 csp         wrc
i   70
 lodi 0 22
 ldci 1
 adi
 stri 0 22
 ujp l17
l18
 ldcc '^'
 ldci 1
 lda 1 15
 csp         wrc
 lodi 0 20
i   80
 stri 0 24
l16
 lodi 0 18
 ldci 10
 lesi
 fjp l19
 ldci 1
 stri 0 16
 ujp l20
l19
 lodi 0 18
 ldci 100
i   90
 lesi
 fjp l21
 ldci 2
 stri 0 16
 ujp l22
l21
 ldci 3
 stri 0 16
l22
l20
 lodi 0 18
 lodi 0 16
 lda 1 15
i  100
 csp         wri
 lodi 0 22
 lodi 0 16
 adi
 ldci 1
 adi
 stri 0 22
 lodi 0 14
 inci 1
 stri 0 14
i  110
 ujp l13
l14
 lda 1 15
 csp         wln
 ldci 0
 sroi 301
l12
 ldoi 45
 ldci 1
 adi
 sroi 45
 ldob 49
i  120
 lao 14
 eof
 not
 and
 fjp l23
 ldoi 45
 ldci 6
 lda 1 15
 csp         wri
 lca'  '
i  130
 ldci 2
 ldci 2
 lda 1 15
 csp         wrs
 ldob 51
 fjp l24
 ldoi 43
 ldci 7
 lda 1 15
 csp         wri
i  140
 ujp l25
l24
 ldoi 41
 ldci 7
 lda 1 15
 csp         wri
l25
 ldcc ' '
 ldci 1
 lda 1 15
 csp         wrc
l23
 ldci 0
i  150
 sroi 39
 retp
l10=30
l11=38
l26
 ent 1 l27
 ent 2 l28
 ldoi 301
 ldci 9
 geqi
 fjp l29
 lao 303
 ldci 10
i  160
 deci 1
 ixa 4
 inca 2
 ldci 255
 stoi
 ldci 10
 sroi 301
 ujp l30
l29
 ldoi 301
 ldci 1
i  170
 adi
 sroi 301
 lao 303
 ldoi 301
 deci 1
 ixa 4
 inca 2
 lodi 0 14
 stoi
l30
 lao 303
i  180
 ldoi 301
 deci 1
 ixa 4
 ldoi 39
 stoi
 retp
l27=16
l28=26
l34
 ent 1 l35
 ent 2 l36
 ldob 38
 fjp l37
i  190
 ldob 49
 fjp l38
 lda 2 15
 csp         wln
l38
 mst 2
 cup 0 l9
l37
 lao 14
 eof
 not
 fjp l39
i  200
 lao 14
 csp         eln
 srob 38
 lao 37
 lda 2 14
 csp         rdc
 ldob 49
 fjp l40
 ldoc 37
 ldci 1
i  210
 lda 2 15
 csp         wrc
l40
 ldoi 39
 ldci 1
 adi
 sroi 39
 ujp l41
l39
 lca'   *** eof '
 ldci 11
 ldci 11
i  220
 lda 2 15
 csp         wrs
 lca'encountered'
 ldci 11
 ldci 11
 lda 2 15
 csp         wrs
 lda 2 15
 csp         wln
 ldcb 0
i  230
 strb 1 148
l41
 retp
l35=14
l36=38
l42
 ent 1 l43
 ent 2 l44
l45
 mst 1
 cup 0 l34
 ldoc 37
 ldcc '*'
 neqc
 fjp l46
i  240
 ldoc 37
 ldcc 't'
 equc
 fjp l47
 mst 1
 cup 0 l34
 ldoc 37
 ldcc '+'
 equc
 srob 47
i  250
 ujp l48
l47
 ldoc 37
 ldcc 'l'
 equc
 fjp l49
 mst 1
 cup 0 l34
 ldoc 37
 ldcc '+'
 equc
i  260
 srob 49
 ldob 49
 not
 fjp l50
 lda 2 15
 csp         wln
l50
 ujp l51
l49
 ldoc 37
 ldcc 'd'
 equc
i  270
 fjp l52
 mst 1
 cup 0 l34
 ldoc 37
 ldcc '+'
 equc
 srob 52
 ujp l53
l52
 ldoc 37
 ldcc 'c'
i  280
 equc
 fjp l54
 mst 1
 cup 0 l34
 ldoc 37
 ldcc '+'
 equc
 srob 48
l54
l53
l51
l48
 mst 1
 cup 0 l34
l46
i  290
 ldoc 37
 ldcc ','
 neqc
 fjp l45
 retp
l43=14
l44=26
l31
 ent 1 l55
 ent 2 l56
l32
l57
l58
 ldoc 37
 ldcc ' '
 equc
i  300
 ldoc 37
 ldcc ' '
 equc
 ior
 ldob 38
 not
 and
 fjp l59
 mst 0
 cup 0 l34
i  310
 ujp l58
l59
 ldob 38
 strb 0 148
 lodb 0 148
 fjp l60
 mst 0
 cup 0 l34
l60
 lodb 0 148
 not
 fjp l57
i  320
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 3
 equi
 fjp l61
 ldci 47
 sroi 18
i  330
 ldci 15
 sroi 20
 mst 1
 ldci 399
 cup 2 l26
 mst 0
 cup 0 l34
 ujp l62
l61
 lao 401
 ldoc 37
i  340
 ordc
 ixa 2
 indi 0
 ordi
 ujp l63
l65
 ldci 0
 stri 0 14
l66
 lodi 0 14
 ldci 8
 lesi
i  350
 fjp l67
 lodi 0 14
 ldci 1
 adi
 stri 0 14
 lao 27
 lodi 0 14
 deci 1
 ixa 1
 ldoc 37
i  360
 stoc
l67
 mst 0
 cup 0 l34
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ordi
 ldc( 2 3 4 5 6 7 8 9 10)
i  370
 inn
 fjp l66
 lodi 0 14
 ldoi 35
 geqi
 fjp l68
 lodi 0 14
 sroi 35
 ujp l69
l68
l70
 lao 27
i  380
 ldoi 35
 deci 1
 ixa 1
 ldcc ' '
 stoc
 ldoi 35
 ldci 1
 sbi
 sroi 35
 ldoi 35
i  390
 lodi 0 14
 equi
 fjp l70
l69
 lao 1193
 lodi 0 14
 deci 1
 ixa 2
 indi 0
 stri 0 16
 lao 1193
i  400
 lodi 0 14
 ldci 1
 adi
 deci 1
 ixa 2
 indi 0
 ldci 1
 sbi
 stri 0 149
l71
 lodi 0 16
i  410
 lodi 0 149
 leqi
 fjp l72
 lao 913
 lodi 0 16
 deci 1
 ixa 8
 lao 27
 equm 8
 fjp l73
i  420
 lao 1211
 lodi 0 16
 deci 1
 ixa 2
 indi 0
 sroi 18
 lao 1793
 lodi 0 16
 deci 1
 ixa 2
i  430
 indi 0
 sroi 20
 ujp l33
l73
 lodi 0 16
 inci 1
 stri 0 16
 ujp l71
l72
 ldci 0
 sroi 18
 ldci 15
i  440
 sroi 20
l33
 ujp l64
l74
 ldci 15
 sroi 20
 ldci 0
 stri 0 16
l75
 lodi 0 16
 ldci 1
 adi
 stri 0 16
i  450
 lodi 0 16
 ldoi 3671
 leqi
 fjp l76
 lda 0 18
 lodi 0 16
 deci 1
 ixa 1
 ldoc 37
 stoc
l76
i  460
 mst 0
 cup 0 l34
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 1
 neqi
 fjp l75
i  470
 ldoc 37
 ldcc '.'
 equc
 ldoc 14
 ldcc '.'
 neqc
 and
 ldoc 37
 ldcc 'e'
 equc
i  480
 ior
 fjp l77
 lodi 0 16
 stri 0 14
 ldoc 37
 ldcc '.'
 equc
 fjp l78
 lodi 0 14
 ldci 1
i  490
 adi
 stri 0 14
 lodi 0 14
 ldoi 3671
 leqi
 fjp l79
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
i  500
 ldoc 37
 stoc
l79
 mst 0
 cup 0 l34
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 1
i  510
 neqi
 fjp l80
 mst 1
 ldci 201
 cup 2 l26
 ujp l81
l80
l82
 lodi 0 14
 ldci 1
 adi
 stri 0 14
i  520
 lodi 0 14
 ldoi 3671
 leqi
 fjp l83
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
 ldoc 37
 stoc
l83
i  530
 mst 0
 cup 0 l34
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 1
 neqi
 fjp l82
l81
l78
i  540
 ldoc 37
 ldcc 'e'
 equc
 fjp l84
 lodi 0 14
 ldci 1
 adi
 stri 0 14
 lodi 0 14
 ldoi 3671
i  550
 leqi
 fjp l85
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
 ldoc 37
 stoc
l85
 mst 0
 cup 0 l34
i  560
 ldoc 37
 ldcc '+'
 equc
 ldoc 37
 ldcc '-'
 equc
 ior
 fjp l86
 lodi 0 14
 ldci 1
i  570
 adi
 stri 0 14
 lodi 0 14
 ldoi 3671
 leqi
 fjp l87
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
i  580
 ldoc 37
 stoc
l87
 mst 0
 cup 0 l34
l86
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 1
i  590
 neqi
 fjp l88
 mst 1
 ldci 201
 cup 2 l26
 ujp l89
l88
l90
 lodi 0 14
 ldci 1
 adi
 stri 0 14
i  600
 lodi 0 14
 ldoi 3671
 leqi
 fjp l91
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
 ldoc 37
 stoc
l91
i  610
 mst 0
 cup 0 l34
 lao 401
 ldoc 37
 ordc
 ixa 2
 indi 0
 ldci 1
 neqi
 fjp l90
l89
l84
i  620
 lda 0 146
 ldci 66
 csp         new
 ldci 2
 sroi 18
 loda 0 146
 ldci 0
 stoi
 loda 0 146
 stra 0 149
i  630
 ldci 1
 stri 0 16
 ldci 64
 stri 0 151
l92
 lodi 0 16
 lodi 0 151
 leqi
 fjp l93
 loda 0 149
 inca 2
i  640
 lodi 0 16
 deci 1
 ixa 1
 ldcc ' '
 stoc
 lodi 0 16
 inci 1
 stri 0 16
 ujp l92
l93
 lodi 0 14
i  650
 ldoi 3671
 leqi
 fjp l94
 ldci 2
 stri 0 16
 lodi 0 14
 ldci 1
 adi
 stri 0 151
l95
 lodi 0 16
i  660
 lodi 0 151
 leqi
 fjp l96
 loda 0 149
 inca 2
 lodi 0 16
 deci 1
 ixa 1
 lda 0 18
 lodi 0 16
i  670
 ldci 1
 sbi
 deci 1
 ixa 1
 indc 0
 stoc
 lodi 0 16
 inci 1
 stri 0 16
 ujp l95
l96
i  680
 ujp l97
l94
 mst 1
 ldci 203
 cup 2 l26
 loda 0 149
 inca 2
 ldci 2
 deci 1
 ixa 1
 ldcc '0'
i  690
 stoc
 loda 0 149
 inca 2
 ldci 3
 deci 1
 ixa 1
 ldcc '.'
 stoc
 loda 0 149
 inca 2
i  700
 ldci 4
 deci 1
 ixa 1
 ldcc '0'
 stoc
l97
 loda 0 146
 sroa 23
 ujp l98
l77
 lodi 0 16
 ldoi 3671
i  710
 grti
 fjp l99
 mst 1
 ldci 203
 cup 2 l26
 ldci 0
 sroi 23
 ujp l100
l99
 ldci 0
 sroi 23
i  720
 ldci 1
 stri 0 14
 lodi 0 16
 stri 0 149
l101
 lodi 0 14
 lodi 0 149
 leqi
 fjp l102
 ldoi 23
 ldoi 3673
i  730
 leqi
 fjp l103
 ldoi 23
 ldci 10
 mpi
 lao 3159
 lda 0 18
 lodi 0 14
 deci 1
 ixa 1
i  740
 indc 0
 ordc
 ixa 2
 indi 0
 adi
 sroi 23
 ujp l104
l103
 mst 1
 ldci 203
 cup 2 l26
i  750
 ldci 0
 sroi 23
l104
 lodi 0 14
 inci 1
 stri 0 14
 ujp l101
l102
 ldci 1
 sroi 18
l100
l98
 ujp l64
l105
 ldci 0
i  760
 sroi 25
 ldci 3
 sroi 18
 ldci 15
 sroi 20
l106
l107
 mst 0
 cup 0 l34
 ldoi 25
 ldci 1
 adi
i  770
 sroi 25
 ldoi 25
 ldci 64
 leqi
 fjp l108
 lda 0 82
 ldoi 25
 deci 1
 ixa 1
 ldoc 37
i  780
 stoc
l108
 ldob 38
 ldoc 37
 ldcc '''
 equc
 ior
 fjp l107
 ldob 38
 fjp l109
 mst 1
i  790
 ldci 202
 cup 2 l26
 ujp l110
l109
 mst 0
 cup 0 l34
l110
 ldoc 37
 ldcc '''
 neqc
 fjp l106
 ldoi 25
i  800
 ldci 1
 sbi
 sroi 25
 ldoi 25
 ldci 0
 equi
 fjp l111
 mst 1
 ldci 205
 cup 2 l26
i  810
 ujp l112
l111
 ldoi 25
 ldci 1
 equi
 fjp l113
 lda 0 82
 ldci 1
 deci 1
 ixa 1
 indc 0
i  820
 ordc
 sroi 23
 ujp l114
l113
 lda 0 146
 ldci 68
 csp         new
 loda 0 146
 ldci 2
 stoi
 ldoi 25
i  830
 ldci 64
 grti
 fjp l115
 mst 1
 ldci 399
 cup 2 l26
 ldci 64
 sroi 25
l115
 loda 0 146
 stra 0 149
i  840
 loda 0 149
 inca 2
 ldoi 25
 stoi
 ldci 1
 stri 0 16
 ldoi 25
 stri 0 151
l116
 lodi 0 16
 lodi 0 151
i  850
 leqi
 fjp l117
 loda 0 149
 inca 4
 lodi 0 16
 deci 1
 ixa 1
 lda 0 82
 lodi 0 16
 deci 1
i  860
 ixa 1
 indc 0
 stoc
 lodi 0 16
 inci 1
 stri 0 16
 ujp l116
l117
 loda 0 146
 sroa 23
l114
l112
 ujp l64
l118
i  870
 ldci 15
 sroi 20
 mst 0
 cup 0 l34
 ldoc 37
 ldcc '='
 equc
 fjp l119
 ldci 17
 sroi 18
i  880
 mst 0
 cup 0 l34
 ujp l120
l119
 ldci 16
 sroi 18
l120
 ujp l64
l121
 ldci 15
 sroi 20
 mst 0
 cup 0 l34
i  890
 ldoc 37
 ldcc '.'
 equc
 fjp l122
 ldci 16
 sroi 18
 mst 0
 cup 0 l34
 ujp l123
l122
 ldci 14
i  900
 sroi 18
l123
 ujp l64
l124
 mst 0
 cup 0 l34
 ldci 7
 sroi 18
 ldoc 37
 ldcc '='
 equc
 fjp l125
i  910
 ldci 9
 sroi 20
 mst 0
 cup 0 l34
 ujp l126
l125
 ldoc 37
 ldcc '>'
 equc
 fjp l127
 ldci 12
i  920
 sroi 20
 mst 0
 cup 0 l34
 ujp l128
l127
 ldci 8
 sroi 20
l128
l126
 ujp l64
l129
 mst 0
 cup 0 l34
 ldci 7
i  930
 sroi 18
 ldoc 37
 ldcc '='
 equc
 fjp l130
 ldci 10
 sroi 20
 mst 0
 cup 0 l34
 ujp l131
l130
i  940
 ldci 11
 sroi 20
l131
 ujp l64
l132
 mst 0
 cup 0 l34
 ldoc 37
 ldcc '*'
 equc
 fjp l133
 mst 0
i  950
 cup 0 l34
 ldoc 37
 ldcc '$'
 equc
 fjp l134
 mst 0
 cup 0 l42
l134
l135
l136
 ldoc 37
 ldcc '*'
 neqc
i  960
 lao 14
 eof
 not
 and
 fjp l137
 mst 0
 cup 0 l34
 ujp l136
l137
 mst 0
 cup 0 l34
i  970
 ldoc 37
 ldcc ')'
 equc
 lao 14
 eof
 ior
 fjp l135
 mst 0
 cup 0 l34
 ujp l32
l133
i  980
 ldci 8
 sroi 18
 ldci 15
 sroi 20
 ujp l64
l138
 lao 1281
 ldoc 37
 ordc
 ixa 2
 indi 0
i  990
 sroi 18
 lao 1863
 ldoc 37
 ordc
 ixa 2
 indi 0
 sroi 20
 mst 0
 cup 0 l34
 ujp l64
l139
i 1000
 ldci 47
 sroi 18
 ujp l64
l63
 chki 0 10
 ldci 0
 sbi
 xjp l140
l140
 ujp l65
 ujp l74
 ujp l138
i 1010
 ujc
 ujp l105
 ujp l118
 ujp l121
 ujp l124
 ujp l129
 ujp l132
 ujp l139
l64
l62
 retp
l55=153
l56=92
l141
 ent 1 l142
i 1020
 ent 2 l143
 lda 0 16
 loda 0 14
 mov 8
 lao 91
 ldoi 87
 ixa 10
 inda 0
 stra 0 26
 loda 0 26
i 1030
 ldcn
 equa
 fjp l144
 lao 91
 ldoi 87
 ixa 10
 loda 0 14
 stoa
 ujp l145
l144
l146
 loda 0 26
i 1040
 stra 0 24
 loda 0 26
 lda 0 16
 equm 8
 fjp l147
 mst 1
 ldci 101
 cup 2 l26
 loda 0 26
 inda 8
i 1050
 stra 0 26
 ldcb 0
 strb 0 28
 ujp l148
l147
 loda 0 26
 lda 0 16
 lesm 8
 fjp l149
 loda 0 26
 inda 8
i 1060
 stra 0 26
 ldcb 0
 strb 0 28
 ujp l150
l149
 loda 0 26
 inda 10
 stra 0 26
 ldcb 1
 strb 0 28
l150
l148
 loda 0 26
i 1070
 ldcn
 equa
 fjp l146
 lodb 0 28
 fjp l151
 loda 0 24
 inca 10
 loda 0 14
 stoa
 ujp l152
l151
i 1080
 loda 0 24
 inca 8
 loda 0 14
 stoa
l152
l145
 loda 0 14
 inca 10
 ldcn
 stoa
 loda 0 14
 inca 8
i 1090
 ldcn
 stoa
 retp
l142=29
l143=32
l153
 ent 1 l155
 ent 2 l156
l157
 loda 0 14
 ldcn
 neqa
 fjp l158
 loda 0 14
i 1100
 lao 27
 equm 8
 fjp l159
 ujp l154
 ujp l160
l159
 loda 0 14
 lao 27
 lesm 8
 fjp l161
 loda 0 14
i 1110
 inda 8
 stra 0 14
 ujp l162
l161
 loda 0 14
 inda 10
 stra 0 14
l162
l160
 ujp l157
l158
l154
 loda 0 16
 loda 0 14
 stoa
i 1120
 retp
l155=18
l156=26
l163
 ent 1 l165
 ent 2 l166
 ldoi 87
 stri 0 24
 ldci 0
 stri 0 26
l167
 lodi 0 24
 lodi 0 26
 geqi
i 1130
 fjp l168
 lao 91
 lodi 0 24
 ixa 10
 inda 0
 stra 0 22
l169
 loda 0 22
 ldcn
 neqa
 fjp l170
i 1140
 loda 0 22
 lao 27
 equm 8
 fjp l171
 loda 0 22
 indi 16
 ordi
 lods 0 14
 inn
 fjp l172
i 1150
 lodi 0 24
 sroi 89
 ujp l164
 ujp l173
l172
 ldob 50
 fjp l174
 mst 1
 ldci 103
 cup 2 l26
l174
 loda 0 22
i 1160
 inda 8
 stra 0 22
l173
 ujp l175
l171
 loda 0 22
 lao 27
 lesm 8
 fjp l176
 loda 0 22
 inda 8
 stra 0 22
i 1170
 ujp l177
l176
 loda 0 22
 inda 10
 stra 0 22
l177
l175
 ujp l169
l170
 lodi 0 24
 deci 1
 stri 0 24
 ujp l167
l168
 ldci 0
i 1180
 sroi 89
 ldob 50
 fjp l178
 mst 1
 ldci 104
 cup 2 l26
 ldci 0
 ordi
 lods 0 14
 inn
i 1190
 fjp l179
 ldoa 79
 stra 0 22
 ujp l180
l179
 ldci 2
 ordi
 lods 0 14
 inn
 fjp l181
 ldoa 75
i 1200
 stra 0 22
 ujp l182
l181
 ldci 3
 ordi
 lods 0 14
 inn
 fjp l183
 ldoa 73
 stra 0 22
 ujp l184
l183
i 1210
 ldci 1
 ordi
 lods 0 14
 inn
 fjp l185
 ldoa 77
 stra 0 22
 ujp l186
l185
 ldci 4
 ordi
i 1220
 lods 0 14
 inn
 fjp l187
 ldoa 71
 stra 0 22
 ujp l188
l187
 ldoa 69
 stra 0 22
l188
l186
l184
l182
l180
l178
l164
 loda 0 20
 loda 0 22
i 1230
 stoa
 retp
l165=28
l166=38
l189
 ent 1 l190
 ent 2 l191
 loda 0 16
 ldci 0
 stoi
 loda 0 18
 ldci 0
 stoi
i 1240
 loda 0 14
 ldcn
 neqa
 fjp l192
 loda 0 14
 stra 0 20
 loda 0 20
 indi 3
 ldci 1
 equi
i 1250
 fjp l193
 loda 0 16
 loda 0 20
 indi 11
 stoi
 loda 0 18
 loda 0 20
 indi 8
 stoi
 ujp l194
l193
i 1260
 loda 0 14
 ldoa 59
 equa
 fjp l195
 loda 0 16
 ldci 0
 stoi
 loda 0 18
 ldci 255
 stoi
i 1270
 ujp l196
l195
 loda 0 20
 inda 7
 ldcn
 neqa
 fjp l197
 loda 0 18
 loda 0 20
 inda 7
 indi 19
i 1280
 stoi
l197
l196
l194
l192
 retp
l190=22
l191=26
l198
 ent 1 l199
 ent 2 l200
 ldci 1
 stri 0 0
 loda 0 14
 ldcn
 neqa
 fjp l201
i 1290
 loda 0 14
 stra 0 16
 loda 0 16
 indi 3
 ordi
 ujp l202
l204
 loda 0 14
 ldoa 63
 equa
 fjp l205
i 1300
 ldci 1
 stri 0 0
 ujp l206
l205
 loda 0 14
 ldoa 57
 equa
 fjp l207
 ldci 1
 stri 0 0
 ujp l208
l207
i 1310
 loda 0 16
 indi 5
 ldci 1
 equi
 fjp l209
 ldci 1
 stri 0 0
 ujp l210
l209
 loda 0 14
 ldoa 59
i 1320
 equa
 fjp l211
 ldci 1
 stri 0 0
 ujp l212
l211
 loda 0 14
 ldoa 61
 equa
 fjp l213
 ldci 1
i 1330
 stri 0 0
 ujp l214
l213
 ldci 1
 stri 0 0
l214
l212
l210
l208
l206
 ujp l203
l215
 mst 1
 loda 0 16
 inda 5
 cup 2 l198
 stri 0 0
i 1340
 ujp l203
l216
 ldci 1
 stri 0 0
 ujp l203
l217
 ldci 1
 stri 0 0
 ujp l203
l218
 ldci 1
 stri 0 0
 ujp l203
l219
i 1350
 mst 1
 loda 0 16
 inda 7
 cup 2 l198
 stri 0 0
 ujp l203
l220
 ldci 1
 stri 0 0
 ujp l203
l221
 mst 1
i 1360
 ldci 501
 cup 2 l26
 ujp l203
l202
 chki 0 8
 ldci 0
 sbi
 xjp l222
l222
 ujp l204
 ujp l215
 ujp l216
i 1370
 ujp l217
 ujp l219
 ujp l220
 ujp l218
 ujp l221
 ujp l221
l203
l201
 reti
l199=18
l200=32
l223
 ent 1 l224
 ent 2 l225
 mst 1
i 1380
 loda 0 14
 cup 2 l198
 stri 0 20
 loda 0 16
 indi 0
 ldci 1
 sbi
 stri 0 18
 loda 0 16
 lodi 0 18
i 1390
 lodi 0 20
 adi
 lodi 0 20
 lodi 0 18
 adi
 lodi 0 20
 mod
 sbi
 stoi
 retp
l224=22
l225=38
l227
i 1400
 ent 1 l228
 ent 2 l229
 loda 0 14
 stra 0 17
 lodi 0 17
 stri 0 0
 reti
l228=19
l229=20
l230
 ent 1 l231
 ent 2 l232
 loda 0 14
i 1410
 stra 0 17
 lodi 0 17
 stri 0 0
 reti
l231=19
l232=20
l235
 ent 1 l236
 ent 2 l237
 loda 0 14
 ldcn
 neqa
 fjp l238
i 1420
 loda 0 14
 stra 0 16
 loda 0 16
 ldcb 1
 stob
 loda 0 16
 indi 3
 ordi
 ujp l239
l241
 ujp l240
l242
i 1430
 mst 1
 loda 0 16
 inda 5
 cup 2 l235
 ujp l240
l243
 ujp l240
l244
 mst 1
 loda 0 16
 inda 5
 cup 2 l235
i 1440
 ujp l240
l245
 mst 1
 loda 0 16
 inda 7
 cup 2 l235
 mst 1
 loda 0 16
 inda 5
 cup 2 l235
 ujp l240
l246
i 1450
 mst 1
 loda 0 16
 inda 5
 cup 2 l234
 mst 1
 loda 0 16
 inda 7
 cup 2 l235
 ujp l240
l247
 mst 1
i 1460
 loda 0 16
 inda 5
 cup 2 l235
 ujp l240
l248
 mst 1
 loda 0 16
 inda 7
 cup 2 l235
 ujp l240
l249
 mst 1
i 1470
 loda 0 16
 inda 7
 cup 2 l235
 mst 1
 loda 0 16
 inda 5
 cup 2 l235
 ujp l240
l239
 chki 0 8
 ldci 0
i 1480
 sbi
 xjp l250
l250
 ujp l241
 ujp l242
 ujp l243
 ujp l244
 ujp l245
 ujp l246
 ujp l247
 ujp l248
i 1490
 ujp l249
l240
l238
 retp
l236=18
l237=86
l234
 ent 1 l251
 ent 2 l252
 loda 0 14
 ldcn
 neqa
 fjp l253
 loda 0 14
 stra 0 16
i 1500
 mst 1
 loda 0 16
 inda 10
 cup 2 l234
 mst 1
 loda 0 16
 inda 8
 cup 2 l234
 mst 1
 loda 0 16
i 1510
 inda 12
 cup 2 l235
l253
 retp
l251=18
l252=32
l233
 ent 1 l254
 ent 2 l255
 ldoi 87
 stri 0 14
 lodi 1 15
 stri 0 16
l256
 lodi 0 14
i 1520
 lodi 0 16
 geqi
 fjp l257
 mst 0
 lao 91
 lodi 0 14
 ixa 10
 inda 0
 cup 2 l234
 lodi 0 14
i 1530
 deci 1
 stri 0 14
 ujp l256
l257
 retp
l254=18
l255=26
l259
 ent 1 l260
 ent 2 l261
 loda 0 14
 ldcn
 neqa
 fjp l262
i 1540
 loda 0 14
 stra 0 16
 loda 0 16
 indb 0
 fjp l263
 loda 0 16
 ldcb 0
 stob
 ldcc ' '
 ldci 4
i 1550
 lda 2 15
 csp         wrc
 mst 1
 loda 0 14
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
 loda 0 16
 indi 1
i 1560
 ldci 10
 lda 2 15
 csp         wri
 loda 0 16
 indi 3
 ordi
 ujp l264
l266
 lca'scalar'
 ldci 10
 ldci 6
i 1570
 lda 2 15
 csp         wrs
 loda 0 16
 indi 5
 ldci 0
 equi
 fjp l267
 lca'standard'
 ldci 10
 ldci 8
i 1580
 lda 2 15
 csp         wrs
 ujp l268
l267
 lca'declared'
 ldci 10
 ldci 8
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
i 1590
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 7
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
l268
 lda 2 15
i 1600
 csp         wln
 ujp l265
l269
 lca'subrange'
 ldci 10
 ldci 8
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
i 1610
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
 ldci 6
 lda 2 15
 csp         wri
 loda 0 16
 inda 5
i 1620
 ldoa 61
 neqa
 fjp l270
 loda 0 16
 indi 11
 ldci 10
 lda 2 15
 csp         wri
 loda 0 16
 indi 8
i 1630
 ldci 10
 lda 2 15
 csp         wri
 ujp l271
l270
 loda 0 16
 inda 11
 ldcn
 neqa
 loda 0 16
 inda 8
i 1640
 ldcn
 neqa
 and
 fjp l272
 ldcc ' '
 ldci 1
 lda 2 15
 csp         wrc
 loda 0 16
 inda 11
i 1650
 inca 2
 ldci 9
 ldci 64
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 1
 lda 2 15
 csp         wrc
 loda 0 16
i 1660
 inda 8
 inca 2
 ldci 9
 ldci 64
 lda 2 15
 csp         wrs
l272
l271
 lda 2 15
 csp         wln
 mst 1
 loda 0 16
i 1670
 inda 5
 cup 2 l259
 ujp l265
l273
 lca'pointer'
 ldci 10
 ldci 7
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
i 1680
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
 lda 2 15
i 1690
 csp         wln
 ujp l265
l274
 lca'set'
 ldci 10
 ldci 3
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
i 1700
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
 lda 2 15
 csp         wln
i 1710
 mst 1
 loda 0 16
 inda 5
 cup 2 l259
 ujp l265
l275
 lca'array'
 ldci 10
 ldci 5
 lda 2 15
 csp         wrs
i 1720
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 7
 cup 2 l227
 ldci 11
 lda 2 15
i 1730
 csp         wri
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
 ldci 6
i 1740
 lda 2 15
 csp         wri
 lda 2 15
 csp         wln
 mst 1
 loda 0 16
 inda 7
 cup 2 l259
 mst 1
 loda 0 16
i 1750
 inda 5
 cup 2 l259
 ujp l265
l276
 lca'record'
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
i 1760
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 ldcc ' '
i 1770
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 7
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
i 1780
 lda 2 15
 csp         wln
 mst 1
 loda 0 16
 inda 5
 cup 2 l258
 mst 1
 loda 0 16
 inda 7
 cup 2 l259
i 1790
 ujp l265
l277
 lca'file'
 ldci 10
 ldci 4
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
i 1800
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
 mst 1
 loda 0 16
 inda 5
i 1810
 cup 2 l259
 ujp l265
l278
 lca'tagfld'
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
i 1820
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 ldcc ' '
 ldci 4
i 1830
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 7
 cup 2 l227
 ldci 11
 lda 2 15
 csp         wri
 lda 2 15
i 1840
 csp         wln
 mst 1
 loda 0 16
 inda 7
 cup 2 l259
 ujp l265
l279
 lca'variant'
 ldci 10
 ldci 7
 lda 2 15
i 1850
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 7
 cup 2 l227
 ldci 11
i 1860
 lda 2 15
 csp         wri
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 16
 inda 5
 cup 2 l227
i 1870
 ldci 11
 lda 2 15
 csp         wri
 loda 0 16
 indi 10
 ldci 10
 lda 2 15
 csp         wri
 lda 2 15
 csp         wln
i 1880
 mst 1
 loda 0 16
 inda 7
 cup 2 l259
 mst 1
 loda 0 16
 inda 5
 cup 2 l259
 ujp l265
l264
 chki 0 8
i 1890
 ldci 0
 sbi
 xjp l280
l280
 ujp l266
 ujp l269
 ujp l273
 ujp l274
 ujp l275
 ujp l276
 ujp l277
i 1900
 ujp l278
 ujp l279
l265
l263
l262
 retp
l260=18
l261=92
l258
 ent 1 l281
 ent 2 l282
 loda 0 14
 ldcn
 neqa
 fjp l283
 loda 0 14
i 1910
 stra 0 18
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 14
 cup 2 l230
 ldci 11
 lda 2 15
i 1920
 csp         wri
 ldcc ' '
 ldci 1
 lda 2 15
 csp         wrc
 loda 0 18
 ldci 9
 ldci 8
 lda 2 15
 csp         wrs
i 1930
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
 inda 10
 cup 2 l230
 ldci 11
 lda 2 15
i 1940
 csp         wri
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
 inda 8
 cup 2 l230
 ldci 11
i 1950
 lda 2 15
 csp         wri
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
 inda 12
 cup 2 l227
i 1960
 ldci 11
 lda 2 15
 csp         wri
 loda 0 18
 indi 16
 ordi
 ujp l284
l286
 lca'type'
 ldci 10
 ldci 4
i 1970
 lda 2 15
 csp         wrs
 ujp l285
l287
 lca'constant'
 ldci 10
 ldci 8
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
i 1980
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
 inda 14
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 loda 0 18
i 1990
 inda 12
 ldcn
 neqa
 fjp l288
 loda 0 18
 inda 12
 ldoa 61
 equa
 fjp l289
 loda 0 18
i 2000
 inda 19
 ldcn
 neqa
 fjp l290
 ldcc ' '
 ldci 1
 lda 2 15
 csp         wrc
 loda 0 18
 inda 19
i 2010
 inca 2
 ldci 9
 ldci 64
 lda 2 15
 csp         wrs
l290
 ujp l291
l289
 loda 0 18
 inda 12
 indi 3
 ldci 4
i 2020
 equi
 fjp l292
 loda 0 18
 inda 19
 ldcn
 neqa
 fjp l293
 ldcc ' '
 ldci 1
 lda 2 15
i 2030
 csp         wrc
 loda 0 18
 inda 19
 stra 0 20
 ldci 1
 stri 0 16
 loda 0 20
 indi 2
 stri 0 22
l294
 lodi 0 16
i 2040
 lodi 0 22
 leqi
 fjp l295
 loda 0 20
 inca 4
 lodi 0 16
 deci 1
 ixa 1
 indc 0
 ldci 1
i 2050
 lda 2 15
 csp         wrc
 lodi 0 16
 inci 1
 stri 0 16
 ujp l294
l295
l293
 ujp l296
l292
 loda 0 18
 indi 19
 ldci 10
i 2060
 lda 2 15
 csp         wri
l296
l291
l288
 ujp l285
l297
 lca'variable'
 ldci 10
 ldci 8
 lda 2 15
 csp         wrs
 loda 0 18
 indi 18
i 2070
 ldci 0
 equi
 fjp l298
 lca'actual'
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
 ujp l299
l298
 lca'formal'
i 2080
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
l299
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
i 2090
 inda 14
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 loda 0 18
 indi 20
 ldci 10
 lda 2 15
 csp         wri
i 2100
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 loda 0 18
 indi 22
 ldci 6
 lda 2 15
 csp         wri
 ujp l285
l300
i 2110
 lca'field'
 ldci 10
 ldci 5
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
i 2120
 loda 0 18
 inda 14
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
i 2130
 loda 0 18
 indi 18
 ldci 6
 lda 2 15
 csp         wri
 ujp l285
l301
 loda 0 18
 indi 16
 ldci 4
 equi
i 2140
 fjp l302
 lca'procedure'
 ldci 10
 ldci 9
 lda 2 15
 csp         wrs
 ujp l303
l302
 lca'function'
 ldci 10
 ldci 8
i 2150
 lda 2 15
 csp         wrs
l303
 loda 0 18
 indi 18
 ldci 0
 equi
 fjp l304
 lca'standard'
 ldci 10
 ldci 8
i 2160
 lda 2 15
 csp         wrs
 loda 0 18
 indi 20
 ldci 10
 lda 2 15
 csp         wri
 ujp l305
l304
 lca'declared'
 ldci 10
i 2170
 ldci 8
 lda 2 15
 csp         wrs
 ldcc ' '
 ldci 4
 lda 2 15
 csp         wrc
 mst 1
 loda 0 18
 inda 14
i 2180
 cup 2 l230
 ldci 11
 lda 2 15
 csp         wri
 loda 0 18
 indi 20
 ldci 10
 lda 2 15
 csp         wri
 ldcc ' '
i 2190
 ldci 4
 lda 2 15
 csp         wrc
 loda 0 18
 indi 22
 ldci 6
 lda 2 15
 csp         wri
 loda 0 18
 indi 24
i 2200
 ldci 0
 equi
 fjp l306
 lca'actual'
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
 loda 0 18
 indb 27
i 2210
 fjp l307
 lca'forward'
 ldci 10
 ldci 7
 lda 2 15
 csp         wrs
 ujp l308
l307
 lca'notforward'
 ldci 10
 ldci 10
i 2220
 lda 2 15
 csp         wrs
l308
 loda 0 18
 indb 26
 fjp l309
 lca'extern'
 ldci 10
 ldci 6
 lda 2 15
 csp         wrs
i 2230
 ujp l310
l309
 lca'not extern'
 ldci 10
 ldci 10
 lda 2 15
 csp         wrs
l310
 ujp l311
l306
 lca'formal'
 ldci 10
 ldci 6
i 2240
 lda 2 15
 csp         wrs
l311
l305
 ujp l285
l284
 chki 0 5
 ldci 0
 sbi
 xjp l312
l312
 ujp l286
 ujp l287
 ujp l297
i 2250
 ujp l300
 ujp l301
 ujp l301
l285
 lda 2 15
 csp         wln
 mst 1
 loda 0 18
 inda 10
 cup 2 l258
 mst 1
i 2260
 loda 0 18
 inda 8
 cup 2 l258
 mst 1
 loda 0 18
 inda 12
 cup 2 l259
l283
 retp
l281=24
l282=44
l226
 ent 1 l313
 ent 2 l314
i 2270
 lda 1 15
 csp         wln
 lda 1 15
 csp         wln
 lda 1 15
 csp         wln
 lodb 0 14
 fjp l315
 ldci 0
 stri 0 15
i 2280
 ujp l316
l315
 ldoi 87
 stri 0 15
 lca' local'
 ldci 6
 ldci 6
 lda 1 15
 csp         wrs
l316
 lca' tables '
 ldci 8
i 2290
 ldci 8
 lda 1 15
 csp         wrs
 lda 1 15
 csp         wln
 lda 1 15
 csp         wln
 mst 0
 cup 0 l233
 ldoi 87
i 2300
 stri 0 17
 lodi 0 15
 stri 0 19
l317
 lodi 0 17
 lodi 0 19
 geqi
 fjp l318
 mst 0
 lao 91
 lodi 0 17
i 2310
 ixa 10
 inda 0
 cup 2 l258
 lodi 0 17
 deci 1
 stri 0 17
 ujp l317
l318
 lda 1 15
 csp         wln
 ldob 38
i 2320
 not
 fjp l319
 ldcc ' '
 ldoi 39
 ldci 16
 adi
 lda 1 15
 csp         wrc
l319
 retp
l313=21
l314=38
l320
 ent 1 l321
i 2330
 ent 2 l322
 ldoi 3675
 ldci 1
 adi
 sroi 3675
 loda 0 14
 ldoi 3675
 stoi
 retp
l321=16
l322=26
l324
 ent 1 l325
i 2340
 ent 2 l326
 lao 14
 eof
 not
 fjp l327
l328
 ldoi 18
 ordi
 lods 0 14
 inn
 not
i 2350
 lao 14
 eof
 not
 and
 fjp l329
 mst 2
 cup 0 l31
 ujp l328
l329
 ldoi 18
 ordi
i 2360
 lods 0 14
 inn
 not
 fjp l330
 mst 2
 cup 0 l31
l330
l327
 retp
l325=20
l326=26
l331
 ent 1 l332
 ent 2 l333
 ldcn
i 2370
 stra 0 24
 loda 0 22
 inca 1
 ldci 0
 stoi
 ldoi 18
 ordi
 ldos 395
 inn
 not
i 2380
 fjp l334
 mst 2
 ldci 50
 cup 2 l26
 mst 1
 lods 0 14
 ldos 395
 uni
 cup 6 l324
l334
 ldoi 18
i 2390
 ordi
 ldos 395
 inn
 fjp l335
 ldoi 18
 ldci 3
 equi
 fjp l336
 ldoi 25
 ldci 1
i 2400
 equi
 fjp l337
 ldoa 59
 stra 0 24
 ujp l338
l337
 lda 0 24
 ldci 9
 csp         new
 loda 0 24
 stra 0 34
i 2410
 loda 0 34
 inca 7
 ldoa 59
 stoa
 loda 0 34
 inca 5
 ldcn
 stoa
 loda 0 34
 inca 1
i 2420
 ldoi 25
 ldci 1
 mpi
 stoi
 loda 0 34
 inca 3
 ldci 4
 stoi
l338
 loda 0 22
 lao 22
i 2430
 mov 3
 mst 2
 cup 0 l31
 ujp l339
l336
 ldci 0
 stri 0 28
 ldoi 18
 ldci 6
 equi
 ldoi 20
i 2440
 ordi
 ldc( 5 6)
 inn
 and
 fjp l340
 ldoi 20
 ldci 5
 equi
 fjp l341
 ldci 1
i 2450
 stri 0 28
 ujp l342
l341
 ldci 2
 stri 0 28
l342
 mst 2
 cup 0 l31
l340
 ldoi 18
 ldci 0
 equi
 fjp l343
i 2460
 mst 2
 ldc( 1)
 lda 0 26
 cup 8 l163
 loda 0 26
 stra 0 34
 loda 0 34
 inda 12
 stra 0 24
 loda 0 22
i 2470
 loda 0 34
 inca 18
 mov 3
 lodi 0 28
 ldci 0
 neqi
 fjp l344
 loda 0 24
 ldoa 63
 equa
i 2480
 fjp l345
 lodi 0 28
 ldci 2
 equi
 fjp l346
 loda 0 22
 inca 1
 loda 0 22
 indi 1
 ngi
i 2490
 stoi
l346
 ujp l347
l345
 loda 0 24
 ldoa 61
 equa
 fjp l348
 lodi 0 28
 ldci 2
 equi
 fjp l349
i 2500
 lda 0 30
 ldci 66
 csp         new
 loda 0 22
 inda 1
 inca 2
 ldci 1
 deci 1
 ixa 1
 indc 0
i 2510
 ldcc '-'
 equc
 fjp l350
 loda 0 30
 inca 2
 ldci 1
 deci 1
 ixa 1
 ldcc '+'
 stoc
i 2520
 ujp l351
l350
 loda 0 30
 inca 2
 ldci 1
 deci 1
 ixa 1
 ldcc '-'
 stoc
l351
 ldci 2
 stri 0 32
i 2530
 ldci 64
 stri 0 34
l352
 lodi 0 32
 lodi 0 34
 leqi
 fjp l353
 loda 0 30
 inca 2
 lodi 0 32
 deci 1
i 2540
 ixa 1
 loda 0 22
 inda 1
 inca 2
 lodi 0 32
 deci 1
 ixa 1
 indc 0
 stoc
 lodi 0 32
i 2550
 inci 1
 stri 0 32
 ujp l352
l353
 loda 0 22
 inca 1
 loda 0 30
 stoa
l349
 ujp l354
l348
 mst 2
 ldci 105
i 2560
 cup 2 l26
l354
l347
l344
 mst 2
 cup 0 l31
 ujp l355
l343
 ldoi 18
 ldci 1
 equi
 fjp l356
 lodi 0 28
 ldci 2
i 2570
 equi
 fjp l357
 ldoi 23
 ngi
 sroi 23
l357
 ldoa 63
 stra 0 24
 loda 0 22
 lao 22
 mov 3
i 2580
 mst 2
 cup 0 l31
 ujp l358
l356
 ldoi 18
 ldci 2
 equi
 fjp l359
 lodi 0 28
 ldci 2
 equi
i 2590
 fjp l360
 ldoa 23
 inca 2
 ldci 1
 deci 1
 ixa 1
 ldcc '-'
 stoc
l360
 ldoa 61
 stra 0 24
i 2600
 loda 0 22
 lao 22
 mov 3
 mst 2
 cup 0 l31
 ujp l361
l359
 mst 2
 ldci 106
 cup 2 l26
 mst 1
i 2610
 lods 0 14
 cup 6 l324
l361
l358
l355
l339
 ldoi 18
 ordi
 lods 0 14
 inn
 not
 fjp l362
 mst 2
 ldci 6
i 2620
 cup 2 l26
 mst 1
 lods 0 14
 cup 6 l324
l362
l335
 loda 0 20
 loda 0 24
 stoa
 retp
l332=36
l333=80
l363
 ent 1 l364
 ent 2 l365
i 2630
 loda 0 14
 ldcn
 equa
 loda 0 16
 ldcn
 equa
 ior
 fjp l366
 ldcb 1
 strb 0 0
i 2640
 ujp l367
l366
 mst 2
 loda 0 14
 lda 0 24
 lda 0 20
 cup 6 l189
 mst 2
 loda 0 16
 lda 0 22
 lda 0 18
i 2650
 cup 6 l189
 lodi 0 24
 lodi 0 22
 equi
 lodi 0 20
 lodi 0 18
 equi
 and
 strb 0 0
l367
 retb
l364=26
l365=68
l368
i 2660
 ent 1 l369
 ent 2 l370
 loda 0 14
 loda 0 16
 equa
 fjp l371
 ldcb 1
 strb 0 0
 ujp l372
l371
 loda 0 14
i 2670
 ldcn
 neqa
 loda 0 16
 ldcn
 neqa
 and
 fjp l373
 loda 0 14
 indi 3
 loda 0 16
i 2680
 indi 3
 equi
 fjp l374
 loda 0 14
 indi 3
 ordi
 ujp l375
l377
 ldcb 0
 strb 0 0
 ujp l376
l378
i 2690
 mst 1
 loda 0 14
 inda 5
 loda 0 16
 inda 5
 cup 4 l368
 strb 0 0
 ujp l376
l379
 ldcb 0
 strb 0 22
i 2700
 ldoa 83
 stra 0 25
 ldoa 83
 stra 0 23
l380
 loda 0 25
 ldcn
 neqa
 fjp l381
 loda 0 25
 stra 0 27
i 2710
 loda 0 27
 inda 2
 loda 0 14
 inda 5
 equa
 loda 0 27
 inda 0
 loda 0 16
 inda 5
 equa
i 2720
 and
 fjp l382
 ldcb 1
 strb 0 22
l382
 loda 0 27
 inda 4
 stra 0 25
 ujp l380
l381
 lodb 0 22
 not
i 2730
 fjp l383
 lda 0 25
 ldci 6
 csp         new
 loda 0 25
 stra 0 27
 loda 0 27
 inca 2
 loda 0 14
 inda 5
i 2740
 stoa
 loda 0 27
 loda 0 16
 inda 5
 stoa
 loda 0 27
 inca 4
 ldoa 83
 stoa
 loda 0 25
i 2750
 sroa 83
 mst 1
 loda 0 14
 inda 5
 loda 0 16
 inda 5
 cup 4 l368
 strb 0 22
l383
 lodb 0 22
 strb 0 0
i 2760
 loda 0 23
 sroa 83
 ujp l376
l384
 mst 1
 loda 0 14
 inda 5
 loda 0 16
 inda 5
 cup 4 l368
 strb 0 0
i 2770
 ujp l376
l385
 mst 1
 loda 0 14
 inda 7
 loda 0 16
 inda 7
 cup 4 l368
 mst 1
 loda 0 14
 inda 5
i 2780
 loda 0 16
 inda 5
 cup 4 l368
 and
 strb 0 22
 lodb 0 22
 loda 0 14
 indi 1
 loda 0 16
 indi 1
i 2790
 equi
 and
 mst 1
 loda 0 14
 inda 5
 loda 0 16
 inda 5
 cup 4 l363
 and
 strb 0 0
i 2800
 ujp l376
l386
 loda 0 14
 inda 5
 stra 0 20
 loda 0 16
 inda 5
 stra 0 18
 ldcb 1
 strb 0 22
l387
 loda 0 20
i 2810
 ldcn
 neqa
 loda 0 18
 ldcn
 neqa
 and
 fjp l388
 lodb 0 22
 mst 1
 loda 0 20
i 2820
 inda 12
 loda 0 18
 inda 12
 cup 4 l368
 and
 strb 0 22
 loda 0 20
 inda 14
 stra 0 20
 loda 0 18
i 2830
 inda 14
 stra 0 18
 ujp l387
l388
 lodb 0 22
 loda 0 20
 ldcn
 equa
 and
 loda 0 18
 ldcn
i 2840
 equa
 and
 loda 0 14
 inda 7
 ldcn
 equa
 and
 loda 0 16
 inda 7
 ldcn
i 2850
 equa
 and
 strb 0 0
 ujp l376
l389
 mst 1
 loda 0 14
 inda 5
 loda 0 16
 inda 5
 cup 4 l368
i 2860
 strb 0 0
 ujp l376
l375
 chki 0 6
 ldci 0
 sbi
 xjp l390
l390
 ujp l377
 ujp l378
 ujp l379
 ujp l384
i 2870
 ujp l385
 ujp l386
 ujp l389
l376
 ujp l391
l374
 loda 0 14
 indi 3
 ldci 1
 equi
 fjp l392
 mst 1
i 2880
 loda 0 14
 inda 5
 loda 0 16
 cup 4 l368
 strb 0 0
 ujp l393
l392
 loda 0 16
 indi 3
 ldci 1
 equi
i 2890
 fjp l394
 mst 1
 loda 0 14
 loda 0 16
 inda 5
 cup 4 l368
 strb 0 0
 ujp l395
l394
 ldcb 0
 strb 0 0
l395
l393
l391
i 2900
 ujp l396
l373
 ldcb 1
 strb 0 0
l396
l372
 retb
l369=29
l370=80
l397
 ent 1 l398
 ent 2 l399
 ldcb 0
 strb 0 0
 loda 0 14
 ldcn
i 2910
 neqa
 fjp l400
 loda 0 14
 indi 3
 ldci 4
 equi
 fjp l401
 mst 1
 loda 0 14
 inda 7
i 2920
 ldoa 59
 cup 4 l368
 fjp l402
 ldcb 1
 strb 0 0
l402
l401
l400
 retb
l398=16
l399=26
l404
 ent 1 l405
 ent 2 l406
 loda 0 22
 ldci 1
i 2930
 stoi
 ldoi 18
 ordi
 ldos 389
 inn
 not
 fjp l407
 mst 3
 ldci 1
 cup 2 l26
i 2940
 mst 2
 lods 0 14
 ldos 389
 uni
 cup 6 l324
l407
 ldoi 18
 ordi
 ldos 389
 inn
 fjp l408
i 2950
 ldoi 18
 ldci 8
 equi
 fjp l409
 ldoi 87
 stri 0 32
l410
 lao 91
 ldoi 87
 ixa 10
 indi 4
i 2960
 ldci 0
 neqi
 fjp l411
 ldoi 87
 ldci 1
 sbi
 sroi 87
 ujp l410
l411
 lda 0 26
 ldci 9
i 2970
 csp         new
 loda 0 26
 stra 0 39
 loda 0 39
 inca 1
 ldci 2
 stoi
 loda 0 39
 inca 3
 ldci 0
i 2980
 stoi
 loda 0 39
 inca 5
 ldci 1
 stoi
 ldcn
 stra 0 28
 ldci 0
 stri 0 34
l412
 mst 3
i 2990
 cup 0 l31
 ldoi 18
 ldci 0
 equi
 fjp l413
 lda 0 30
 ldci 21
 csp         new
 loda 0 30
 stra 0 39
i 3000
 loda 0 39
 lao 27
 mov 8
 loda 0 39
 inca 12
 loda 0 26
 stoa
 loda 0 39
 inca 14
 loda 0 28
i 3010
 stoa
 loda 0 39
 inca 19
 lodi 0 34
 stoi
 loda 0 39
 inca 16
 ldci 1
 stoi
 mst 3
i 3020
 loda 0 30
 cup 2 l141
 lodi 0 34
 ldci 1
 adi
 stri 0 34
 loda 0 30
 stra 0 28
 mst 3
 cup 0 l31
i 3030
 ujp l414
l413
 mst 3
 ldci 2
 cup 2 l26
l414
 ldoi 18
 ordi
 lods 0 14
 ldc( 9 12)
 uni
 inn
i 3040
 not
 fjp l415
 mst 3
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
 ldc( 9 12)
 uni
 cup 6 l324
l415
i 3050
 ldoi 18
 ldci 12
 neqi
 fjp l412
 loda 0 26
 inca 7
 loda 0 28
 stoa
 lodi 0 32
 sroi 87
i 3060
 ldoi 18
 ldci 9
 equi
 fjp l416
 mst 3
 cup 0 l31
 ujp l417
l416
 mst 3
 ldci 4
 cup 2 l26
l417
i 3070
 ujp l418
l409
 ldoi 18
 ldci 0
 equi
 fjp l419
 mst 3
 ldc( 0 1)
 lda 0 30
 cup 8 l163
 mst 3
i 3080
 cup 0 l31
 loda 0 30
 indi 16
 ldci 1
 equi
 fjp l420
 lda 0 26
 ldci 13
 csp         new
 loda 0 26
i 3090
 stra 0 39
 loda 0 30
 stra 0 41
 loda 0 39
 inca 5
 loda 0 41
 inda 12
 stoa
 loda 0 39
 inca 3
i 3100
 ldci 1
 stoi
 mst 2
 loda 0 39
 inda 5
 cup 2 l397
 fjp l421
 mst 3
 ldci 148
 cup 2 l26
i 3110
 loda 0 39
 inca 5
 ldcn
 stoa
l421
 loda 0 39
 inca 10
 loda 0 41
 inca 18
 mov 3
 loda 0 39
i 3120
 inca 1
 ldci 2
 stoi
 ldoi 18
 ldci 16
 equi
 fjp l422
 mst 3
 cup 0 l31
 ujp l423
l422
i 3130
 mst 3
 ldci 5
 cup 2 l26
l423
 mst 2
 lods 0 14
 lda 0 24
 lda 0 36
 cup 10 l331
 loda 0 26
 inca 7
i 3140
 lda 0 36
 mov 3
 loda 0 26
 inda 5
 loda 0 24
 neqa
 fjp l424
 mst 3
 ldci 107
 cup 2 l26
l424
i 3150
 ujp l425
l420
 loda 0 30
 inda 12
 stra 0 26
 loda 0 26
 ldcn
 neqa
 fjp l426
 loda 0 22
 loda 0 26
i 3160
 indi 1
 stoi
l426
l425
 ujp l427
l419
 lda 0 26
 ldci 13
 csp         new
 loda 0 26
 inca 3
 ldci 1
 stoi
i 3170
 mst 2
 lods 0 14
 ldc( 16)
 uni
 lda 0 24
 lda 0 36
 cup 10 l331
 mst 2
 loda 0 24
 cup 2 l397
i 3180
 fjp l428
 mst 3
 ldci 148
 cup 2 l26
 ldcn
 stra 0 24
l428
 loda 0 26
 stra 0 39
 loda 0 39
 inca 5
i 3190
 loda 0 24
 stoa
 loda 0 39
 inca 10
 lda 0 36
 mov 3
 loda 0 39
 inca 1
 ldci 2
 stoi
i 3200
 ldoi 18
 ldci 16
 equi
 fjp l429
 mst 3
 cup 0 l31
 ujp l430
l429
 mst 3
 ldci 5
 cup 2 l26
l430
i 3210
 mst 2
 lods 0 14
 lda 0 24
 lda 0 36
 cup 10 l331
 loda 0 26
 inca 7
 lda 0 36
 mov 3
 loda 0 26
i 3220
 inda 5
 loda 0 24
 neqa
 fjp l431
 mst 3
 ldci 107
 cup 2 l26
l431
l427
 loda 0 26
 ldcn
 neqa
i 3230
 fjp l432
 loda 0 26
 stra 0 39
 loda 0 39
 indi 3
 ldci 1
 equi
 fjp l433
 loda 0 39
 inda 5
i 3240
 ldcn
 neqa
 fjp l434
 loda 0 39
 inda 5
 ldoa 61
 equa
 fjp l435
 mst 3
 ldci 399
i 3250
 cup 2 l26
 ujp l436
l435
 loda 0 39
 indi 11
 loda 0 39
 indi 8
 grti
 fjp l437
 mst 3
 ldci 102
i 3260
 cup 2 l26
l437
l436
l434
l433
l432
l418
 loda 0 20
 loda 0 26
 stoa
 ldoi 18
 ordi
 lods 0 14
 inn
 not
 fjp l438
i 3270
 mst 3
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
 cup 6 l324
l438
 ujp l439
l408
 loda 0 20
 ldcn
 stoa
l439
i 3280
 retp
l405=43
l406=194
l440
 ent 1 l441
 ent 2 l442
 ldcn
 stra 0 22
 ldcn
 stra 0 38
 ldoi 18
 ordi
 lods 0 14
i 3290
 ldc( 0 33)
 uni
 inn
 not
 fjp l443
 mst 3
 ldci 19
 cup 2 l26
 mst 2
 lods 0 14
i 3300
 ldc( 0 33)
 uni
 cup 6 l324
l443
l444
 ldoi 18
 ldci 0
 equi
 fjp l445
 loda 0 22
 stra 0 24
l446
 ldoi 18
i 3310
 ldci 0
 equi
 fjp l447
 lda 0 28
 ldci 20
 csp         new
 loda 0 28
 stra 0 49
 loda 0 49
 lao 27
i 3320
 mov 8
 loda 0 49
 inca 12
 ldcn
 stoa
 loda 0 49
 inca 14
 loda 0 24
 stoa
 loda 0 49
i 3330
 inca 16
 ldci 3
 stoi
 loda 0 28
 stra 0 24
 mst 3
 loda 0 28
 cup 2 l141
 mst 3
 cup 0 l31
i 3340
 ujp l448
l447
 mst 3
 ldci 2
 cup 2 l26
l448
 ldoi 18
 ordi
 ldc( 12 16)
 inn
 not
 fjp l449
i 3350
 mst 3
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
 ldc( 12 13 16 33)
 uni
 cup 6 l324
l449
 ldoi 18
 ldci 12
i 3360
 neqi
 strb 2 26
 lodb 2 26
 not
 fjp l450
 mst 3
 cup 0 l31
l450
 lodb 2 26
 fjp l446
 ldoi 18
i 3370
 ldci 16
 equi
 fjp l451
 mst 3
 cup 0 l31
 ujp l452
l451
 mst 3
 ldci 5
 cup 2 l26
l452
 mst 2
i 3380
 lods 0 14
 ldc( 13 33)
 uni
 lda 0 38
 lda 0 40
 cup 10 l403
l453
 loda 0 24
 loda 0 22
 neqa
 fjp l454
i 3390
 loda 0 24
 stra 0 49
 mst 3
 loda 0 38
 lda 1 34
 cup 4 l223
 loda 0 49
 inca 12
 loda 0 38
 stoa
i 3400
 loda 0 49
 inca 18
 lodi 1 34
 stoi
 loda 0 49
 inda 14
 stra 0 24
 lodi 1 34
 lodi 0 40
 adi
i 3410
 stri 1 34
 ujp l453
l454
 loda 0 28
 stra 0 22
l455
 ldoi 18
 ldci 13
 equi
 fjp l456
 mst 3
 cup 0 l31
i 3420
 ldoi 18
 ordi
 lods 0 14
 ldc( 0 13 33)
 uni
 inn
 not
 fjp l457
 mst 3
 ldci 19
i 3430
 cup 2 l26
 mst 2
 lods 0 14
 ldc( 0 33)
 uni
 cup 6 l324
l457
 ujp l455
l456
 ujp l444
l445
 ldcn
 stra 0 24
l458
i 3440
 loda 0 22
 ldcn
 neqa
 fjp l459
 loda 0 22
 stra 0 49
 loda 0 49
 inda 14
 stra 0 28
 loda 0 49
i 3450
 inca 14
 loda 0 24
 stoa
 loda 0 22
 stra 0 24
 loda 0 28
 stra 0 22
 ujp l458
l459
 ldoi 18
 ldci 33
i 3460
 equi
 fjp l460
 lda 0 38
 ldci 9
 csp         new
 loda 0 38
 stra 0 49
 loda 0 49
 inca 5
 ldcn
i 3470
 stoa
 loda 0 49
 inca 7
 ldcn
 stoa
 loda 0 49
 inca 3
 ldci 7
 stoi
 loda 0 20
i 3480
 loda 0 38
 stoa
 mst 3
 cup 0 l31
 ldoi 18
 ldci 0
 equi
 fjp l461
 lda 0 28
 ldci 20
i 3490
 csp         new
 loda 0 28
 stra 0 49
 loda 0 49
 lao 27
 mov 8
 loda 0 49
 inca 12
 ldcn
 stoa
i 3500
 loda 0 49
 inca 16
 ldci 3
 stoi
 loda 0 49
 inca 14
 ldcn
 stoa
 loda 0 49
 inca 18
i 3510
 lodi 1 34
 stoi
 mst 3
 loda 0 28
 cup 2 l141
 mst 3
 cup 0 l31
 ldoi 18
 ldci 16
 equi
i 3520
 fjp l462
 mst 3
 cup 0 l31
 ujp l463
l462
 mst 3
 ldci 5
 cup 2 l26
l463
 ldoi 18
 ldci 0
 equi
i 3530
 fjp l464
 mst 3
 ldc( 0)
 lda 0 26
 cup 8 l163
 loda 0 26
 inda 12
 stra 0 36
 loda 0 36
 ldcn
i 3540
 neqa
 fjp l465
 mst 3
 loda 0 36
 lda 1 34
 cup 4 l223
 loda 0 28
 inca 18
 lodi 1 34
 stoi
i 3550
 lodi 1 34
 loda 0 36
 indi 1
 adi
 stri 1 34
 loda 0 36
 indi 3
 ldci 1
 leqi
 mst 2
i 3560
 loda 0 36
 cup 2 l397
 ior
 fjp l466
 mst 2
 ldoa 61
 loda 0 36
 cup 4 l368
 fjp l467
 mst 3
i 3570
 ldci 109
 cup 2 l26
 ujp l468
l467
 mst 2
 loda 0 36
 cup 2 l397
 fjp l469
 mst 3
 ldci 399
 cup 2 l26
l469
l468
i 3580
 loda 0 28
 inca 12
 loda 0 36
 stoa
 loda 0 38
 inca 5
 loda 0 28
 stoa
 ujp l470
l466
 mst 3
i 3590
 ldci 110
 cup 2 l26
l470
l465
 mst 3
 cup 0 l31
 ujp l471
l464
 mst 3
 ldci 2
 cup 2 l26
 mst 2
 lods 0 14
i 3600
 ldc( 8 42)
 uni
 cup 6 l324
l471
 ujp l472
l461
 mst 3
 ldci 2
 cup 2 l26
 mst 2
 lods 0 14
 ldc( 8 42)
i 3610
 uni
 cup 6 l324
l472
 loda 0 38
 inca 1
 lodi 1 34
 stoi
 ldoi 18
 ldci 42
 equi
 fjp l473
i 3620
 mst 3
 cup 0 l31
 ujp l474
l473
 mst 3
 ldci 8
 cup 2 l26
l474
 ldcn
 stra 0 36
 lodi 1 34
 stri 0 44
i 3630
 lodi 1 34
 stri 0 42
l475
 ldcn
 stra 0 34
 ldoi 18
 ordi
 lods 0 14
 ldc( 13)
 uni
 inn
i 3640
 not
 fjp l476
l477
 mst 2
 lods 0 14
 ldc( 8 12 16)
 uni
 lda 0 32
 lda 0 46
 cup 10 l331
 loda 0 38
i 3650
 inda 5
 ldcn
 neqa
 fjp l478
 mst 2
 loda 0 38
 inda 5
 inda 12
 loda 0 32
 cup 4 l368
i 3660
 not
 fjp l479
 mst 3
 ldci 111
 cup 2 l26
l479
l478
 lda 0 32
 ldci 12
 csp         new
 loda 0 32
 stra 0 49
i 3670
 loda 0 49
 inca 7
 loda 0 36
 stoa
 loda 0 49
 inca 5
 loda 0 34
 stoa
 loda 0 49
 inca 9
i 3680
 lda 0 46
 mov 3
 loda 0 49
 inca 3
 ldci 8
 stoi
 loda 0 36
 stra 0 30
l480
 loda 0 30
 ldcn
i 3690
 neqa
 fjp l481
 loda 0 30
 stra 0 49
 loda 0 49
 indi 10
 lodi 0 47
 equi
 fjp l482
 mst 3
i 3700
 ldci 178
 cup 2 l26
l482
 loda 0 49
 inda 7
 stra 0 30
 ujp l480
l481
 loda 0 32
 stra 0 36
 loda 0 32
 stra 0 34
i 3710
 ldoi 18
 ldci 12
 neqi
 strb 2 26
 lodb 2 26
 not
 fjp l483
 mst 3
 cup 0 l31
l483
 lodb 2 26
i 3720
 fjp l477
 ldoi 18
 ldci 16
 equi
 fjp l484
 mst 3
 cup 0 l31
 ujp l485
l484
 mst 3
 ldci 5
i 3730
 cup 2 l26
l485
 ldoi 18
 ldci 8
 equi
 fjp l486
 mst 3
 cup 0 l31
 ujp l487
l486
 mst 3
 ldci 9
i 3740
 cup 2 l26
l487
 mst 1
 lods 0 14
 ldc( 9 13)
 uni
 lda 0 34
 cup 8 l440
 lodi 1 34
 lodi 0 42
 grti
i 3750
 fjp l488
 lodi 1 34
 stri 0 42
l488
l489
 loda 0 32
 ldcn
 neqa
 fjp l490
 loda 0 32
 inda 5
 stra 0 30
i 3760
 loda 0 32
 inca 5
 loda 0 34
 stoa
 loda 0 32
 inca 1
 lodi 1 34
 stoi
 loda 0 30
 stra 0 32
i 3770
 ujp l489
l490
 ldoi 18
 ldci 9
 equi
 fjp l491
 mst 3
 cup 0 l31
 ldoi 18
 ordi
 lods 0 14
i 3780
 ldc( 13)
 uni
 inn
 not
 fjp l492
 mst 3
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
i 3790
 ldc( 13)
 uni
 cup 6 l324
l492
 ujp l493
l491
 mst 3
 ldci 4
 cup 2 l26
l493
l476
 ldoi 18
 ldci 13
 neqi
i 3800
 strb 2 26
 lodb 2 26
 not
 fjp l494
 lodi 0 44
 stri 1 34
 mst 3
 cup 0 l31
l494
 lodb 2 26
 fjp l475
i 3810
 lodi 0 42
 stri 1 34
 loda 0 38
 inca 7
 loda 0 36
 stoa
 ujp l495
l460
 loda 0 20
 ldcn
 stoa
l495
i 3820
 retp
l441=51
l442=278
l403
 ent 1 l496
 ent 2 l497
 ldoi 18
 ordi
 ldos 383
 inn
 not
 fjp l498
 mst 2
i 3830
 ldci 10
 cup 2 l26
 mst 1
 lods 0 14
 ldos 383
 uni
 cup 6 l324
l498
 ldoi 18
 ordi
 ldos 383
i 3840
 inn
 fjp l499
 ldoi 18
 ordi
 ldos 389
 inn
 fjp l500
 mst 0
 lods 0 14
 loda 0 20
i 3850
 loda 0 22
 cup 10 l404
 ujp l501
l500
 ldoi 18
 ldci 15
 equi
 fjp l502
 lda 0 28
 ldci 7
 csp         new
i 3860
 loda 0 20
 loda 0 28
 stoa
 loda 0 28
 stra 0 42
 loda 0 42
 inca 5
 ldcn
 stoa
 loda 0 42
i 3870
 inca 1
 ldci 2
 stoi
 loda 0 42
 inca 3
 ldci 2
 stoi
 mst 2
 cup 0 l31
 ldoi 18
i 3880
 ldci 0
 equi
 fjp l503
 ldcb 0
 srob 50
 mst 2
 ldc( 0)
 lda 0 32
 cup 8 l163
 ldcb 1
i 3890
 srob 50
 loda 0 32
 ldcn
 equa
 fjp l504
 lda 0 32
 ldci 18
 csp         new
 loda 0 32
 stra 0 42
i 3900
 loda 0 42
 lao 27
 mov 8
 loda 0 42
 inca 12
 loda 0 28
 stoa
 loda 0 42
 inca 14
 ldoa 67
i 3910
 stoa
 loda 0 42
 inca 16
 ldci 0
 stoi
 loda 0 32
 sroa 67
 ujp l505
l504
 loda 0 32
 inda 12
i 3920
 ldcn
 neqa
 fjp l506
 loda 0 32
 inda 12
 indi 3
 ldci 6
 equi
 fjp l507
 mst 2
i 3930
 ldci 108
 cup 2 l26
 ujp l508
l507
 loda 0 28
 inca 5
 loda 0 32
 inda 12
 stoa
l508
l506
l505
 mst 2
 cup 0 l31
i 3940
 ujp l509
l503
 mst 2
 ldci 2
 cup 2 l26
l509
 ujp l510
l502
 ldoi 18
 ldci 26
 equi
 fjp l511
 mst 2
i 3950
 cup 0 l31
 ldoi 18
 ordi
 ldos 353
 inn
 not
 fjp l512
 mst 2
 ldci 10
 cup 2 l26
i 3960
 mst 1
 lods 0 14
 ldos 353
 uni
 cup 6 l324
l512
l511
 ldoi 18
 ldci 27
 equi
 fjp l513
 mst 2
i 3970
 cup 0 l31
 ldoi 18
 ldci 10
 equi
 fjp l514
 mst 2
 cup 0 l31
 ujp l515
l514
 mst 2
 ldci 11
i 3980
 cup 2 l26
l515
 ldcn
 stra 0 26
l516
 lda 0 28
 ldci 9
 csp         new
 loda 0 28
 stra 0 42
 loda 0 42
 inca 7
i 3990
 loda 0 26
 stoa
 loda 0 42
 inca 5
 ldcn
 stoa
 loda 0 42
 inca 3
 ldci 4
 stoi
i 4000
 loda 0 28
 stra 0 26
 mst 0
 lods 0 14
 ldc( 11 12 42)
 uni
 lda 0 24
 lda 0 36
 cup 10 l404
 loda 0 26
i 4010
 inca 1
 lodi 0 36
 stoi
 loda 0 24
 ldcn
 neqa
 fjp l517
 loda 0 24
 indi 3
 ldci 1
i 4020
 leqi
 fjp l518
 loda 0 24
 ldoa 61
 equa
 fjp l519
 mst 2
 ldci 109
 cup 2 l26
 ldcn
i 4030
 stra 0 24
 ujp l520
l519
 loda 0 24
 ldoa 63
 equa
 fjp l521
 mst 2
 ldci 149
 cup 2 l26
 ldcn
i 4040
 stra 0 24
l521
l520
 loda 0 28
 inca 5
 loda 0 24
 stoa
 ujp l522
l518
 mst 2
 ldci 113
 cup 2 l26
 ldcn
i 4050
 stra 0 24
l522
l517
 ldoi 18
 ldci 12
 neqi
 strb 1 26
 lodb 1 26
 not
 fjp l523
 mst 2
 cup 0 l31
l523
i 4060
 lodb 1 26
 fjp l516
 ldoi 18
 ldci 11
 equi
 fjp l524
 mst 2
 cup 0 l31
 ujp l525
l524
 mst 2
i 4070
 ldci 12
 cup 2 l26
l525
 ldoi 18
 ldci 42
 equi
 fjp l526
 mst 2
 cup 0 l31
 ujp l527
l526
 mst 2
i 4080
 ldci 8
 cup 2 l26
l527
 mst 1
 lods 0 14
 lda 0 28
 lda 0 36
 cup 10 l403
l528
 loda 0 26
 stra 0 42
 loda 0 42
i 4090
 inda 7
 stra 0 24
 loda 0 42
 inca 7
 loda 0 28
 stoa
 loda 0 42
 inda 5
 ldcn
 neqa
i 4100
 fjp l529
 mst 2
 loda 0 42
 inda 5
 lda 0 40
 lda 0 38
 cup 6 l189
 mst 2
 loda 0 28
 lda 0 36
i 4110
 cup 4 l223
 lodi 0 36
 lodi 0 38
 lodi 0 40
 sbi
 ldci 1
 adi
 mpi
 stri 0 36
 loda 0 42
i 4120
 inca 1
 lodi 0 36
 stoi
l529
 loda 0 26
 stra 0 28
 loda 0 24
 stra 0 26
 loda 0 26
 ldcn
 equa
i 4130
 fjp l528
 ujp l530
l513
 ldoi 18
 ldci 28
 equi
 fjp l531
 mst 2
 cup 0 l31
 ldoi 87
 stri 0 30
i 4140
 ldoi 87
 ldci 20
 lesi
 fjp l532
 ldoi 87
 ldci 1
 adi
 sroi 87
 lao 91
 ldoi 87
i 4150
 ixa 10
 stra 0 42
 loda 0 42
 ldcn
 stoa
 loda 0 42
 inca 2
 ldcn
 stoa
 loda 0 42
i 4160
 inca 4
 ldci 3
 stoi
 ujp l533
l532
 mst 2
 ldci 250
 cup 2 l26
l533
 ldci 0
 stri 0 34
 mst 0
i 4170
 lods 0 14
 ldc( 13)
 dif
 ldc( 39)
 uni
 lda 0 26
 cup 8 l440
 lda 0 28
 ldci 9
 csp         new
i 4180
 loda 0 28
 stra 0 42
 loda 0 42
 inca 5
 lao 91
 ldoi 87
 ixa 10
 inda 0
 stoa
 loda 0 42
i 4190
 inca 7
 loda 0 26
 stoa
 loda 0 42
 inca 1
 lodi 0 34
 stoi
 loda 0 42
 inca 3
 ldci 5
i 4200
 stoi
 lodi 0 30
 sroi 87
 ldoi 18
 ldci 39
 equi
 fjp l534
 mst 2
 cup 0 l31
 ujp l535
l534
i 4210
 mst 2
 ldci 13
 cup 2 l26
l535
 ujp l536
l531
 ldoi 18
 ldci 25
 equi
 fjp l537
 mst 2
 cup 0 l31
i 4220
 ldoi 18
 ldci 42
 equi
 fjp l538
 mst 2
 cup 0 l31
 ujp l539
l538
 mst 2
 ldci 8
 cup 2 l26
l539
i 4230
 mst 0
 lods 0 14
 lda 0 26
 lda 0 36
 cup 10 l404
 loda 0 26
 ldcn
 neqa
 fjp l540
 loda 0 26
i 4240
 indi 3
 ldci 1
 grti
 fjp l541
 mst 2
 ldci 115
 cup 2 l26
 ldcn
 stra 0 26
 ujp l542
l541
i 4250
 loda 0 26
 ldoa 61
 equa
 fjp l543
 mst 2
 ldci 114
 cup 2 l26
 ldcn
 stra 0 26
 ujp l544
l543
i 4260
 loda 0 26
 ldoa 63
 equa
 fjp l545
 mst 2
 ldci 169
 cup 2 l26
 ldcn
 stra 0 26
 ujp l546
l545
i 4270
 mst 2
 loda 0 26
 lda 0 40
 lda 0 38
 cup 6 l189
 lodi 0 40
 ldci 0
 lesi
 lodi 0 38
 ldci 47
i 4280
 grti
 ior
 fjp l547
 mst 2
 ldci 169
 cup 2 l26
l547
l546
l544
l542
l540
 lda 0 28
 ldci 7
 csp         new
 loda 0 28
i 4290
 stra 0 42
 loda 0 42
 inca 5
 loda 0 26
 stoa
 loda 0 42
 inca 1
 ldci 6
 stoi
 loda 0 42
i 4300
 inca 3
 ldci 3
 stoi
 ujp l548
l537
 ldoi 18
 ldci 29
 equi
 fjp l549
 mst 2
 cup 0 l31
i 4310
 mst 2
 ldci 399
 cup 2 l26
 mst 1
 lods 0 14
 cup 6 l324
 ldcn
 stra 0 28
l549
l548
l536
l530
 loda 0 20
 loda 0 28
i 4320
 stoa
l510
l501
 ldoi 18
 ordi
 lods 0 14
 inn
 not
 fjp l550
 mst 2
 ldci 6
 cup 2 l26
i 4330
 mst 1
 lods 0 14
 cup 6 l324
l550
 ujp l551
l499
 loda 0 20
 ldcn
 stoa
l551
 loda 0 20
 inda 0
 ldcn
i 4340
 equa
 fjp l552
 loda 0 22
 ldci 1
 stoi
 ujp l553
l552
 loda 0 22
 loda 0 20
 inda 0
 indi 1
i 4350
 stoi
l553
 retp
l496=44
l497=308
l554
 ent 1 l555
 ent 2 l556
l557
 ldoi 18
 ldci 1
 equi
 fjp l558
 lao 91
 ldoi 87
i 4360
 ixa 10
 stra 0 19
 loda 0 19
 inda 2
 stra 0 14
 ldcb 0
 strb 0 16
l559
 loda 0 14
 ldcn
 neqa
i 4370
 lodb 0 16
 not
 and
 fjp l560
 loda 0 14
 indi 5
 ldoi 23
 neqi
 fjp l561
 loda 0 14
i 4380
 inda 0
 stra 0 14
 ujp l562
l561
 ldcb 1
 strb 0 16
 mst 2
 ldci 166
 cup 2 l26
l562
 ujp l559
l560
 lodb 0 16
i 4390
 not
 fjp l563
 lda 0 14
 ldci 7
 csp         new
 loda 0 14
 stra 0 21
 loda 0 21
 inca 5
 ldoi 23
i 4400
 stoi
 mst 2
 lda 0 17
 cup 2 l320
 loda 0 21
 inca 2
 ldcb 0
 stob
 loda 0 21
 loda 0 19
i 4410
 inda 2
 stoa
 loda 0 21
 inca 3
 lodi 0 17
 stoi
 loda 0 19
 inca 2
 loda 0 14
 stoa
l563
i 4420
 mst 2
 cup 0 l31
 ujp l564
l558
 mst 2
 ldci 15
 cup 2 l26
l564
 ldoi 18
 ordi
 lods 1 14
 ldc( 12 13)
i 4430
 uni
 inn
 not
 fjp l565
 mst 2
 ldci 6
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 12 13)
i 4440
 uni
 cup 6 l324
l565
 ldoi 18
 ldci 12
 neqi
 strb 1 26
 lodb 1 26
 not
 fjp l566
 mst 2
i 4450
 cup 0 l31
l566
 lodb 1 26
 fjp l557
 ldoi 18
 ldci 13
 equi
 fjp l567
 mst 2
 cup 0 l31
 ujp l568
l567
i 4460
 mst 2
 ldci 14
 cup 2 l26
l568
 retp
l555=23
l556=56
l569
 ent 1 l570
 ent 2 l571
 ldoi 18
 ldci 0
 neqi
 fjp l572
i 4470
 mst 2
 ldci 2
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 0)
 uni
 cup 6 l324
l572
l573
 ldoi 18
 ldci 0
i 4480
 equi
 fjp l574
 lda 0 14
 ldci 21
 csp         new
 loda 0 14
 stra 0 21
 loda 0 21
 lao 27
 mov 8
i 4490
 loda 0 21
 inca 12
 ldcn
 stoa
 loda 0 21
 inca 14
 ldcn
 stoa
 loda 0 21
 inca 16
i 4500
 ldci 1
 stoi
 mst 2
 cup 0 l31
 ldoi 18
 ldci 7
 equi
 ldoi 20
 ldci 13
 equi
i 4510
 and
 fjp l575
 mst 2
 cup 0 l31
 ujp l576
l575
 mst 2
 ldci 16
 cup 2 l26
l576
 mst 1
 lods 1 14
i 4520
 ldc( 13)
 uni
 lda 0 16
 lda 0 18
 cup 10 l331
 mst 2
 loda 0 14
 cup 2 l141
 loda 0 14
 inca 12
i 4530
 loda 0 16
 stoa
 loda 0 14
 inca 18
 lda 0 18
 mov 3
 ldoi 18
 ldci 13
 equi
 fjp l577
i 4540
 mst 2
 cup 0 l31
 ldoi 18
 ordi
 lods 1 14
 ldc( 0)
 uni
 inn
 not
 fjp l578
i 4550
 mst 2
 ldci 6
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 0)
 uni
 cup 6 l324
l578
 ujp l579
l577
 mst 2
i 4560
 ldci 14
 cup 2 l26
l579
 ujp l573
l574
 retp
l570=23
l571=74
l580
 ent 1 l581
 ent 2 l582
 ldoi 18
 ldci 0
 neqi
 fjp l583
i 4570
 mst 2
 ldci 2
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 0)
 uni
 cup 6 l324
l583
l584
 ldoi 18
 ldci 0
i 4580
 equi
 fjp l585
 lda 0 18
 ldci 18
 csp         new
 loda 0 18
 stra 0 24
 loda 0 24
 lao 27
 mov 8
i 4590
 loda 0 24
 inca 12
 ldcn
 stoa
 loda 0 24
 inca 16
 ldci 0
 stoi
 mst 2
 cup 0 l31
i 4600
 ldoi 18
 ldci 7
 equi
 ldoi 20
 ldci 13
 equi
 and
 fjp l586
 mst 2
 cup 0 l31
i 4610
 ujp l587
l586
 mst 2
 ldci 16
 cup 2 l26
l587
 mst 1
 lods 1 14
 ldc( 13)
 uni
 lda 0 20
 lda 0 22
i 4620
 cup 10 l403
 mst 2
 loda 0 18
 cup 2 l141
 loda 0 18
 inca 12
 loda 0 20
 stoa
 ldoa 67
 stra 0 16
l588
i 4630
 loda 0 16
 ldcn
 neqa
 fjp l589
 loda 0 16
 loda 0 18
 equm 8
 fjp l590
 loda 0 16
 inda 12
i 4640
 inca 5
 loda 0 18
 inda 12
 stoa
 loda 0 16
 ldoa 67
 neqa
 fjp l591
 loda 0 14
 inca 14
i 4650
 loda 0 16
 inda 14
 stoa
 ujp l592
l591
 loda 0 16
 inda 14
 sroa 67
l592
 ujp l593
l590
 loda 0 16
 stra 0 14
l593
i 4660
 loda 0 16
 inda 14
 stra 0 16
 ujp l588
l589
 ldoi 18
 ldci 13
 equi
 fjp l594
 mst 2
 cup 0 l31
i 4670
 ldoi 18
 ordi
 lods 1 14
 ldc( 0)
 uni
 inn
 not
 fjp l595
 mst 2
 ldci 6
i 4680
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 0)
 uni
 cup 6 l324
l595
 ujp l596
l594
 mst 2
 ldci 14
 cup 2 l26
l596
i 4690
 ujp l584
l585
 ldoa 67
 ldcn
 neqa
 fjp l597
 mst 2
 ldci 117
 cup 2 l26
 lda 2 15
 csp         wln
l598
i 4700
 lca' type-id '
 ldci 9
 ldci 9
 lda 2 15
 csp         wrs
 ldoa 67
 ldci 8
 ldci 8
 lda 2 15
 csp         wrs
i 4710
 lda 2 15
 csp         wln
 ldoa 67
 inda 14
 sroa 67
 ldoa 67
 ldcn
 equa
 fjp l598
 ldob 38
i 4720
 not
 fjp l599
 ldcc ' '
 ldoi 39
 ldci 16
 adi
 lda 2 15
 csp         wrc
l599
l597
 retp
l581=26
l582=104
l600
 ent 1 l601
i 4730
 ent 2 l602
 ldcn
 stra 0 14
l603
l604
 ldoi 18
 ldci 0
 equi
 fjp l605
 lda 0 16
 ldci 24
 csp         new
i 4740
 loda 0 16
 stra 0 22
 loda 0 22
 lao 27
 mov 8
 loda 0 22
 inca 14
 loda 0 14
 stoa
 loda 0 22
i 4750
 inca 16
 ldci 2
 stoi
 loda 0 22
 inca 12
 ldcn
 stoa
 loda 0 22
 inca 18
 ldci 0
i 4760
 stoi
 loda 0 22
 inca 20
 ldoi 85
 stoi
 mst 2
 loda 0 16
 cup 2 l141
 loda 0 16
 stra 0 14
i 4770
 mst 2
 cup 0 l31
 ujp l606
l605
 mst 2
 ldci 2
 cup 2 l26
l606
 ldoi 18
 ordi
 lods 1 14
 ldc( 12 16)
i 4780
 uni
 ldos 353
 uni
 inn
 not
 fjp l607
 mst 2
 ldci 6
 cup 2 l26
 mst 1
i 4790
 lods 1 14
 ldc( 12 13 16)
 uni
 ldos 353
 uni
 cup 6 l324
l607
 ldoi 18
 ldci 12
 neqi
 strb 1 26
i 4800
 lodb 1 26
 not
 fjp l608
 mst 2
 cup 0 l31
l608
 lodb 1 26
 fjp l604
 ldoi 18
 ldci 16
 equi
i 4810
 fjp l609
 mst 2
 cup 0 l31
 ujp l610
l609
 mst 2
 ldci 5
 cup 2 l26
l610
 mst 1
 lods 1 14
 ldc( 13)
i 4820
 uni
 ldos 353
 uni
 lda 0 18
 lda 0 20
 cup 10 l403
l611
 loda 0 14
 ldcn
 neqa
 fjp l612
i 4830
 loda 0 14
 stra 0 22
 mst 2
 loda 0 18
 lao 43
 cup 4 l223
 loda 0 22
 inca 12
 loda 0 18
 stoa
i 4840
 loda 0 22
 inca 22
 ldoi 43
 stoi
 ldoi 43
 lodi 0 20
 adi
 sroi 43
 loda 0 22
 inda 14
i 4850
 stra 0 14
 ujp l611
l612
 ldoi 18
 ldci 13
 equi
 fjp l613
 mst 2
 cup 0 l31
 ldoi 18
 ordi
i 4860
 lods 1 14
 ldc( 0)
 uni
 inn
 not
 fjp l614
 mst 2
 ldci 6
 cup 2 l26
 mst 1
i 4870
 lods 1 14
 ldc( 0)
 uni
 cup 6 l324
l614
 ujp l615
l613
 mst 2
 ldci 14
 cup 2 l26
l615
 ldoi 18
 ldci 0
i 4880
 neqi
 ldoi 18
 ordi
 ldos 353
 inn
 not
 and
 fjp l603
 ldoa 67
 ldcn
i 4890
 neqa
 fjp l616
 mst 2
 ldci 117
 cup 2 l26
 lda 2 15
 csp         wln
l617
 lca' type-id '
 ldci 9
 ldci 9
i 4900
 lda 2 15
 csp         wrs
 ldoa 67
 ldci 8
 ldci 8
 lda 2 15
 csp         wrs
 lda 2 15
 csp         wln
 ldoa 67
i 4910
 inda 14
 sroa 67
 ldoa 67
 ldcn
 equa
 fjp l617
 ldob 38
 not
 fjp l618
 ldcc ' '
i 4920
 ldoi 39
 ldci 16
 adi
 lda 2 15
 csp         wrc
l618
l616
 retp
l601=24
l602=122
l620
 ent 1 l621
 ent 2 l622
 ldcn
 stra 0 26
i 4930
 ldoi 18
 ordi
 lods 0 14
 ldc( 8)
 uni
 inn
 not
 fjp l623
 mst 3
 ldci 7
i 4940
 cup 2 l26
 mst 2
 lods 2 14
 lods 0 14
 uni
 ldc( 8)
 uni
 cup 6 l324
l623
 ldoi 18
 ldci 8
i 4950
 equi
 fjp l624
 lodb 1 24
 fjp l625
 mst 3
 ldci 119
 cup 2 l26
l625
 mst 3
 cup 0 l31
 ldoi 18
i 4960
 ordi
 ldc( 0 21 22 24)
 inn
 not
 fjp l626
 mst 3
 ldci 7
 cup 2 l26
 mst 2
 lods 2 14
i 4970
 ldc( 0 9)
 uni
 cup 6 l324
l626
l627
 ldoi 18
 ordi
 ldc( 0 21 22 24)
 inn
 fjp l628
 ldoi 18
 ldci 24
i 4980
 equi
 fjp l629
 mst 3
 ldci 399
 cup 2 l26
l630
 mst 3
 cup 0 l31
 ldoi 18
 ldci 0
 equi
i 4990
 fjp l631
 lda 0 28
 ldci 26
 csp         new
 loda 0 28
 stra 0 40
 loda 0 40
 lao 27
 mov 8
 loda 0 40
i 5000
 inca 12
 ldcn
 stoa
 loda 0 40
 inca 14
 loda 0 26
 stoa
 loda 0 40
 inca 20
 ldoi 85
i 5010
 stoi
 loda 0 40
 inca 16
 ldci 4
 stoi
 loda 0 40
 inca 18
 ldci 1
 stoi
 loda 0 40
i 5020
 inca 24
 ldci 1
 stoi
 mst 3
 loda 0 28
 cup 2 l141
 loda 0 28
 stra 0 26
 mst 3
 ldoa 65
i 5030
 lao 43
 cup 4 l223
 mst 3
 cup 0 l31
 ujp l632
l631
 mst 3
 ldci 2
 cup 2 l26
l632
 ldoi 18
 ordi
i 5040
 lods 2 14
 ldc( 9 12 13)
 uni
 inn
 not
 fjp l633
 mst 3
 ldci 7
 cup 2 l26
 mst 2
i 5050
 lods 2 14
 ldc( 9 12 13)
 uni
 cup 6 l324
l633
 ldoi 18
 ldci 12
 neqi
 fjp l630
 ujp l634
l629
 ldoi 18
i 5060
 ldci 22
 equi
 fjp l635
 mst 3
 ldci 399
 cup 2 l26
 ldcn
 stra 0 24
l636
 mst 3
 cup 0 l31
i 5070
 ldoi 18
 ldci 0
 equi
 fjp l637
 lda 0 28
 ldci 26
 csp         new
 loda 0 28
 stra 0 40
 loda 0 40
i 5080
 lao 27
 mov 8
 loda 0 40
 inca 12
 ldcn
 stoa
 loda 0 40
 inca 14
 loda 0 24
 stoa
i 5090
 loda 0 40
 inca 20
 ldoi 85
 stoi
 loda 0 40
 inca 16
 ldci 5
 stoi
 loda 0 40
 inca 18
i 5100
 ldci 1
 stoi
 loda 0 40
 inca 24
 ldci 1
 stoi
 mst 3
 loda 0 28
 cup 2 l141
 loda 0 28
i 5110
 stra 0 24
 mst 3
 ldoa 65
 lao 43
 cup 4 l223
 mst 3
 cup 0 l31
l637
 ldoi 18
 ordi
 ldc( 12 16)
i 5120
 lods 2 14
 uni
 inn
 not
 fjp l638
 mst 3
 ldci 7
 cup 2 l26
 mst 2
 lods 2 14
i 5130
 ldc( 9 12 13)
 uni
 cup 6 l324
l638
 ldoi 18
 ldci 12
 neqi
 fjp l636
 ldoi 18
 ldci 16
 equi
i 5140
 fjp l639
 mst 3
 cup 0 l31
 ldoi 18
 ldci 0
 equi
 fjp l640
 mst 3
 ldc( 0)
 lda 0 28
i 5150
 cup 8 l163
 loda 0 28
 inda 12
 stra 0 30
 loda 0 30
 ldcn
 neqa
 fjp l641
 loda 0 30
 indi 3
i 5160
 ordi
 ldc( 0 1 2)
 inn
 not
 fjp l642
 mst 3
 ldci 120
 cup 2 l26
 ldcn
 stra 0 30
l642
l641
i 5170
 loda 0 24
 stra 0 22
l643
 loda 0 24
 ldcn
 neqa
 fjp l644
 loda 0 24
 inca 12
 loda 0 30
 stoa
i 5180
 loda 0 24
 stra 0 28
 loda 0 24
 inda 14
 stra 0 24
 ujp l643
l644
 loda 0 28
 inca 14
 loda 0 26
 stoa
i 5190
 loda 0 22
 stra 0 26
 mst 3
 cup 0 l31
 ujp l645
l640
 mst 3
 ldci 2
 cup 2 l26
l645
 ldoi 18
 ordi
i 5200
 lods 2 14
 ldc( 9 13)
 uni
 inn
 not
 fjp l646
 mst 3
 ldci 7
 cup 2 l26
 mst 2
i 5210
 lods 2 14
 ldc( 9 13)
 uni
 cup 6 l324
l646
 ujp l647
l639
 mst 3
 ldci 5
 cup 2 l26
l647
 ujp l648
l635
 ldoi 18
i 5220
 ldci 21
 equi
 fjp l649
 ldci 1
 stri 0 32
 mst 3
 cup 0 l31
 ujp l650
l649
 ldci 0
 stri 0 32
l650
i 5230
 ldcn
 stra 0 24
 ldci 0
 stri 0 38
l651
 ldoi 18
 ldci 0
 equi
 fjp l652
 lda 0 28
 ldci 24
i 5240
 csp         new
 loda 0 28
 stra 0 40
 loda 0 40
 lao 27
 mov 8
 loda 0 40
 inca 12
 ldcn
 stoa
i 5250
 loda 0 40
 inca 16
 ldci 2
 stoi
 loda 0 40
 inca 18
 lodi 0 32
 stoi
 loda 0 40
 inca 14
i 5260
 loda 0 24
 stoa
 loda 0 40
 inca 20
 ldoi 85
 stoi
 mst 3
 loda 0 28
 cup 2 l141
 loda 0 28
i 5270
 stra 0 24
 lodi 0 38
 ldci 1
 adi
 stri 0 38
 mst 3
 cup 0 l31
l652
 ldoi 18
 ordi
 ldc( 12 16)
i 5280
 lods 2 14
 uni
 inn
 not
 fjp l653
 mst 3
 ldci 7
 cup 2 l26
 mst 2
 lods 2 14
i 5290
 ldc( 9 12 13)
 uni
 cup 6 l324
l653
 ldoi 18
 ldci 12
 neqi
 strb 2 26
 lodb 2 26
 not
 fjp l654
i 5300
 mst 3
 cup 0 l31
l654
 lodb 2 26
 fjp l651
 ldoi 18
 ldci 16
 equi
 fjp l655
 mst 3
 cup 0 l31
i 5310
 ldoi 18
 ldci 0
 equi
 fjp l656
 mst 3
 ldc( 0)
 lda 0 28
 cup 8 l163
 loda 0 28
 inda 12
i 5320
 stra 0 30
 ldci 2
 stri 0 34
 loda 0 30
 ldcn
 neqa
 fjp l657
 lodi 0 32
 ldci 0
 equi
i 5330
 fjp l658
 loda 0 30
 indi 3
 ldci 3
 leqi
 fjp l659
 loda 0 30
 indi 1
 stri 0 34
 ujp l660
l659
i 5340
 loda 0 30
 indi 3
 ldci 6
 equi
 fjp l661
 mst 3
 ldci 121
 cup 2 l26
l661
l660
l658
l657
 mst 3
 ldoa 65
i 5350
 lda 0 34
 cup 4 l223
 loda 0 24
 stra 0 22
 mst 3
 ldoa 65
 lao 43
 cup 4 l223
 ldoi 43
 lodi 0 38
i 5360
 lodi 0 34
 mpi
 adi
 sroi 43
 ldoi 43
 stri 0 36
l662
 loda 0 24
 ldcn
 neqa
 fjp l663
i 5370
 loda 0 24
 stra 0 28
 loda 0 24
 stra 0 40
 loda 0 40
 inca 12
 loda 0 30
 stoa
 lodi 0 36
 lodi 0 34
i 5380
 sbi
 stri 0 36
 loda 0 40
 inca 22
 lodi 0 36
 stoi
 loda 0 24
 inda 14
 stra 0 24
 ujp l662
l663
i 5390
 loda 0 28
 inca 14
 loda 0 26
 stoa
 loda 0 22
 stra 0 26
 mst 3
 cup 0 l31
 ujp l664
l656
 mst 3
i 5400
 ldci 2
 cup 2 l26
l664
 ldoi 18
 ordi
 lods 2 14
 ldc( 9 13)
 uni
 inn
 not
 fjp l665
i 5410
 mst 3
 ldci 7
 cup 2 l26
 mst 2
 lods 2 14
 ldc( 9 13)
 uni
 cup 6 l324
l665
 ujp l666
l655
 mst 3
i 5420
 ldci 5
 cup 2 l26
l666
l648
l634
 ldoi 18
 ldci 13
 equi
 fjp l667
 mst 3
 cup 0 l31
 ldoi 18
 ordi
i 5430
 lods 2 14
 ldc( 0 21 22 24)
 uni
 inn
 not
 fjp l668
 mst 3
 ldci 7
 cup 2 l26
 mst 2
i 5440
 lods 2 14
 ldc( 0 9)
 uni
 cup 6 l324
l668
l667
 ujp l627
l628
 ldoi 18
 ldci 9
 equi
 fjp l669
 mst 3
i 5450
 cup 0 l31
 ldoi 18
 ordi
 lods 0 14
 lods 2 14
 uni
 inn
 not
 fjp l670
 mst 3
i 5460
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
 lods 2 14
 uni
 cup 6 l324
l670
 ujp l671
l669
 mst 3
 ldci 4
i 5470
 cup 2 l26
l671
 ldcn
 stra 0 22
l672
 loda 0 26
 ldcn
 neqa
 fjp l673
 loda 0 26
 stra 0 40
 loda 0 40
i 5480
 inda 14
 stra 0 24
 loda 0 40
 inca 14
 loda 0 22
 stoa
 loda 0 40
 indi 16
 ldci 2
 equi
i 5490
 fjp l674
 loda 0 40
 inda 12
 ldcn
 neqa
 fjp l675
 loda 0 40
 indi 18
 ldci 0
 equi
i 5500
 loda 0 40
 inda 12
 indi 3
 ldci 3
 grti
 and
 fjp l676
 mst 3
 loda 0 40
 inda 12
i 5510
 lao 43
 cup 4 l223
 loda 0 40
 inca 22
 ldoi 43
 stoi
 ldoi 43
 loda 0 40
 inda 12
 indi 1
i 5520
 adi
 sroi 43
l676
l675
l674
 loda 0 26
 stra 0 22
 loda 0 24
 stra 0 26
 ujp l672
l673
 loda 0 20
 loda 0 22
 stoa
i 5530
 ujp l677
l624
 loda 0 20
 ldcn
 stoa
l677
 retp
l621=42
l622=302
l619
 ent 1 l678
 ent 2 l679
 ldoi 43
 stri 0 29
 ldci 14
i 5540
 sroi 43
 ldcb 0
 strb 0 24
 ldoi 18
 ldci 0
 equi
 fjp l680
 mst 2
 lao 91
 ldoi 87
i 5550
 ixa 10
 inda 0
 lda 0 20
 cup 4 l153
 loda 0 20
 ldcn
 neqa
 fjp l681
 loda 0 20
 indi 16
i 5560
 ldci 4
 equi
 fjp l682
 loda 0 20
 indb 27
 lodi 0 14
 ldci 24
 equi
 and
 loda 0 20
i 5570
 indi 24
 ldci 0
 equi
 and
 strb 0 24
 ujp l683
l682
 loda 0 20
 indi 16
 ldci 5
 equi
i 5580
 fjp l684
 loda 0 20
 indb 27
 lodi 0 14
 ldci 22
 equi
 and
 loda 0 20
 indi 24
 ldci 0
i 5590
 equi
 and
 strb 0 24
 ujp l685
l684
 ldcb 0
 strb 0 24
l685
l683
 lodb 0 24
 not
 fjp l686
 mst 2
i 5600
 ldci 160
 cup 2 l26
l686
l681
 lodb 0 24
 not
 fjp l687
 lodi 0 14
 ldci 24
 equi
 fjp l688
 lda 0 20
i 5610
 ldci 28
 csp         new
 ujp l689
l688
 lda 0 20
 ldci 28
 csp         new
l689
 loda 0 20
 stra 0 35
 loda 0 35
 lao 27
i 5620
 mov 8
 loda 0 35
 inca 12
 ldcn
 stoa
 loda 0 35
 inca 26
 ldcb 0
 stob
 loda 0 35
i 5630
 inca 20
 ldoi 85
 stoi
 mst 2
 lda 0 31
 cup 2 l320
 loda 0 35
 inca 18
 ldci 1
 stoi
i 5640
 loda 0 35
 inca 24
 ldci 0
 stoi
 loda 0 35
 inca 22
 lodi 0 31
 stoi
 lodi 0 14
 ldci 24
i 5650
 equi
 fjp l690
 loda 0 35
 inca 16
 ldci 4
 stoi
 ujp l691
l690
 loda 0 35
 inca 16
 ldci 5
i 5660
 stoi
l691
 mst 2
 loda 0 20
 cup 2 l141
 ujp l692
l687
 loda 0 20
 inda 14
 stra 0 18
l693
 loda 0 18
 ldcn
i 5670
 neqa
 fjp l694
 loda 0 18
 stra 0 35
 loda 0 35
 indi 16
 ldci 2
 equi
 fjp l695
 loda 0 35
i 5680
 inda 12
 ldcn
 neqa
 fjp l696
 loda 0 35
 indi 22
 loda 0 35
 inda 12
 indi 1
 adi
i 5690
 stri 0 27
 lodi 0 27
 ldoi 43
 grti
 fjp l697
 lodi 0 27
 sroi 43
l697
l696
l695
 loda 0 18
 inda 14
 stra 0 18
i 5700
 ujp l693
l694
l692
 mst 2
 cup 0 l31
 ujp l698
l680
 mst 2
 ldci 2
 cup 2 l26
 ldoa 69
 stra 0 20
l698
 ldoi 85
i 5710
 stri 0 16
 ldoi 87
 stri 0 25
 ldoi 85
 ldci 10
 lesi
 fjp l699
 ldoi 85
 ldci 1
 adi
i 5720
 sroi 85
 ujp l700
l699
 mst 2
 ldci 251
 cup 2 l26
l700
 ldoi 87
 ldci 20
 lesi
 fjp l701
 ldoi 87
i 5730
 ldci 1
 adi
 sroi 87
 lao 91
 ldoi 87
 ixa 10
 stra 0 35
 lodb 0 24
 fjp l702
 loda 0 35
i 5740
 loda 0 20
 inda 14
 stoa
 ujp l703
l702
 loda 0 35
 ldcn
 stoa
l703
 loda 0 35
 inca 2
 ldcn
i 5750
 stoa
 loda 0 35
 inca 4
 ldci 0
 stoi
 ujp l704
l701
 mst 2
 ldci 250
 cup 2 l26
l704
 lodi 0 14
i 5760
 ldci 24
 equi
 fjp l705
 mst 0
 ldc( 13)
 lda 0 18
 cup 8 l620
 lodb 0 24
 not
 fjp l706
i 5770
 loda 0 20
 inca 14
 loda 0 18
 stoa
l706
 ujp l707
l705
 mst 0
 ldc( 13 16)
 lda 0 18
 cup 8 l620
 lodb 0 24
i 5780
 not
 fjp l708
 loda 0 20
 inca 14
 loda 0 18
 stoa
l708
 ldoi 18
 ldci 16
 equi
 fjp l709
i 5790
 mst 2
 cup 0 l31
 ldoi 18
 ldci 0
 equi
 fjp l710
 lodb 0 24
 fjp l711
 mst 2
 ldci 122
i 5800
 cup 2 l26
l711
 mst 2
 ldc( 0)
 lda 0 18
 cup 8 l163
 loda 0 18
 inda 12
 stra 0 22
 loda 0 20
 inca 12
i 5810
 loda 0 22
 stoa
 loda 0 22
 ldcn
 neqa
 fjp l712
 loda 0 22
 indi 3
 ordi
 ldc( 0 1 2)
i 5820
 inn
 not
 fjp l713
 mst 2
 ldci 120
 cup 2 l26
 loda 0 20
 inca 12
 ldcn
 stoa
l713
l712
i 5830
 mst 2
 cup 0 l31
 ujp l714
l710
 mst 2
 ldci 2
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 13)
 uni
i 5840
 cup 6 l324
l714
 ujp l715
l709
 lodb 0 24
 not
 fjp l716
 mst 2
 ldci 123
 cup 2 l26
l716
l715
l707
 ldoi 18
 ldci 13
i 5850
 equi
 fjp l717
 mst 2
 cup 0 l31
 ujp l718
l717
 mst 2
 ldci 14
 cup 2 l26
l718
 ldoi 18
 ldci 30
i 5860
 equi
 fjp l719
 lodb 0 24
 fjp l720
 mst 2
 ldci 161
 cup 2 l26
 ujp l721
l720
 loda 0 20
 inca 27
i 5870
 ldcb 1
 stob
l721
 mst 2
 cup 0 l31
 ldoi 18
 ldci 13
 equi
 fjp l722
 mst 2
 cup 0 l31
i 5880
 ujp l723
l722
 mst 2
 ldci 14
 cup 2 l26
l723
 ldoi 18
 ordi
 lods 1 14
 inn
 not
 fjp l724
i 5890
 mst 2
 ldci 6
 cup 2 l26
 mst 1
 lods 1 14
 cup 6 l324
l724
 ujp l725
l719
 loda 0 20
 inca 27
 ldcb 0
i 5900
 stob
 mst 2
 lda 0 33
 cup 2 l3
l726
 mst 2
 lods 1 14
 ldci 13
 loda 0 20
 cup 10 l323
 ldoi 18
i 5910
 ldci 13
 equi
 fjp l727
 ldob 47
 fjp l728
 mst 2
 ldcb 0
 cup 1 l226
l728
 mst 2
 cup 0 l31
i 5920
 ldoi 18
 ordi
 ldc( 22 24 31)
 inn
 not
 fjp l729
 mst 2
 ldci 6
 cup 2 l26
 mst 1
i 5930
 lods 1 14
 cup 6 l324
l729
 ujp l730
l727
 mst 2
 ldci 14
 cup 2 l26
l730
 ldoi 18
 ordi
 ldc( 22 24 31)
 inn
i 5940
 lao 14
 eof
 ior
 fjp l726
 mst 2
 loda 0 33
 cup 2 l6
l725
 lodi 0 16
 sroi 85
 lodi 0 25
i 5950
 sroi 87
 lodi 0 29
 sroi 43
 retp
l678=37
l679=218
l732
 ent 1 l733
 ent 2 l734
 lodi 1 838
 lao 2991
 lodi 0 14
 ixa 2
i 5960
 indi 0
 ldci 6
 mpi
 adi
 stri 1 838
 lodi 1 838
 lodi 1 836
 grti
 fjp l735
 lodi 1 838
i 5970
 stri 1 836
l735
 retp
l733=16
l734=32
l736
 ent 1 l737
 ent 2 l738
 ldoi 41
 ldci 10
 mod
 ldci 0
 equi
 fjp l739
i 5980
 ldcc 'i'
 ldci 1
 lda 3 17
 csp         wrc
 ldoi 41
 ldci 5
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
l739
i 5990
 retp
l737=14
l738=32
l740
 ent 1 l741
 ent 2 l742
 ldob 48
 fjp l743
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
i 6000
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 lda 3 17
 csp         wln
l743
 ldoi 41
 ldci 1
 adi
 sroi 41
i 6010
 mst 1
 lodi 0 14
 cup 2 l732
 retp
l741=16
l742=38
l744
 ent 1 l745
 ent 2 l746
 ldob 48
 fjp l747
 mst 1
 cup 0 l736
i 6020
 lao 2655
 lodi 0 14
 ixa 4
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 lodi 0 14
 ldci 30
 equi
i 6030
 fjp l748
 lao 2899
 lodi 0 16
 deci 1
 ixa 4
 ldci 12
 ldci 4
 lda 3 17
 csp         wrs
 lda 3 17
i 6040
 csp         wln
 lodi 1 838
 lao 3113
 lodi 0 16
 deci 1
 ixa 2
 indi 0
 ldci 6
 mpi
 adi
i 6050
 stri 1 838
 lodi 1 838
 lodi 1 836
 grti
 fjp l749
 lodi 1 838
 stri 1 836
l749
 ujp l750
l748
 lodi 0 14
 ldci 38
i 6060
 equi
 fjp l751
 ldcc '''
 ldci 1
 lda 3 17
 csp         wrc
 lda 1 30
 lodi 0 16
 deci 1
 ixa 2
i 6070
 inda 0
 stra 0 20
 ldci 1
 stri 0 18
 loda 0 20
 indi 2
 stri 0 22
l752
 lodi 0 18
 lodi 0 22
 leqi
i 6080
 fjp l753
 loda 0 20
 inca 4
 lodi 0 18
 deci 1
 ixa 1
 indc 0
 ldci 1
 lda 3 17
 csp         wrc
i 6090
 lodi 0 18
 inci 1
 stri 0 18
 ujp l752
l753
 ldcc '''
 ldci 1
 lda 3 17
 csp         wrc
 lda 3 17
 csp         wln
i 6100
 ujp l754
l751
 lodi 0 14
 ldci 42
 equi
 fjp l755
 lodi 0 16
 chr
 ldci 1
 lda 3 17
 csp         wrc
i 6110
 lda 3 17
 csp         wln
 ujp l756
l755
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 16
 ldci 1
 lda 3 17
i 6120
 csp         wri
 lda 3 17
 csp         wln
l756
l754
 mst 1
 lodi 0 14
 cup 2 l732
l750
l747
 ldoi 41
 ldci 1
 adi
 sroi 41
i 6130
 retp
l745=24
l746=38
l757
 ent 1 l758
 ent 2 l759
 ldob 48
 fjp l760
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
i 6140
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 lodi 0 14
 ujp l761
l763
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
i 6150
 lodi 0 16
 ldci 1
 lda 3 17
 csp         wri
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 18
 ldci 1
i 6160
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
 ujp l762
l764
 lodi 0 16
 chr
 ldci 1
 lda 3 17
 csp         wrc
i 6170
 lodi 0 16
 chr
 ldcc 'm'
 equc
 fjp l765
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 18
i 6180
 ldci 1
 lda 3 17
 csp         wri
l765
 lda 3 17
 csp         wln
 ujp l762
l766
 lodi 0 16
 ujp l767
l769
 lca'i '
 ldci 2
i 6190
 ldci 2
 lda 3 17
 csp         wrs
 lodi 0 18
 ldci 1
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
 ujp l768
l770
i 6200
 lca'r '
 ldci 2
 ldci 2
 lda 3 17
 csp         wrs
 lda 1 30
 lodi 0 18
 deci 1
 ixa 2
 inda 0
i 6210
 stra 0 22
 ldci 1
 stri 0 20
 ldci 64
 stri 0 24
l771
 lodi 0 20
 lodi 0 24
 leqi
 fjp l772
 loda 0 22
i 6220
 inca 2
 lodi 0 20
 deci 1
 ixa 1
 indc 0
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 20
 inci 1
i 6230
 stri 0 20
 ujp l771
l772
 lda 3 17
 csp         wln
 ujp l768
l773
 lca'b '
 ldci 2
 ldci 2
 lda 3 17
 csp         wrs
i 6240
 lodi 0 18
 ldci 1
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
 ujp l768
l774
 ldcc 'n'
 ldci 1
 lda 3 17
i 6250
 csp         wrc
 lda 3 17
 csp         wln
 ujp l768
l775
 lca'c ''
 ldci 3
 ldci 3
 lda 3 17
 csp         wrs
 lodi 0 18
i 6260
 chr
 ldci 1
 lda 3 17
 csp         wrc
 ldcc '''
 ldci 1
 lda 3 17
 csp         wrc
 lda 3 17
 csp         wln
i 6270
 ujp l768
l776
 ldcc '('
 ldci 1
 lda 3 17
 csp         wrc
 lda 1 30
 lodi 0 18
 deci 1
 ixa 2
 inda 0
i 6280
 stra 0 22
 ldci 0
 stri 0 20
 ldci 47
 stri 0 24
l777
 lodi 0 20
 lodi 0 24
 leqi
 fjp l778
 lodi 0 20
i 6290
 loda 0 22
 inds 2
 inn
 fjp l779
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 20
 ldci 1
i 6300
 lda 3 17
 csp         wri
l779
 lodi 0 20
 inci 1
 stri 0 20
 ujp l777
l778
 ldcc ')'
 ldci 1
 lda 3 17
 csp         wrc
i 6310
 lda 3 17
 csp         wln
 ujp l768
l767
 chki 1 6
 ldci 1
 sbi
 xjp l780
l780
 ujp l769
 ujp l770
 ujp l773
i 6320
 ujp l774
 ujp l776
 ujp l775
l768
 ujp l762
l761
 chki 45 56
 ldci 45
 sbi
 xjp l781
l781
 ujp l763
 ujc
i 6330
 ujp l764
 ujp l764
 ujp l764
 ujp l763
 ujp l766
 ujp l764
 ujp l764
 ujp l763
 ujp l764
 ujp l763
l762
l760
i 6340
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
 lodi 0 14
 cup 2 l732
 retp
l758=26
l759=50
l782
 ent 1 l783
 ent 2 l784
i 6350
 loda 0 14
 ldcn
 neqa
 fjp l785
 loda 0 14
 stra 0 16
 loda 0 16
 indi 3
 ordi
 ujp l786
l788
i 6360
 loda 0 14
 ldoa 63
 equa
 fjp l789
 ldcc 'i'
 ldci 1
 lda 3 17
 csp         wrc
 ujp l790
l789
 loda 0 14
i 6370
 ldoa 57
 equa
 fjp l791
 ldcc 'b'
 ldci 1
 lda 3 17
 csp         wrc
 ujp l792
l791
 loda 0 14
 ldoa 59
i 6380
 equa
 fjp l793
 ldcc 'c'
 ldci 1
 lda 3 17
 csp         wrc
 ujp l794
l793
 loda 0 16
 indi 5
 ldci 1
i 6390
 equi
 fjp l795
 ldcc 'i'
 ldci 1
 lda 3 17
 csp         wrc
 ujp l796
l795
 ldcc 'r'
 ldci 1
 lda 3 17
i 6400
 csp         wrc
l796
l794
l792
l790
 ujp l787
l797
 mst 1
 loda 0 16
 inda 5
 cup 2 l782
 ujp l787
l798
 ldcc 'a'
 ldci 1
 lda 3 17
i 6410
 csp         wrc
 ujp l787
l799
 ldcc 's'
 ldci 1
 lda 3 17
 csp         wrc
 ujp l787
l800
 ldcc 'm'
 ldci 1
 lda 3 17
i 6420
 csp         wrc
 ujp l787
l801
 mst 3
 ldci 500
 cup 2 l26
 ujp l787
l786
 chki 0 8
 ldci 0
 sbi
 xjp l802
l802
i 6430
 ujp l788
 ujp l797
 ujp l798
 ujp l799
 ujp l800
 ujp l800
 ujp l801
 ujp l801
 ujp l801
l787
l785
 retp
l783=18
l784=44
l803
i 6440
 ent 1 l804
 ent 2 l805
 ldob 48
 fjp l806
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
 ldci 4
i 6450
 ldci 4
 lda 3 17
 csp         wrs
 mst 1
 loda 0 16
 cup 2 l782
 lda 3 17
 csp         wln
l806
 ldoi 41
 ldci 1
i 6460
 adi
 sroi 41
 mst 1
 lodi 0 14
 cup 2 l732
 retp
l804=18
l805=38
l807
 ent 1 l808
 ent 2 l809
 ldob 48
 fjp l810
i 6470
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 mst 1
i 6480
 loda 0 18
 cup 2 l782
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 16
 ldci 1
 lda 3 17
 csp         wri
i 6490
 lda 3 17
 csp         wln
l810
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
 lodi 0 14
 cup 2 l732
 retp
l808=20
l809=38
l811
i 6500
 ent 1 l812
 ent 2 l813
 ldob 48
 fjp l814
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
 ldci 4
i 6510
 ldci 4
 lda 3 17
 csp         wrs
 mst 1
 loda 0 20
 cup 2 l782
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
i 6520
 lodi 0 16
 ldci 1
 lda 3 17
 csp         wri
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
 lodi 0 18
 ldci 1
i 6530
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
l814
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
 lodi 0 14
i 6540
 cup 2 l732
 retp
l812=22
l813=38
l815
 ent 1 l816
 ent 2 l817
 ldoa 343
 ldcn
 neqa
 fjp l818
 ldoi 345
 ordi
i 6550
 ujp l819
l821
 ldoa 343
 indi 3
 ldci 0
 equi
 ldoa 343
 ldoa 61
 neqa
 and
 fjp l822
i 6560
 ldoa 343
 ldoa 57
 equa
 fjp l823
 mst 1
 ldci 51
 ldci 3
 ldoi 348
 cup 6 l757
 ujp l824
l823
i 6570
 ldoa 343
 ldoa 59
 equa
 fjp l825
 mst 1
 ldci 51
 ldci 6
 ldoi 348
 cup 6 l757
 ujp l826
l825
i 6580
 mst 1
 ldci 51
 ldci 1
 ldoi 348
 cup 6 l757
l826
l824
 ujp l827
l822
 ldoa 343
 ldoa 55
 equa
 fjp l828
i 6590
 mst 1
 ldci 51
 ldci 4
 ldci 0
 cup 6 l757
 ujp l829
l828
 lodi 1 830
 ldci 400
 geqi
 fjp l830
i 6600
 mst 3
 ldci 254
 cup 2 l26
 ujp l831
l830
 lodi 1 830
 ldci 1
 adi
 stri 1 830
 lda 1 30
 lodi 1 830
i 6610
 deci 1
 ixa 2
 ldoa 348
 stoa
 ldoa 343
 ldoa 61
 equa
 fjp l832
 mst 1
 ldci 51
i 6620
 ldci 2
 lodi 1 830
 cup 6 l757
 ujp l833
l832
 mst 1
 ldci 51
 ldci 5
 lodi 1 830
 cup 6 l757
l833
l831
l829
l827
 ujp l820
l834
i 6630
 ldoi 347
 ordi
 ujp l835
l837
 ldoi 349
 ldci 1
 leqi
 fjp l838
 mst 1
 ldci 39
 ldoi 351
i 6640
 ldoa 343
 cup 6 l807
 ujp l839
l838
 mst 1
 ldci 54
 ldoi 85
 ldoi 349
 sbi
 ldoi 351
 ldoa 343
i 6650
 cup 8 l811
l839
 ujp l836
l840
 mst 1
 ldci 35
 ldoi 349
 ldoa 343
 cup 6 l807
 ujp l836
l841
 mst 3
 ldci 400
i 6660
 cup 2 l26
 ujp l836
l835
 chki 0 2
 ldci 0
 sbi
 xjp l842
l842
 ujp l837
 ujp l840
 ujp l841
l836
 ujp l820
l843
i 6670
 ujp l820
l819
 chki 0 2
 ldci 0
 sbi
 xjp l844
l844
 ujp l821
 ujp l834
 ujp l843
l820
 ldci 2
 sroi 345
l818
i 6680
 retp
l816=14
l817=212
l845
 ent 1 l846
 ent 2 l847
 loda 0 14
 stra 0 16
 loda 0 16
 inda 0
 ldcn
 neqa
 fjp l848
i 6690
 loda 0 16
 indi 4
 ordi
 ujp l849
l851
 loda 0 16
 indi 6
 ldci 1
 leqi
 fjp l852
 mst 1
i 6700
 ldci 43
 loda 0 16
 indi 8
 loda 0 16
 inda 0
 cup 6 l807
 ujp l853
l852
 mst 1
 ldci 56
 ldoi 85
i 6710
 loda 0 16
 indi 6
 sbi
 loda 0 16
 indi 8
 loda 0 16
 inda 0
 cup 8 l811
l853
 ujp l850
l854
 loda 0 16
i 6720
 indi 6
 ldci 0
 neqi
 fjp l855
 mst 3
 ldci 400
 cup 2 l26
 ujp l856
l855
 mst 1
 ldci 26
i 6730
 loda 0 16
 inda 0
 cup 4 l803
l856
 ujp l850
l857
 mst 3
 ldci 400
 cup 2 l26
 ujp l850
l849
 chki 0 2
 ldci 0
i 6740
 sbi
 xjp l858
l858
 ujp l851
 ujp l854
 ujp l857
l850
l848
 retp
l846=18
l847=92
l859
 ent 1 l860
 ent 2 l861
 ldoa 343
 ldcn
i 6750
 neqa
 fjp l862
 ldoi 345
 ordi
 ujp l863
l865
 mst 2
 ldoa 343
 cup 2 l397
 fjp l866
 lodi 1 830
i 6760
 ldci 400
 geqi
 fjp l867
 mst 3
 ldci 254
 cup 2 l26
 ujp l868
l867
 lodi 1 830
 ldci 1
 adi
i 6770
 stri 1 830
 lda 1 30
 lodi 1 830
 deci 1
 ixa 2
 ldoa 348
 stoa
 mst 1
 ldci 38
 lodi 1 830
i 6780
 cup 4 l744
l868
 ujp l869
l866
 mst 3
 ldci 400
 cup 2 l26
l869
 ujp l864
l870
 ldoi 347
 ordi
 ujp l871
l873
 ldoi 349
i 6790
 ldci 1
 leqi
 fjp l874
 mst 1
 ldci 37
 ldoi 351
 cup 4 l744
 ujp l875
l874
 mst 1
 ldci 50
i 6800
 ldoi 85
 ldoi 349
 sbi
 ldoi 351
 cup 6 l757
l875
 ujp l872
l876
 ldoi 349
 ldci 0
 neqi
 fjp l877
i 6810
 mst 1
 ldci 34
 ldoi 349
 ldoa 55
 cup 6 l807
l877
 ujp l872
l878
 mst 3
 ldci 400
 cup 2 l26
 ujp l872
l871
i 6820
 chki 0 2
 ldci 0
 sbi
 xjp l879
l879
 ujp l873
 ujp l876
 ujp l878
l872
 ujp l864
l880
 mst 3
 ldci 400
i 6830
 cup 2 l26
 ujp l864
l863
 chki 0 2
 ldci 0
 sbi
 xjp l881
l881
 ujp l865
 ujp l870
 ujp l880
l864
 ldci 1
i 6840
 sroi 345
 ldci 1
 sroi 347
 ldci 0
 sroi 349
l862
 retp
l860=14
l861=110
l882
 ent 1 l883
 ent 2 l884
 mst 1
 cup 0 l815
i 6850
 ldoa 343
 ldcn
 neqa
 fjp l885
 ldoa 343
 ldoa 57
 neqa
 fjp l886
 mst 3
 ldci 144
i 6860
 cup 2 l26
l886
l885
 ldob 48
 fjp l887
 mst 1
 cup 0 l736
 lao 2655
 ldci 33
 ixa 4
 ldci 4
 ldci 4
i 6870
 lda 3 17
 csp         wrs
 lca' l'
 ldci 2
 ldci 2
 lda 3 17
 csp         wrs
 lodi 0 14
 ldci 1
 lda 3 17
i 6880
 csp         wri
 lda 3 17
 csp         wln
l887
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
 ldci 33
 cup 2 l732
i 6890
 retp
l883=16
l884=44
l888
 ent 1 l889
 ent 2 l890
 ldob 48
 fjp l891
 mst 1
 cup 0 l736
 lao 2655
 lodi 0 14
 ixa 4
i 6900
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 lca' l'
 ldci 2
 ldci 2
 lda 3 17
 csp         wrs
 lodi 0 16
i 6910
 ldci 1
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
l891
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
i 6920
 lodi 0 14
 cup 2 l732
 retp
l889=18
l890=38
l892
 ent 1 l893
 ent 2 l894
 ldob 48
 fjp l895
 mst 1
 cup 0 l736
 lao 2655
i 6930
 lodi 0 14
 ixa 4
 ldci 4
 ldci 4
 lda 3 17
 csp         wrs
 ldcc ' '
 ldci 1
 lda 3 17
 csp         wrc
i 6940
 lodi 0 16
 ldci 1
 lda 3 17
 csp         wri
 lca' l'
 ldci 2
 ldci 2
 lda 3 17
 csp         wrs
 lodi 0 18
i 6950
 ldci 1
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
l895
 ldoi 41
 ldci 1
 adi
 sroi 41
 mst 1
i 6960
 lodi 0 14
 cup 2 l732
 retp
l893=20
l894=38
l896
 ent 1 l897
 ent 2 l898
 loda 0 14
 ldcn
 neqa
 fjp l899
 loda 0 14
i 6970
 ldoa 63
 neqa
 fjp l900
 loda 0 14
 ldoa 61
 neqa
 fjp l901
 loda 0 14
 indi 3
 ldci 1
i 6980
 leqi
 fjp l902
 mst 3
 loda 0 14
 lda 0 18
 lda 0 16
 cup 6 l189
 mst 1
 ldci 45
 lodi 0 18
i 6990
 lodi 0 16
 loda 0 14
 cup 8 l811
l902
l901
l900
l899
 retp
l897=20
l898=56
l903
 ent 1 l904
 ent 2 l905
 ldob 48
 fjp l906
 ldcc 'l'
 ldci 1
i 7000
 lda 3 17
 csp         wrc
 lodi 0 14
 ldci 1
 lda 3 17
 csp         wri
 lda 3 17
 csp         wln
l906
 retp
l904=16
l905=32
l910
 ent 1 l911
i 7010
 ent 2 l912
 loda 0 20
 stra 0 40
 loda 0 40
 inda 12
 sroa 343
 ldci 1
 sroi 345
 loda 0 40
 indi 16
i 7020
 ordi
 ujp l913
l915
 loda 0 40
 indi 18
 ldci 0
 equi
 fjp l916
 ldci 0
 sroi 347
 loda 0 40
i 7030
 indi 20
 sroi 349
 loda 0 40
 indi 22
 sroi 351
 ujp l917
l916
 mst 2
 ldci 54
 ldoi 85
 loda 0 40
i 7040
 indi 20
 sbi
 loda 0 40
 indi 22
 ldoa 55
 cup 8 l811
 ldci 1
 sroi 347
 ldci 0
 sroi 349
l917
i 7050
 ujp l914
l918
 lao 91
 ldoi 89
 ixa 10
 stra 0 42
 loda 0 42
 indi 4
 ldci 1
 equi
 fjp l919
i 7060
 ldci 0
 sroi 347
 loda 0 42
 indi 6
 sroi 349
 loda 0 42
 indi 8
 loda 0 40
 indi 18
 adi
i 7070
 sroi 351
 ujp l920
l919
 ldoi 85
 ldci 1
 equi
 fjp l921
 mst 2
 ldci 39
 loda 0 42
 indi 6
i 7080
 ldoa 55
 cup 6 l807
 ujp l922
l921
 mst 2
 ldci 54
 ldci 0
 loda 0 42
 indi 6
 ldoa 55
 cup 8 l811
l922
i 7090
 ldci 1
 sroi 347
 loda 0 40
 indi 18
 sroi 349
l920
 ujp l914
l923
 loda 0 40
 indi 18
 ldci 0
 equi
i 7100
 fjp l924
 mst 4
 ldci 150
 cup 2 l26
 ldcn
 sroa 343
 ujp l925
l924
 loda 0 40
 indi 24
 ldci 1
i 7110
 equi
 fjp l926
 mst 4
 ldci 151
 cup 2 l26
 ujp l927
l926
 loda 0 40
 indi 20
 ldci 1
 adi
i 7120
 ldoi 85
 neqi
 loda 3 22
 loda 0 20
 neqa
 ior
 fjp l928
 mst 4
 ldci 177
 cup 2 l26
l928
l927
i 7130
 ldci 0
 sroi 347
 loda 0 40
 indi 20
 ldci 1
 adi
 sroi 349
 ldci 0
 sroi 351
l925
 ujp l914
l913
i 7140
 chki 2 5
 ldci 2
 sbi
 xjp l929
l929
 ujp l915
 ujp l918
 ujc
 ujp l923
l914
 ldoi 18
 ordi
i 7150
 ldos 371
 lods 0 14
 uni
 inn
 not
 fjp l930
 mst 4
 ldci 59
 cup 2 l26
 mst 3
i 7160
 ldos 371
 lods 0 14
 uni
 cup 6 l324
l930
l931
 ldoi 18
 ordi
 ldos 371
 inn
 fjp l932
 ldoi 18
i 7170
 ldci 10
 equi
 fjp l933
l934
 lda 0 22
 lao 343
 mov 10
 loda 0 22
 ldcn
 neqa
 fjp l935
i 7180
 loda 0 22
 indi 3
 ldci 4
 neqi
 fjp l936
 mst 4
 ldci 138
 cup 2 l26
 ldcn
 stra 0 22
l936
l935
i 7190
 mst 2
 cup 0 l859
 mst 4
 cup 0 l31
 mst 1
 lods 0 14
 ldc( 11 12)
 uni
 cup 6 l909
 mst 2
i 7200
 cup 0 l815
 ldoa 343
 ldcn
 neqa
 fjp l937
 ldoa 343
 indi 3
 ldci 0
 neqi
 fjp l938
i 7210
 mst 4
 ldci 113
 cup 2 l26
 ujp l939
l938
 mst 3
 ldoa 343
 ldoa 63
 cup 4 l368
 not
 fjp l940
i 7220
 mst 2
 ldci 58
 ldoa 343
 cup 4 l803
l940
l939
l937
 loda 0 22
 ldcn
 neqa
 fjp l941
 loda 0 22
 stra 0 40
i 7230
 mst 3
 loda 0 40
 inda 5
 ldoa 343
 cup 4 l368
 fjp l942
 loda 0 40
 inda 5
 ldcn
 neqa
i 7240
 fjp l943
 mst 4
 loda 0 40
 inda 5
 lda 0 38
 lda 0 36
 cup 6 l189
 ldob 52
 fjp l944
 mst 2
i 7250
 ldci 45
 lodi 0 38
 lodi 0 36
 ldoa 63
 cup 8 l811
l944
 lodi 0 38
 ldci 0
 grti
 fjp l945
 mst 2
i 7260
 ldci 31
 lodi 0 38
 ldoa 63
 cup 6 l807
 ujp l946
l945
 lodi 0 38
 ldci 0
 lesi
 fjp l947
 mst 2
i 7270
 ldci 34
 lodi 0 38
 ngi
 ldoa 63
 cup 6 l807
l947
l946
l943
 ujp l948
l942
 mst 4
 ldci 139
 cup 2 l26
l948
 loda 0 40
i 7280
 inda 7
 sroa 343
 ldci 1
 sroi 345
 ldci 1
 sroi 347
 ldci 0
 sroi 349
 ldoa 343
 ldcn
i 7290
 neqa
 fjp l949
 ldoa 343
 indi 1
 stri 0 34
 mst 4
 ldoa 343
 lda 0 34
 cup 4 l223
 mst 2
i 7300
 ldci 36
 lodi 0 34
 cup 4 l744
l949
l941
 ldoi 18
 ldci 12
 neqi
 fjp l934
 ldoi 18
 ldci 11
 equi
i 7310
 fjp l950
 mst 4
 cup 0 l31
 ujp l951
l950
 mst 4
 ldci 12
 cup 2 l26
l951
 ujp l952
l933
 ldoi 18
 ldci 14
i 7320
 equi
 fjp l953
 ldoa 343
 ldcn
 neqa
 fjp l954
 ldoa 343
 indi 3
 ldci 5
 neqi
i 7330
 fjp l955
 mst 4
 ldci 140
 cup 2 l26
 ldcn
 sroa 343
l955
l954
 mst 4
 cup 0 l31
 ldoi 18
 ldci 0
i 7340
 equi
 fjp l956
 ldoa 343
 ldcn
 neqa
 fjp l957
 mst 4
 ldoa 343
 inda 5
 lda 0 32
i 7350
 cup 4 l153
 loda 0 32
 ldcn
 equa
 fjp l958
 mst 4
 ldci 152
 cup 2 l26
 ldcn
 sroa 343
i 7360
 ujp l959
l958
 loda 0 32
 stra 0 40
 loda 0 40
 inda 12
 sroa 343
 ldoi 347
 ordi
 ujp l960
l962
 ldoi 351
i 7370
 loda 0 40
 indi 18
 adi
 sroi 351
 ujp l961
l963
 ldoi 349
 loda 0 40
 indi 18
 adi
 sroi 349
i 7380
 ujp l961
l964
 mst 4
 ldci 400
 cup 2 l26
 ujp l961
l960
 chki 0 2
 ldci 0
 sbi
 xjp l965
l965
 ujp l962
i 7390
 ujp l963
 ujp l964
l961
l959
l957
 mst 4
 cup 0 l31
 ujp l966
l956
 mst 4
 ldci 2
 cup 2 l26
l966
 ujp l967
l953
 ldoa 343
i 7400
 ldcn
 neqa
 fjp l968
 ldoa 343
 stra 0 40
 loda 0 40
 indi 3
 ldci 2
 equi
 fjp l969
i 7410
 mst 2
 cup 0 l815
 loda 0 40
 inda 5
 sroa 343
 ldob 52
 fjp l970
 mst 2
 ldci 45
 ldci 1
i 7420
 ldci 32767
 ldoa 55
 cup 8 l811
l970
 ldci 1
 sroi 345
 ldci 1
 sroi 347
 ldci 0
 sroi 349
 ujp l971
l969
i 7430
 loda 0 40
 indi 3
 ldci 6
 equi
 fjp l972
 loda 0 40
 inda 5
 sroa 343
 ujp l973
l972
 mst 4
i 7440
 ldci 141
 cup 2 l26
l973
l971
l968
 mst 4
 cup 0 l31
l967
l952
 ldoi 18
 ordi
 lods 0 14
 ldos 371
 uni
 inn
i 7450
 not
 fjp l974
 mst 4
 ldci 6
 cup 2 l26
 mst 3
 lods 0 14
 ldos 371
 uni
 cup 6 l324
l974
i 7460
 ujp l931
l932
 retp
l911=44
l912=350
l976
 ent 1 l977
 ent 2 l978
 ldoi 18
 ldci 0
 equi
 fjp l979
 mst 5
 ldc( 2 3)
i 7470
 lda 0 20
 cup 8 l163
 mst 5
 cup 0 l31
 ujp l980
l979
 mst 5
 ldci 2
 cup 2 l26
 ldoa 75
 stra 0 20
l980
i 7480
 mst 2
 lods 0 14
 loda 0 20
 cup 8 l910
 retp
l977=22
l978=44
l981
 ent 1 l982
 ent 2 l983
 mst 1
 lods 1 14
 ldc( 9)
i 7490
 uni
 cup 6 l976
 mst 3
 cup 0 l859
 ldoa 343
 ldcn
 neqa
 fjp l984
 ldoa 343
 indi 3
i 7500
 ldci 6
 neqi
 fjp l985
 mst 5
 ldci 116
 cup 2 l26
l985
l984
 lodi 1 22
 ldci 2
 leqi
 fjp l986
i 7510
 mst 3
 ldci 30
 lodi 1 22
 cup 4 l744
 ujp l987
l986
 mst 5
 ldci 399
 cup 2 l26
l987
 retp
l982=14
l983=44
l988
 ent 1 l989
i 7520
 ent 2 l990
 ldci 1
 stri 0 14
 ldci 14
 stri 0 16
 ldoi 18
 ldci 8
 equi
 fjp l991
 mst 5
i 7530
 cup 0 l31
 mst 1
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l976
 ldoa 343
 stra 0 18
 ldcb 0
 strb 4 26
i 7540
 loda 0 18
 ldcn
 neqa
 fjp l992
 loda 0 18
 indi 3
 ldci 6
 equi
 fjp l993
 loda 0 18
i 7550
 stra 0 20
 loda 0 20
 inda 5
 ldoa 59
 equa
 fjp l994
 ldoi 349
 stri 0 14
 ldoi 351
 stri 0 16
i 7560
 ujp l995
l994
 mst 5
 ldci 399
 cup 2 l26
l995
 ldoi 18
 ldci 9
 equi
 fjp l996
 lodi 1 22
 ldci 5
i 7570
 equi
 fjp l997
 mst 5
 ldci 116
 cup 2 l26
l997
 ldcb 1
 strb 4 26
 ujp l998
l996
 ldoi 18
 ldci 12
i 7580
 neqi
 fjp l999
 mst 5
 ldci 116
 cup 2 l26
 mst 4
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l324
l999
l998
i 7590
 ldoi 18
 ldci 12
 equi
 fjp l1000
 mst 5
 cup 0 l31
 mst 1
 lods 1 14
 ldc( 9 12)
 uni
i 7600
 cup 6 l976
 ujp l1001
l1000
 ldcb 1
 strb 4 26
l1001
l993
l992
 lodb 4 26
 not
 fjp l1002
l1003
 mst 3
 cup 0 l859
 mst 3
i 7610
 ldci 50
 ldoi 85
 lodi 0 14
 sbi
 lodi 0 16
 cup 6 l757
 ldoa 343
 ldcn
 neqa
 fjp l1004
i 7620
 ldoa 343
 indi 3
 ldci 1
 leqi
 fjp l1005
 mst 4
 ldoa 63
 ldoa 343
 cup 4 l368
 fjp l1006
i 7630
 mst 3
 ldci 30
 ldci 3
 cup 4 l744
 ujp l1007
l1006
 mst 4
 ldoa 61
 ldoa 343
 cup 4 l368
 fjp l1008
i 7640
 mst 3
 ldci 30
 ldci 4
 cup 4 l744
 ujp l1009
l1008
 mst 4
 ldoa 59
 ldoa 343
 cup 4 l368
 fjp l1010
i 7650
 mst 3
 ldci 30
 ldci 5
 cup 4 l744
 ujp l1011
l1010
 mst 5
 ldci 399
 cup 2 l26
l1011
l1009
l1007
 ujp l1012
l1005
 mst 5
i 7660
 ldci 116
 cup 2 l26
l1012
l1004
 ldoi 18
 ldci 12
 neqi
 strb 4 26
 lodb 4 26
 not
 fjp l1013
 mst 5
i 7670
 cup 0 l31
 mst 1
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l976
l1013
 lodb 4 26
 fjp l1003
l1002
 ldoi 18
 ldci 9
i 7680
 equi
 fjp l1014
 mst 5
 cup 0 l31
 ujp l1015
l1014
 mst 5
 ldci 4
 cup 2 l26
l1015
 ujp l1016
l991
 lodi 1 22
i 7690
 ldci 5
 equi
 fjp l1017
 mst 5
 ldci 116
 cup 2 l26
l1017
l1016
 lodi 1 22
 ldci 11
 equi
 fjp l1018
i 7700
 mst 3
 ldci 50
 ldoi 85
 lodi 0 14
 sbi
 lodi 0 16
 cup 6 l757
 mst 3
 ldci 30
 ldci 21
i 7710
 cup 4 l744
l1018
 retp
l989=22
l990=182
l1019
 ent 1 l1020
 ent 2 l1021
 lodi 1 22
 stri 0 17
 ldci 1
 stri 0 19
 ldci 14
 ldci 1
i 7720
 adi
 stri 0 23
 ldoi 18
 ldci 8
 equi
 fjp l1022
 mst 5
 cup 0 l31
 mst 2
 lods 1 14
i 7730
 ldc( 9 12 16)
 uni
 cup 6 l909
 ldoa 343
 stra 0 14
 ldcb 0
 strb 4 26
 loda 0 14
 ldcn
 neqa
i 7740
 fjp l1023
 loda 0 14
 indi 3
 ldci 6
 equi
 fjp l1024
 loda 0 14
 stra 0 25
 loda 0 25
 inda 5
i 7750
 ldoa 59
 equa
 fjp l1025
 ldoi 349
 stri 0 19
 ldoi 351
 stri 0 23
 ujp l1026
l1025
 mst 5
 ldci 399
i 7760
 cup 2 l26
l1026
 ldoi 18
 ldci 9
 equi
 fjp l1027
 lodi 0 17
 ldci 6
 equi
 fjp l1028
 mst 5
i 7770
 ldci 116
 cup 2 l26
l1028
 ldcb 1
 strb 4 26
 ujp l1029
l1027
 ldoi 18
 ldci 12
 neqi
 fjp l1030
 mst 5
i 7780
 ldci 116
 cup 2 l26
 mst 4
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l324
l1030
l1029
 ldoi 18
 ldci 12
 equi
i 7790
 fjp l1031
 mst 5
 cup 0 l31
 mst 2
 lods 1 14
 ldc( 9 12 16)
 uni
 cup 6 l909
 ujp l1032
l1031
 ldcb 1
i 7800
 strb 4 26
l1032
l1024
l1023
 lodb 4 26
 not
 fjp l1033
l1034
 ldoa 343
 stra 0 14
 loda 0 14
 ldcn
 neqa
 fjp l1035
i 7810
 loda 0 14
 indi 3
 ldci 1
 leqi
 fjp l1036
 mst 3
 cup 0 l815
 ujp l1037
l1036
 mst 3
 cup 0 l859
l1037
l1035
i 7820
 ldoi 18
 ldci 16
 equi
 fjp l1038
 mst 5
 cup 0 l31
 mst 2
 lods 1 14
 ldc( 9 12 16)
 uni
i 7830
 cup 6 l909
 ldoa 343
 ldcn
 neqa
 fjp l1039
 ldoa 343
 ldoa 63
 neqa
 fjp l1040
 mst 5
i 7840
 ldci 116
 cup 2 l26
l1040
l1039
 mst 3
 cup 0 l815
 ldcb 0
 strb 0 16
 ujp l1041
l1038
 ldcb 1
 strb 0 16
l1041
 ldoi 18
i 7850
 ldci 16
 equi
 fjp l1042
 mst 5
 cup 0 l31
 mst 2
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l909
i 7860
 ldoa 343
 ldcn
 neqa
 fjp l1043
 ldoa 343
 ldoa 63
 neqa
 fjp l1044
 mst 5
 ldci 116
i 7870
 cup 2 l26
l1044
l1043
 loda 0 14
 ldoa 61
 neqa
 fjp l1045
 mst 5
 ldci 124
 cup 2 l26
l1045
 mst 3
 cup 0 l815
i 7880
 mst 5
 ldci 399
 cup 2 l26
 ujp l1046
l1042
 loda 0 14
 ldoa 63
 equa
 fjp l1047
 lodb 0 16
 fjp l1048
i 7890
 mst 3
 ldci 51
 ldci 1
 ldci 10
 cup 6 l757
l1048
 mst 3
 ldci 50
 ldoi 85
 lodi 0 19
 sbi
i 7900
 lodi 0 23
 cup 6 l757
 mst 3
 ldci 30
 ldci 6
 cup 4 l744
 ujp l1049
l1047
 loda 0 14
 ldoa 61
 equa
i 7910
 fjp l1050
 lodb 0 16
 fjp l1051
 mst 3
 ldci 51
 ldci 1
 ldci 20
 cup 6 l757
l1051
 mst 3
 ldci 50
i 7920
 ldoi 85
 lodi 0 19
 sbi
 lodi 0 23
 cup 6 l757
 mst 3
 ldci 30
 ldci 8
 cup 4 l744
 ujp l1052
l1050
i 7930
 loda 0 14
 ldoa 59
 equa
 fjp l1053
 lodb 0 16
 fjp l1054
 mst 3
 ldci 51
 ldci 1
 ldci 1
i 7940
 cup 6 l757
l1054
 mst 3
 ldci 50
 ldoi 85
 lodi 0 19
 sbi
 lodi 0 23
 cup 6 l757
 mst 3
 ldci 30
i 7950
 ldci 9
 cup 4 l744
 ujp l1055
l1053
 loda 0 14
 ldcn
 neqa
 fjp l1056
 loda 0 14
 indi 3
 ldci 0
i 7960
 equi
 fjp l1057
 mst 5
 ldci 399
 cup 2 l26
 ujp l1058
l1057
 mst 4
 loda 0 14
 cup 2 l397
 fjp l1059
i 7970
 loda 0 14
 indi 1
 ldci 1
 dvi
 stri 0 21
 lodb 0 16
 fjp l1060
 mst 3
 ldci 51
 ldci 1
i 7980
 lodi 0 21
 cup 6 l757
l1060
 mst 3
 ldci 51
 ldci 1
 lodi 0 21
 cup 6 l757
 mst 3
 ldci 50
 ldoi 85
i 7990
 lodi 0 19
 sbi
 lodi 0 23
 cup 6 l757
 mst 3
 ldci 30
 ldci 10
 cup 4 l744
 ujp l1061
l1059
 mst 5
i 8000
 ldci 116
 cup 2 l26
l1061
l1058
l1056
l1055
l1052
l1049
l1046
 ldoi 18
 ldci 12
 neqi
 strb 4 26
 lodb 4 26
 not
 fjp l1062
 mst 5
i 8010
 cup 0 l31
 mst 2
 lods 1 14
 ldc( 9 12 16)
 uni
 cup 6 l909
l1062
 lodb 4 26
 fjp l1034
l1033
 ldoi 18
 ldci 9
i 8020
 equi
 fjp l1063
 mst 5
 cup 0 l31
 ujp l1064
l1063
 mst 5
 ldci 4
 cup 2 l26
l1064
 ujp l1065
l1022
 lodi 1 22
i 8030
 ldci 6
 equi
 fjp l1066
 mst 5
 ldci 116
 cup 2 l26
l1066
l1065
 lodi 0 17
 ldci 12
 equi
 fjp l1067
i 8040
 mst 3
 ldci 50
 ldoi 85
 lodi 0 19
 sbi
 lodi 0 23
 cup 6 l757
 mst 3
 ldci 30
 ldci 22
i 8050
 cup 4 l744
l1067
 retp
l1020=27
l1021=356
l1068
 ent 1 l1069
 ent 2 l1070
 mst 5
 ldci 399
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 9 12)
i 8060
 uni
 cup 6 l976
 ldcn
 stra 0 16
 ldcn
 stra 0 14
 ldoa 343
 ldcn
 neqa
 fjp l1071
i 8070
 ldoa 343
 stra 0 18
 loda 0 18
 indi 3
 ldci 4
 equi
 fjp l1072
 loda 0 18
 inda 5
 stra 0 16
i 8080
 loda 0 18
 inda 7
 stra 0 14
 ujp l1073
l1072
 mst 5
 ldci 116
 cup 2 l26
l1073
l1071
 ldoi 18
 ldci 12
 equi
i 8090
 fjp l1074
 mst 5
 cup 0 l31
 ujp l1075
l1074
 mst 5
 ldci 20
 cup 2 l26
l1075
 mst 2
 lods 1 14
 ldc( 9 12)
i 8100
 uni
 cup 6 l909
 ldoa 343
 ldcn
 neqa
 fjp l1076
 ldoa 343
 indi 3
 ldci 0
 neqi
i 8110
 fjp l1077
 mst 5
 ldci 116
 cup 2 l26
 ujp l1078
l1077
 mst 4
 loda 0 16
 ldoa 343
 cup 4 l368
 not
i 8120
 fjp l1079
 mst 5
 ldci 116
 cup 2 l26
l1079
l1078
l1076
 ldoi 18
 ldci 12
 equi
 fjp l1080
 mst 5
 cup 0 l31
i 8130
 ujp l1081
l1080
 mst 5
 ldci 20
 cup 2 l26
l1081
 mst 1
 lods 1 14
 ldc( 9)
 uni
 cup 6 l976
 ldoa 343
i 8140
 ldcn
 neqa
 fjp l1082
 ldoa 343
 stra 0 18
 loda 0 18
 indi 3
 ldci 4
 equi
 fjp l1083
i 8150
 mst 4
 loda 0 18
 inda 7
 loda 0 14
 cup 4 l368
 not
 mst 4
 loda 0 18
 inda 5
 loda 0 16
i 8160
 cup 4 l368
 not
 ior
 fjp l1084
 mst 5
 ldci 116
 cup 2 l26
l1084
 ujp l1085
l1083
 mst 5
 ldci 116
i 8170
 cup 2 l26
l1085
l1082
 retp
l1069=20
l1070=98
l1086
 ent 1 l1087
 ent 2 l1088
 mst 5
 ldci 399
 cup 2 l26
 mst 1
 lods 1 14
 ldc( 9 12)
i 8180
 uni
 cup 6 l976
 ldcn
 stra 0 16
 ldcn
 stra 0 14
 ldoa 343
 ldcn
 neqa
 fjp l1089
i 8190
 ldoa 343
 stra 0 18
 loda 0 18
 indi 3
 ldci 4
 equi
 fjp l1090
 loda 0 18
 inda 5
 stra 0 16
i 8200
 loda 0 18
 inda 7
 stra 0 14
 ujp l1091
l1090
 mst 5
 ldci 116
 cup 2 l26
l1091
l1089
 ldoi 18
 ldci 12
 equi
i 8210
 fjp l1092
 mst 5
 cup 0 l31
 ujp l1093
l1092
 mst 5
 ldci 20
 cup 2 l26
l1093
 mst 1
 lods 1 14
 ldc( 9 12)
i 8220
 uni
 cup 6 l976
 ldoa 343
 ldcn
 neqa
 fjp l1094
 ldoa 343
 stra 0 18
 loda 0 18
 indi 3
i 8230
 ldci 4
 equi
 fjp l1095
 mst 4
 loda 0 18
 inda 7
 loda 0 14
 cup 4 l368
 not
 mst 4
i 8240
 loda 0 18
 inda 5
 loda 0 16
 cup 4 l368
 not
 ior
 fjp l1096
 mst 5
 ldci 116
 cup 2 l26
l1096
i 8250
 ujp l1097
l1095
 mst 5
 ldci 116
 cup 2 l26
l1097
l1094
 ldoi 18
 ldci 12
 equi
 fjp l1098
 mst 5
 cup 0 l31
i 8260
 ujp l1099
l1098
 mst 5
 ldci 20
 cup 2 l26
l1099
 mst 2
 lods 1 14
 ldc( 9)
 uni
 cup 6 l909
 ldoa 343
i 8270
 ldcn
 neqa
 fjp l1100
 ldoa 343
 indi 3
 ldci 0
 neqi
 fjp l1101
 mst 5
 ldci 116
i 8280
 cup 2 l26
 ujp l1102
l1101
 mst 4
 loda 0 16
 ldoa 343
 cup 4 l368
 not
 fjp l1103
 mst 5
 ldci 116
i 8290
 cup 2 l26
l1103
l1102
l1100
 retp
l1087=20
l1088=98
l1104
 ent 1 l1106
 ent 2 l1107
 mst 1
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l976
 mst 3
i 8300
 cup 0 l859
 ldcn
 stra 0 16
 ldci 0
 stri 0 18
 ldci 0
 stri 0 20
 ldoa 343
 ldcn
 neqa
i 8310
 fjp l1108
 ldoa 343
 stra 0 25
 loda 0 25
 indi 3
 ldci 2
 equi
 fjp l1109
 loda 0 25
 inda 5
i 8320
 ldcn
 neqa
 fjp l1110
 loda 0 25
 inda 5
 indi 1
 stri 0 20
 loda 0 25
 inda 5
 indi 3
i 8330
 ldci 5
 equi
 fjp l1111
 loda 0 25
 inda 5
 inda 7
 stra 0 16
l1111
l1110
 ujp l1112
l1109
 mst 5
 ldci 116
i 8340
 cup 2 l26
l1112
l1108
l1113
 ldoi 18
 ldci 12
 equi
 fjp l1114
 mst 5
 cup 0 l31
 mst 4
 lods 1 14
 ldc( 9 12)
i 8350
 uni
 lda 0 14
 lda 0 22
 cup 10 l331
 lodi 0 18
 ldci 1
 adi
 stri 0 18
 loda 0 16
 ldcn
i 8360
 equa
 fjp l1115
 mst 5
 ldci 158
 cup 2 l26
 ujp l1116
l1115
 loda 0 16
 indi 3
 ldci 7
 neqi
i 8370
 fjp l1117
 mst 5
 ldci 162
 cup 2 l26
 ujp l1118
l1117
 loda 0 16
 inda 5
 ldcn
 neqa
 fjp l1119
i 8380
 mst 4
 loda 0 14
 cup 2 l397
 loda 0 14
 ldoa 61
 equa
 ior
 fjp l1120
 mst 5
 ldci 159
i 8390
 cup 2 l26
 ujp l1121
l1120
 mst 4
 loda 0 16
 inda 5
 inda 12
 loda 0 14
 cup 4 l368
 fjp l1122
 loda 0 16
i 8400
 inda 7
 stra 0 14
l1123
 loda 0 14
 ldcn
 neqa
 fjp l1124
 loda 0 14
 stra 0 25
 loda 0 25
 indi 10
i 8410
 lodi 0 23
 equi
 fjp l1125
 loda 0 25
 indi 1
 stri 0 20
 loda 0 25
 inda 5
 stra 0 16
 ujp l1105
i 8420
 ujp l1126
l1125
 loda 0 25
 inda 7
 stra 0 14
l1126
 ujp l1123
l1124
 loda 0 16
 indi 1
 stri 0 20
 ldcn
 stra 0 16
i 8430
 ujp l1127
l1122
 mst 5
 ldci 116
 cup 2 l26
l1127
l1121
l1119
l1118
l1116
l1105
 ujp l1113
l1114
 mst 3
 ldci 51
 ldci 1
 lodi 0 20
 cup 6 l757
i 8440
 mst 3
 ldci 30
 ldci 12
 cup 4 l744
 retp
l1106=27
l1107=104
l1128
 ent 1 l1129
 ent 2 l1130
 mst 1
 lods 1 14
 ldc( 9)
i 8450
 uni
 cup 6 l976
 ldoa 343
 ldcn
 neqa
 fjp l1131
 ldoa 343
 indi 3
 ldci 2
 equi
i 8460
 fjp l1132
 mst 3
 cup 0 l859
 mst 3
 ldci 30
 ldci 23
 cup 4 l744
 ujp l1133
l1132
 mst 5
 ldci 116
i 8470
 cup 2 l26
l1133
l1131
 retp
l1129=14
l1130=38
l1134
 ent 1 l1135
 ent 2 l1136
 mst 1
 lods 1 14
 ldc( 9)
 uni
 cup 6 l976
 ldoa 343
i 8480
 ldcn
 neqa
 fjp l1137
 ldoa 343
 indi 3
 ldci 2
 equi
 fjp l1138
 mst 3
 cup 0 l815
i 8490
 mst 3
 ldci 30
 ldci 13
 cup 4 l744
 ujp l1139
l1138
 mst 5
 ldci 116
 cup 2 l26
l1139
l1137
 retp
l1135=14
l1136=38
l1140
 ent 1 l1141
i 8500
 ent 2 l1142
 ldoa 343
 ldcn
 neqa
 fjp l1143
 ldoa 343
 ldoa 63
 equa
 fjp l1144
 mst 3
i 8510
 ldci 0
 cup 2 l740
 ujp l1145
l1144
 ldoa 343
 ldoa 61
 equa
 fjp l1146
 mst 3
 ldci 1
 cup 2 l740
i 8520
 ujp l1147
l1146
 mst 5
 ldci 125
 cup 2 l26
 ldoa 63
 sroa 343
l1147
l1145
l1143
 retp
l1141=14
l1142=38
l1148
 ent 1 l1149
 ent 2 l1150
 ldoa 343
i 8530
 ldcn
 neqa
 fjp l1151
 ldoa 343
 ldoa 63
 equa
 fjp l1152
 mst 3
 ldci 24
 cup 2 l740
i 8540
 ujp l1153
l1152
 ldoa 343
 ldoa 61
 equa
 fjp l1154
 mst 3
 ldci 25
 cup 2 l740
 ujp l1155
l1154
 mst 5
i 8550
 ldci 125
 cup 2 l26
 ldoa 63
 sroa 343
l1155
l1153
l1151
 retp
l1149=14
l1150=38
l1156
 ent 1 l1157
 ent 2 l1158
 ldoa 343
 ldcn
 neqa
i 8560
 fjp l1159
 ldoa 343
 ldoa 61
 neqa
 fjp l1160
 mst 5
 ldci 125
 cup 2 l26
l1160
l1159
 mst 3
 ldci 27
i 8570
 cup 2 l740
 ldoa 63
 sroa 343
 retp
l1157=14
l1158=32
l1161
 ent 1 l1162
 ent 2 l1163
 ldoa 343
 ldcn
 neqa
 fjp l1164
i 8580
 ldoa 343
 ldoa 63
 neqa
 fjp l1165
 mst 5
 ldci 125
 cup 2 l26
l1165
l1164
 mst 3
 ldci 20
 cup 2 l740
i 8590
 ldoa 57
 sroa 343
 retp
l1162=14
l1163=32
l1166
 ent 1 l1167
 ent 2 l1168
 ldoa 343
 ldcn
 neqa
 fjp l1169
 ldoa 343
i 8600
 indi 3
 ldci 3
 geqi
 fjp l1170
 mst 5
 ldci 125
 cup 2 l26
l1170
l1169
 mst 3
 ldci 58
 ldoa 343
i 8610
 cup 4 l803
 ldoa 63
 sroa 343
 retp
l1167=14
l1168=38
l1171
 ent 1 l1172
 ent 2 l1173
 ldoa 343
 ldcn
 neqa
 fjp l1174
i 8620
 ldoa 343
 ldoa 63
 neqa
 fjp l1175
 mst 5
 ldci 125
 cup 2 l26
l1175
l1174
 mst 3
 ldci 59
 cup 2 l740
i 8630
 ldoa 59
 sroa 343
 retp
l1172=14
l1173=32
l1176
 ent 1 l1177
 ent 2 l1178
 ldoa 343
 ldcn
 neqa
 fjp l1179
 ldoa 343
i 8640
 indi 3
 ldci 0
 neqi
 fjp l1180
 mst 5
 ldci 125
 cup 2 l26
l1180
l1179
 lodi 1 22
 ldci 7
 equi
i 8650
 fjp l1181
 mst 3
 ldci 31
 ldci 1
 ldoa 343
 cup 6 l807
 ujp l1182
l1181
 mst 3
 ldci 34
 ldci 1
i 8660
 ldoa 343
 cup 6 l807
l1182
 retp
l1177=14
l1178=56
l1183
 ent 1 l1184
 ent 2 l1185
 ldoi 18
 ldci 8
 equi
 fjp l1186
 mst 5
i 8670
 cup 0 l31
 mst 1
 lods 1 14
 ldc( 9)
 uni
 cup 6 l976
 ldoi 18
 ldci 9
 equi
 fjp l1187
i 8680
 mst 5
 cup 0 l31
 ujp l1188
l1187
 mst 5
 ldci 4
 cup 2 l26
l1188
 ujp l1189
l1186
 ldoa 53
 sroa 343
 ldci 1
i 8690
 sroi 345
 ldci 0
 sroi 347
 ldci 1
 sroi 349
 ldci 14
 sroi 351
l1189
 mst 3
 cup 0 l859
 ldoa 343
i 8700
 ldcn
 neqa
 fjp l1190
 ldoa 343
 indi 3
 ldci 6
 neqi
 fjp l1191
 mst 5
 ldci 125
i 8710
 cup 2 l26
l1191
l1190
 lodi 1 22
 ldci 9
 equi
 fjp l1192
 mst 3
 ldci 8
 cup 2 l740
 ujp l1193
l1192
 mst 3
i 8720
 ldci 30
 ldci 14
 cup 4 l744
l1193
 ldoa 57
 sroa 343
 retp
l1184=14
l1185=56
l1194
 ent 1 l1195
 ent 2 l1196
 ldci 0
 stri 0 25
i 8730
 loda 1 20
 stra 0 27
 loda 0 27
 inda 14
 stra 0 16
 loda 0 27
 indi 24
 stri 0 20
 loda 0 27
 indb 26
i 8740
 not
 fjp l1197
 mst 3
 ldci 41
 ldoi 85
 loda 0 27
 indi 20
 sbi
 cup 4 l744
l1197
 ldoi 18
i 8750
 ldci 8
 equi
 fjp l1198
 ldoi 43
 stri 0 23
l1199
 ldcb 0
 strb 0 22
 lodi 0 20
 ldci 0
 equi
i 8760
 fjp l1200
 loda 0 16
 ldcn
 equa
 fjp l1201
 mst 5
 ldci 126
 cup 2 l26
 ujp l1202
l1201
 loda 0 16
i 8770
 indi 16
 ordi
 ldc( 4 5)
 inn
 strb 0 22
l1202
 ujp l1203
l1200
 mst 5
 ldci 399
 cup 2 l26
l1203
 mst 5
i 8780
 cup 0 l31
 lodb 0 22
 fjp l1204
 mst 5
 ldci 399
 cup 2 l26
 ldoi 18
 ldci 0
 neqi
 fjp l1205
i 8790
 mst 5
 ldci 2
 cup 2 l26
 mst 4
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l324
 ujp l1206
l1205
 loda 0 16
i 8800
 indi 16
 ldci 4
 equi
 fjp l1207
 mst 5
 ldc( 4)
 lda 0 14
 cup 8 l163
 ujp l1208
l1207
 mst 5
i 8810
 ldc( 5)
 lda 0 14
 cup 8 l163
 mst 4
 loda 0 14
 inda 12
 loda 0 16
 inda 12
 cup 4 l368
 not
i 8820
 fjp l1209
 mst 5
 ldci 128
 cup 2 l26
l1209
l1208
 mst 5
 cup 0 l31
 ldoi 18
 ordi
 lods 1 14
 ldc( 9 12)
i 8830
 uni
 inn
 not
 fjp l1210
 mst 5
 ldci 6
 cup 2 l26
 mst 4
 lods 1 14
 ldc( 9 12)
i 8840
 uni
 cup 6 l324
l1210
l1206
 ujp l1211
l1204
 mst 2
 lods 1 14
 ldc( 9 12)
 uni
 cup 6 l909
 ldoa 343
 ldcn
i 8850
 neqa
 fjp l1212
 lodi 0 20
 ldci 0
 equi
 fjp l1213
 loda 0 16
 ldcn
 neqa
 fjp l1214
i 8860
 loda 0 16
 inda 12
 stra 0 18
 loda 0 18
 ldcn
 neqa
 fjp l1215
 loda 0 16
 indi 18
 ldci 0
i 8870
 equi
 fjp l1216
 loda 0 18
 indi 3
 ldci 3
 leqi
 fjp l1217
 mst 3
 cup 0 l815
 ldob 52
i 8880
 fjp l1218
 mst 3
 loda 0 18
 cup 2 l896
l1218
 mst 4
 ldoa 61
 loda 0 18
 cup 4 l368
 ldoa 343
 ldoa 63
i 8890
 equa
 and
 fjp l1219
 mst 3
 ldci 10
 cup 2 l740
 ldoa 61
 sroa 343
l1219
 lodi 0 25
 loda 0 18
i 8900
 indi 1
 adi
 stri 0 25
 mst 5
 ldoa 65
 lda 0 25
 cup 4 l223
 ujp l1220
l1217
 mst 3
 cup 0 l859
i 8910
 lodi 0 25
 ldci 2
 adi
 stri 0 25
 mst 5
 ldoa 65
 lda 0 25
 cup 4 l223
l1220
 ujp l1221
l1216
 ldoi 345
i 8920
 ldci 1
 equi
 fjp l1222
 mst 3
 cup 0 l859
 lodi 0 25
 ldci 2
 adi
 stri 0 25
 mst 5
i 8930
 ldoa 65
 lda 0 25
 cup 4 l223
 ujp l1223
l1222
 mst 5
 ldci 154
 cup 2 l26
l1223
l1221
 mst 4
 loda 0 18
 ldoa 343
i 8940
 cup 4 l368
 not
 fjp l1224
 mst 5
 ldci 142
 cup 2 l26
l1224
l1215
l1214
 ujp l1225
l1213
l1225
l1212
l1211
 lodi 0 20
 ldci 0
 equi
i 8950
 loda 0 16
 ldcn
 neqa
 and
 fjp l1226
 loda 0 16
 inda 14
 stra 0 16
l1226
 ldoi 18
 ldci 12
i 8960
 neqi
 fjp l1199
 lodi 0 23
 sroi 43
 ldoi 18
 ldci 9
 equi
 fjp l1227
 mst 5
 cup 0 l31
i 8970
 ujp l1228
l1227
 mst 5
 ldci 4
 cup 2 l26
l1228
l1198
 lodi 0 20
 ldci 0
 equi
 fjp l1229
 loda 0 16
 ldcn
i 8980
 neqa
 fjp l1230
 mst 5
 ldci 126
 cup 2 l26
l1230
 loda 1 20
 stra 0 27
 loda 0 27
 indb 26
 fjp l1231
i 8990
 mst 3
 ldci 30
 loda 0 27
 indi 22
 cup 4 l744
 ujp l1232
l1231
 mst 3
 ldci 46
 lodi 0 25
 loda 0 27
i 9000
 indi 22
 cup 6 l892
l1232
l1229
 loda 1 20
 inda 12
 sroa 343
 retp
l1195=29
l1196=230
l975
 ent 1 l1233
 ent 2 l1234
 loda 0 20
 indi 18
i 9010
 ldci 0
 equi
 fjp l1235
 loda 0 20
 indi 20
 stri 0 22
 loda 0 20
 indi 16
 ldci 4
 equi
i 9020
 fjp l1236
 lodi 0 22
 ldc( 5 6 11 12)
 inn
 not
 fjp l1237
 ldoi 18
 ldci 8
 equi
 fjp l1238
i 9030
 mst 4
 cup 0 l31
 ujp l1239
l1238
 mst 4
 ldci 9
 cup 2 l26
l1239
l1237
 lodi 0 22
 ujp l1240
l1242
 mst 0
 cup 0 l981
i 9040
 ujp l1241
l1243
 mst 0
 cup 0 l988
 ujp l1241
l1244
 mst 0
 cup 0 l1019
 ujp l1241
l1245
 mst 0
 cup 0 l1068
 ujp l1241
l1246
i 9050
 mst 0
 cup 0 l1086
 ujp l1241
l1247
 mst 0
 cup 0 l1104
 ujp l1241
l1248
 mst 0
 cup 0 l1134
 ujp l1241
l1249
 mst 0
i 9060
 cup 0 l1128
 ujp l1241
l1240
 chki 1 13
 ldci 1
 sbi
 xjp l1250
l1250
 ujp l1242
 ujp l1242
 ujp l1242
 ujp l1242
i 9070
 ujp l1243
 ujp l1244
 ujp l1245
 ujp l1246
 ujp l1247
 ujp l1248
 ujp l1243
 ujp l1244
 ujp l1249
l1241
 lodi 0 22
i 9080
 ldc( 5 6 11 12)
 inn
 not
 fjp l1251
 ldoi 18
 ldci 9
 equi
 fjp l1252
 mst 4
 cup 0 l31
i 9090
 ujp l1253
l1252
 mst 4
 ldci 4
 cup 2 l26
l1253
l1251
 ujp l1254
l1236
 lodi 0 22
 ldci 8
 leqi
 fjp l1255
 ldoi 18
i 9100
 ldci 8
 equi
 fjp l1256
 mst 4
 cup 0 l31
 ujp l1257
l1256
 mst 4
 ldci 9
 cup 2 l26
l1257
 mst 1
i 9110
 lods 0 14
 ldc( 9)
 uni
 cup 6 l909
 mst 2
 cup 0 l815
l1255
 lodi 0 22
 ujp l1258
l1260
 mst 0
 cup 0 l1140
i 9120
 ujp l1259
l1261
 mst 0
 cup 0 l1148
 ujp l1259
l1262
 mst 0
 cup 0 l1156
 ujp l1259
l1263
 mst 0
 cup 0 l1161
 ujp l1259
l1264
i 9130
 mst 0
 cup 0 l1166
 ujp l1259
l1265
 mst 0
 cup 0 l1171
 ujp l1259
l1266
 mst 0
 cup 0 l1176
 ujp l1259
l1267
 mst 0
i 9140
 cup 0 l1183
 ujp l1259
l1258
 chki 1 10
 ldci 1
 sbi
 xjp l1268
l1268
 ujp l1260
 ujp l1261
 ujp l1262
 ujp l1263
i 9150
 ujp l1264
 ujp l1265
 ujp l1266
 ujp l1266
 ujp l1267
 ujp l1267
l1259
 lodi 0 22
 ldci 8
 leqi
 fjp l1269
i 9160
 ldoi 18
 ldci 9
 equi
 fjp l1270
 mst 4
 cup 0 l31
 ujp l1271
l1270
 mst 4
 ldci 4
 cup 2 l26
l1271
l1269
l1254
i 9170
 ujp l1272
l1235
 mst 0
 cup 0 l1194
l1272
 retp
l1233=24
l1234=50
l1275
 ent 1 l1276
 ent 2 l1277
 ldoi 18
 ordi
 ldos 365
 inn
i 9180
 not
 fjp l1278
 mst 7
 ldci 58
 cup 2 l26
 mst 6
 lods 0 14
 ldos 365
 uni
 cup 6 l324
i 9190
 ldcn
 sroa 343
l1278
l1279
 ldoi 18
 ordi
 ldos 365
 inn
 fjp l1280
 ldoi 18
 ordi
 ujp l1281
l1283
i 9200
 mst 7
 ldc( 1 2 3 5)
 lda 0 20
 cup 8 l163
 mst 7
 cup 0 l31
 loda 0 20
 indi 16
 ldci 5
 equi
i 9210
 fjp l1284
 mst 4
 lods 0 14
 loda 0 20
 cup 8 l975
 ldci 2
 sroi 345
 ldoa 343
 ldcn
 neqa
i 9220
 fjp l1285
 ldoa 343
 indi 3
 ldci 1
 equi
 fjp l1286
 ldoa 343
 inda 5
 sroa 343
l1286
l1285
 ujp l1287
l1284
i 9230
 loda 0 20
 indi 16
 ldci 1
 equi
 fjp l1288
 loda 0 20
 stra 0 33
 loda 0 33
 inda 12
 sroa 343
i 9240
 ldci 0
 sroi 345
 lao 347
 loda 0 33
 inca 18
 mov 3
 ujp l1289
l1288
 mst 4
 lods 0 14
 loda 0 20
i 9250
 cup 8 l910
 ldoa 343
 ldcn
 neqa
 fjp l1290
 ldoa 343
 stra 0 33
 loda 0 33
 indi 3
 ldci 1
i 9260
 equi
 fjp l1291
 loda 0 33
 inda 5
 sroa 343
l1291
l1290
l1289
l1287
 ujp l1282
l1292
 ldoa 63
 sroa 343
 ldci 0
 sroi 345
i 9270
 lao 347
 lao 22
 mov 3
 mst 7
 cup 0 l31
 ujp l1282
l1293
 ldoa 61
 sroa 343
 ldci 0
 sroi 345
i 9280
 lao 347
 lao 22
 mov 3
 mst 7
 cup 0 l31
 ujp l1282
l1294
 ldoi 25
 ldci 1
 equi
 fjp l1295
i 9290
 ldoa 59
 sroa 343
 ujp l1296
l1295
 lda 0 31
 ldci 9
 csp         new
 loda 0 31
 stra 0 33
 loda 0 33
 inca 7
i 9300
 ldoa 59
 stoa
 loda 0 33
 inca 3
 ldci 4
 stoi
 loda 0 33
 inca 5
 ldcn
 stoa
i 9310
 loda 0 33
 inca 1
 ldoi 25
 ldci 1
 mpi
 stoi
 loda 0 31
 sroa 343
l1296
 ldci 0
 sroi 345
i 9320
 lao 347
 lao 22
 mov 3
 mst 7
 cup 0 l31
 ujp l1282
l1297
 mst 7
 cup 0 l31
 mst 4
 lods 0 14
i 9330
 ldc( 9)
 uni
 cup 6 l909
 ldoi 18
 ldci 9
 equi
 fjp l1298
 mst 7
 cup 0 l31
 ujp l1299
l1298
i 9340
 mst 7
 ldci 4
 cup 2 l26
l1299
 ujp l1282
l1300
 mst 7
 cup 0 l31
 mst 1
 lods 0 14
 cup 6 l1275
 mst 5
i 9350
 cup 0 l815
 mst 5
 ldci 19
 cup 2 l740
 ldoa 343
 ldcn
 neqa
 fjp l1301
 ldoa 343
 ldoa 57
i 9360
 neqa
 fjp l1302
 mst 7
 ldci 135
 cup 2 l26
 ldcn
 sroa 343
l1302
l1301
 ujp l1282
l1303
 mst 7
 cup 0 l31
i 9370
 ldc()
 strs 0 25
 ldcb 0
 strb 0 24
 lda 0 31
 ldci 7
 csp         new
 loda 0 31
 stra 0 33
 loda 0 33
i 9380
 inca 5
 ldcn
 stoa
 loda 0 33
 inca 1
 ldci 6
 stoi
 loda 0 33
 inca 3
 ldci 3
i 9390
 stoi
 ldoi 18
 ldci 11
 equi
 fjp l1304
 loda 0 31
 sroa 343
 ldci 0
 sroi 345
 mst 7
i 9400
 cup 0 l31
 ujp l1305
l1304
l1306
 mst 4
 lods 0 14
 ldc( 11 12)
 uni
 cup 6 l909
 ldoa 343
 ldcn
 neqa
i 9410
 fjp l1307
 ldoa 343
 indi 3
 ldci 0
 neqi
 fjp l1308
 mst 7
 ldci 136
 cup 2 l26
 ldcn
i 9420
 sroa 343
 ujp l1309
l1308
 mst 6
 loda 0 31
 inda 5
 ldoa 343
 cup 4 l368
 fjp l1310
 ldoi 345
 ldci 0
i 9430
 equi
 fjp l1311
 ldoi 348
 ldci 0
 lesi
 ldoi 348
 ldci 47
 grti
 ior
 fjp l1312
i 9440
 mst 7
 ldci 304
 cup 2 l26
 ujp l1313
l1312
 lods 0 25
 ldoi 348
 sgs
 uni
 strs 0 25
l1313
 ujp l1314
l1311
i 9450
 mst 5
 cup 0 l815
 mst 6
 ldoa 343
 ldoa 63
 cup 4 l368
 not
 fjp l1315
 mst 5
 ldci 58
i 9460
 ldoa 343
 cup 4 l803
l1315
 mst 5
 ldci 23
 cup 2 l740
 lodb 0 24
 fjp l1316
 mst 5
 ldci 28
 cup 2 l740
i 9470
 ujp l1317
l1316
 ldcb 1
 strb 0 24
l1317
l1314
 loda 0 31
 inca 5
 ldoa 343
 stoa
 loda 0 31
 sroa 343
 ujp l1318
l1310
i 9480
 mst 7
 ldci 137
 cup 2 l26
l1318
l1309
l1307
 ldoi 18
 ldci 12
 neqi
 strb 6 26
 lodb 6 26
 not
 fjp l1319
i 9490
 mst 7
 cup 0 l31
l1319
 lodb 6 26
 fjp l1306
 ldoi 18
 ldci 11
 equi
 fjp l1320
 mst 7
 cup 0 l31
i 9500
 ujp l1321
l1320
 mst 7
 ldci 12
 cup 2 l26
l1321
l1305
 lodb 0 24
 fjp l1322
 lods 0 25
 ldc()
 neqs
 fjp l1323
i 9510
 lda 0 22
 ldci 8
 csp         new
 loda 0 22
 inca 2
 lods 0 25
 stos
 loda 0 22
 ldci 1
 stoi
i 9520
 lodi 5 830
 ldci 400
 equi
 fjp l1324
 mst 7
 ldci 254
 cup 2 l26
 ujp l1325
l1324
 lodi 5 830
 ldci 1
i 9530
 adi
 stri 5 830
 lda 5 30
 lodi 5 830
 deci 1
 ixa 2
 loda 0 22
 stoa
 mst 5
 ldci 51
i 9540
 ldci 5
 lodi 5 830
 cup 6 l757
 mst 5
 ldci 28
 cup 2 l740
 ldci 2
 sroi 345
l1325
l1323
 ujp l1326
l1322
 lda 0 22
i 9550
 ldci 8
 csp         new
 loda 0 22
 inca 2
 lods 0 25
 stos
 loda 0 22
 ldci 1
 stoi
 loda 0 22
i 9560
 sroa 348
l1326
 ujp l1282
l1281
 chki 0 10
 ldci 0
 sbi
 xjp l1327
l1327
 ujp l1283
 ujp l1292
 ujp l1293
 ujp l1294
i 9570
 ujp l1300
 ujc
 ujc
 ujc
 ujp l1297
 ujc
 ujp l1303
l1282
 ldoi 18
 ordi
 lods 0 14
i 9580
 inn
 not
 fjp l1328
 mst 7
 ldci 6
 cup 2 l26
 mst 6
 lods 0 14
 ldos 365
 uni
i 9590
 cup 6 l324
l1328
 ujp l1279
l1280
 retp
l1276=35
l1277=206
l1274
 ent 1 l1329
 ent 2 l1330
 mst 0
 lods 0 14
 ldc( 5)
 uni
 cup 6 l1275
l1331
i 9600
 ldoi 18
 ldci 5
 equi
 fjp l1332
 mst 4
 cup 0 l815
 lda 0 20
 lao 343
 mov 10
 ldoi 20
i 9610
 stri 0 30
 mst 6
 cup 0 l31
 mst 0
 lods 0 14
 ldc( 5)
 uni
 cup 6 l1275
 mst 4
 cup 0 l815
i 9620
 loda 0 20
 ldcn
 neqa
 ldoa 343
 ldcn
 neqa
 and
 fjp l1333
 lodi 0 30
 ordi
i 9630
 ujp l1334
l1336
 loda 0 20
 ldoa 63
 equa
 ldoa 343
 ldoa 63
 equa
 and
 fjp l1337
 mst 4
i 9640
 ldci 15
 cup 2 l740
 ujp l1338
l1337
 loda 0 20
 ldoa 63
 equa
 fjp l1339
 mst 4
 ldci 9
 cup 2 l740
i 9650
 ldoa 61
 stra 0 20
 ujp l1340
l1339
 ldoa 343
 ldoa 63
 equa
 fjp l1341
 mst 4
 ldci 10
 cup 2 l740
i 9660
 ldoa 61
 sroa 343
l1341
l1340
 loda 0 20
 ldoa 61
 equa
 ldoa 343
 ldoa 61
 equa
 and
 fjp l1342
i 9670
 mst 4
 ldci 16
 cup 2 l740
 ujp l1343
l1342
 loda 0 20
 indi 3
 ldci 3
 equi
 mst 5
 loda 0 20
i 9680
 ldoa 343
 cup 4 l368
 and
 fjp l1344
 mst 4
 ldci 12
 cup 2 l740
 ujp l1345
l1344
 mst 6
 ldci 134
i 9690
 cup 2 l26
 ldcn
 sroa 343
l1345
l1343
l1338
 ujp l1335
l1346
 ldoa 343
 ldoa 63
 equa
 fjp l1347
 mst 4
 ldci 10
i 9700
 cup 2 l740
 ldoa 61
 sroa 343
l1347
 loda 0 20
 ldoa 63
 equa
 fjp l1348
 mst 4
 ldci 9
 cup 2 l740
i 9710
 ldoa 61
 stra 0 20
l1348
 loda 0 20
 ldoa 61
 equa
 ldoa 343
 ldoa 61
 equa
 and
 fjp l1349
i 9720
 mst 4
 ldci 7
 cup 2 l740
 ujp l1350
l1349
 mst 6
 ldci 134
 cup 2 l26
 ldcn
 sroa 343
l1350
 ujp l1335
l1351
i 9730
 loda 0 20
 ldoa 63
 equa
 ldoa 343
 ldoa 63
 equa
 and
 fjp l1352
 mst 4
 ldci 6
i 9740
 cup 2 l740
 ujp l1353
l1352
 mst 6
 ldci 134
 cup 2 l26
 ldcn
 sroa 343
l1353
 ujp l1335
l1354
 loda 0 20
 ldoa 63
i 9750
 equa
 ldoa 343
 ldoa 63
 equa
 and
 fjp l1355
 mst 4
 ldci 14
 cup 2 l740
 ujp l1356
l1355
i 9760
 mst 6
 ldci 134
 cup 2 l26
 ldcn
 sroa 343
l1356
 ujp l1335
l1357
 loda 0 20
 ldoa 57
 equa
 ldoa 343
i 9770
 ldoa 57
 equa
 and
 fjp l1358
 mst 4
 ldci 4
 cup 2 l740
 ujp l1359
l1358
 mst 6
 ldci 134
i 9780
 cup 2 l26
 ldcn
 sroa 343
l1359
 ujp l1335
l1334
 chki 0 4
 ldci 0
 sbi
 xjp l1360
l1360
 ujp l1336
 ujp l1346
i 9790
 ujp l1357
 ujp l1351
 ujp l1354
l1335
 ujp l1361
l1333
 ldcn
 sroa 343
l1361
 ujp l1331
l1332
 retp
l1329=32
l1330=140
l1273
 ent 1 l1362
 ent 2 l1363
i 9800
 ldcb 0
 strb 0 32
 ldoi 18
 ldci 6
 equi
 ldoi 20
 ordi
 ldc( 5 6)
 inn
 and
i 9810
 fjp l1364
 ldoi 20
 ldci 6
 equi
 strb 0 32
 mst 5
 cup 0 l31
l1364
 mst 0
 lods 0 14
 ldc( 6)
i 9820
 uni
 cup 6 l1274
 lodb 0 32
 fjp l1365
 mst 3
 cup 0 l815
 ldoa 343
 ldoa 63
 equa
 fjp l1366
i 9830
 mst 3
 ldci 17
 cup 2 l740
 ujp l1367
l1366
 ldoa 343
 ldoa 61
 equa
 fjp l1368
 mst 3
 ldci 18
i 9840
 cup 2 l740
 ujp l1369
l1368
 mst 5
 ldci 134
 cup 2 l26
 ldcn
 sroa 343
l1369
l1367
l1365
l1370
 ldoi 18
 ldci 6
 equi
i 9850
 fjp l1371
 mst 3
 cup 0 l815
 lda 0 20
 lao 343
 mov 10
 ldoi 20
 stri 0 30
 mst 5
 cup 0 l31
i 9860
 mst 0
 lods 0 14
 ldc( 6)
 uni
 cup 6 l1274
 mst 3
 cup 0 l815
 loda 0 20
 ldcn
 neqa
i 9870
 ldoa 343
 ldcn
 neqa
 and
 fjp l1372
 lodi 0 30
 ordi
 ujp l1373
l1375
 loda 0 20
 ldoa 63
i 9880
 equa
 ldoa 343
 ldoa 63
 equa
 and
 fjp l1376
 mst 3
 ldci 2
 cup 2 l740
 ujp l1377
l1376
i 9890
 loda 0 20
 ldoa 63
 equa
 fjp l1378
 mst 3
 ldci 9
 cup 2 l740
 ldoa 61
 stra 0 20
 ujp l1379
l1378
i 9900
 ldoa 343
 ldoa 63
 equa
 fjp l1380
 mst 3
 ldci 10
 cup 2 l740
 ldoa 61
 sroa 343
l1380
l1379
 loda 0 20
i 9910
 ldoa 61
 equa
 ldoa 343
 ldoa 61
 equa
 and
 fjp l1381
 mst 3
 ldci 3
 cup 2 l740
i 9920
 ujp l1382
l1381
 loda 0 20
 indi 3
 ldci 3
 equi
 mst 4
 loda 0 20
 ldoa 343
 cup 4 l368
 and
i 9930
 fjp l1383
 mst 3
 ldci 28
 cup 2 l740
 ujp l1384
l1383
 mst 5
 ldci 134
 cup 2 l26
 ldcn
 sroa 343
l1384
l1382
l1377
i 9940
 ujp l1374
l1385
 loda 0 20
 ldoa 63
 equa
 ldoa 343
 ldoa 63
 equa
 and
 fjp l1386
 mst 3
i 9950
 ldci 21
 cup 2 l740
 ujp l1387
l1386
 loda 0 20
 ldoa 63
 equa
 fjp l1388
 mst 3
 ldci 9
 cup 2 l740
i 9960
 ldoa 61
 stra 0 20
 ujp l1389
l1388
 ldoa 343
 ldoa 63
 equa
 fjp l1390
 mst 3
 ldci 10
 cup 2 l740
i 9970
 ldoa 61
 sroa 343
l1390
l1389
 loda 0 20
 ldoa 61
 equa
 ldoa 343
 ldoa 61
 equa
 and
 fjp l1391
i 9980
 mst 3
 ldci 22
 cup 2 l740
 ujp l1392
l1391
 loda 0 20
 indi 3
 ldci 3
 equi
 mst 4
 loda 0 20
i 9990
 ldoa 343
 cup 4 l368
 and
 fjp l1393
 mst 3
 ldci 5
 cup 2 l740
 ujp l1394
l1393
 mst 5
 ldci 134
i10000
 cup 2 l26
 ldcn
 sroa 343
l1394
l1392
l1387
 ujp l1374
l1395
 loda 0 20
 ldoa 57
 equa
 ldoa 343
 ldoa 57
 equa
i10010
 and
 fjp l1396
 mst 3
 ldci 13
 cup 2 l740
 ujp l1397
l1396
 mst 5
 ldci 134
 cup 2 l26
 ldcn
i10020
 sroa 343
l1397
 ujp l1374
l1373
 chki 5 7
 ldci 5
 sbi
 xjp l1398
l1398
 ujp l1375
 ujp l1385
 ujp l1395
l1374
 ujp l1399
l1372
i10030
 ldcn
 sroa 343
l1399
 ujp l1370
l1371
 retp
l1362=33
l1363=152
l909
 ent 1 l1400
 ent 2 l1401
 mst 0
 lods 0 14
 ldc( 7)
 uni
i10040
 cup 6 l1273
 ldoi 18
 ldci 7
 equi
 fjp l1402
 ldoa 343
 ldcn
 neqa
 fjp l1403
 ldoa 343
i10050
 indi 3
 ldci 3
 leqi
 fjp l1404
 mst 2
 cup 0 l815
 ujp l1405
l1404
 mst 2
 cup 0 l859
l1405
l1403
 lda 0 20
i10060
 lao 343
 mov 10
 ldoi 20
 stri 0 30
 lodi 0 30
 ldci 14
 equi
 fjp l1406
 mst 3
 ldoa 343
i10070
 ldoa 63
 cup 4 l368
 not
 fjp l1407
 mst 2
 ldci 58
 ldoa 343
 cup 4 l803
l1407
l1406
 mst 4
 cup 0 l31
i10080
 mst 0
 lods 0 14
 cup 6 l1273
 ldoa 343
 ldcn
 neqa
 fjp l1408
 ldoa 343
 indi 3
 ldci 3
i10090
 leqi
 fjp l1409
 mst 2
 cup 0 l815
 ujp l1410
l1409
 mst 2
 cup 0 l859
l1410
l1408
 loda 0 20
 ldcn
 neqa
i10100
 ldoa 343
 ldcn
 neqa
 and
 fjp l1411
 lodi 0 30
 ldci 14
 equi
 fjp l1412
 ldoa 343
i10110
 indi 3
 ldci 3
 equi
 fjp l1413
 mst 3
 loda 0 20
 ldoa 343
 inda 5
 cup 4 l368
 fjp l1414
i10120
 mst 2
 ldci 11
 cup 2 l740
 ujp l1415
l1414
 mst 4
 ldci 129
 cup 2 l26
 ldcn
 sroa 343
l1415
 ujp l1416
l1413
i10130
 mst 4
 ldci 130
 cup 2 l26
 ldcn
 sroa 343
l1416
 ujp l1417
l1412
 loda 0 20
 ldoa 343
 neqa
 fjp l1418
i10140
 loda 0 20
 ldoa 63
 equa
 fjp l1419
 mst 2
 ldci 9
 cup 2 l740
 ldoa 61
 stra 0 20
 ujp l1420
l1419
i10150
 ldoa 343
 ldoa 63
 equa
 fjp l1421
 mst 2
 ldci 10
 cup 2 l740
 ldoa 61
 sroa 343
l1421
l1420
l1418
 mst 3
i10160
 loda 0 20
 ldoa 343
 cup 4 l368
 fjp l1422
 loda 0 20
 indi 1
 stri 0 33
 loda 0 20
 indi 3
 ordi
i10170
 ujp l1423
l1425
 loda 0 20
 ldoa 61
 equa
 fjp l1426
 ldcc 'r'
 strc 0 32
 ujp l1427
l1426
 loda 0 20
 ldoa 57
i10180
 equa
 fjp l1428
 ldcc 'b'
 strc 0 32
 ujp l1429
l1428
 loda 0 20
 ldoa 59
 equa
 fjp l1430
 ldcc 'c'
i10190
 strc 0 32
 ujp l1431
l1430
 ldcc 'i'
 strc 0 32
l1431
l1429
l1427
 ujp l1424
l1432
 lodi 0 30
 ordi
 ldc( 8 9 10 11)
 inn
 fjp l1433
i10200
 mst 4
 ldci 131
 cup 2 l26
l1433
 ldcc 'a'
 strc 0 32
 ujp l1424
l1434
 lodi 0 30
 ordi
 ldc( 8 11)
 inn
i10210
 fjp l1435
 mst 4
 ldci 132
 cup 2 l26
l1435
 ldcc 's'
 strc 0 32
 ujp l1424
l1436
 mst 3
 loda 0 20
 cup 2 l397
i10220
 not
 fjp l1437
 mst 4
 ldci 134
 cup 2 l26
l1437
 ldcc 'm'
 strc 0 32
 ujp l1424
l1438
 mst 4
 ldci 134
i10230
 cup 2 l26
 ldcc 'm'
 strc 0 32
 ujp l1424
l1439
 mst 4
 ldci 133
 cup 2 l26
 ldcc 'f'
 strc 0 32
 ujp l1424
l1423
i10240
 chki 0 6
 ldci 0
 sbi
 xjp l1440
l1440
 ujp l1425
 ujc
 ujp l1432
 ujp l1434
 ujp l1436
 ujp l1438
i10250
 ujp l1439
l1424
 lodi 0 30
 ordi
 ujp l1441
l1443
 mst 2
 ldci 53
 lodc 0 32
 ordc
 lodi 0 33
 cup 6 l757
i10260
 ujp l1442
l1444
 mst 2
 ldci 52
 lodc 0 32
 ordc
 lodi 0 33
 cup 6 l757
 ujp l1442
l1445
 mst 2
 ldci 49
i10270
 lodc 0 32
 ordc
 lodi 0 33
 cup 6 l757
 ujp l1442
l1446
 mst 2
 ldci 48
 lodc 0 32
 ordc
 lodi 0 33
i10280
 cup 6 l757
 ujp l1442
l1447
 mst 2
 ldci 55
 lodc 0 32
 ordc
 lodi 0 33
 cup 6 l757
 ujp l1442
l1448
 mst 2
i10290
 ldci 47
 lodc 0 32
 ordc
 lodi 0 33
 cup 6 l757
 ujp l1442
l1441
 chki 8 13
 ldci 8
 sbi
 xjp l1449
l1449
i10300
 ujp l1443
 ujp l1444
 ujp l1446
 ujp l1445
 ujp l1447
 ujp l1448
l1442
 ujp l1450
l1422
 mst 4
 ldci 129
 cup 2 l26
l1450
l1417
l1411
i10310
 ldoa 57
 sroa 343
 ldci 2
 sroi 345
l1402
 retp
l1400=35
l1401=236
l1451
 ent 1 l1452
 ent 2 l1453
 mst 1
 lods 1 14
 ldc( 17)
i10320
 uni
 loda 0 14
 cup 8 l910
 ldoi 18
 ldci 17
 equi
 fjp l1454
 ldoa 343
 ldcn
 neqa
i10330
 fjp l1455
 ldoi 347
 ldci 0
 neqi
 ldoa 343
 indi 3
 ldci 3
 grti
 ior
 fjp l1456
i10340
 mst 2
 cup 0 l859
l1456
l1455
 lda 0 16
 lao 343
 mov 10
 mst 4
 cup 0 l31
 mst 1
 lods 1 14
 cup 6 l909
i10350
 ldoa 343
 ldcn
 neqa
 fjp l1457
 ldoa 343
 indi 3
 ldci 3
 leqi
 fjp l1458
 mst 2
i10360
 cup 0 l815
 ujp l1459
l1458
 mst 2
 cup 0 l859
l1459
l1457
 loda 0 16
 ldcn
 neqa
 ldoa 343
 ldcn
 neqa
i10370
 and
 fjp l1460
 mst 3
 ldoa 61
 loda 0 16
 cup 4 l368
 ldoa 343
 ldoa 63
 equa
 and
i10380
 fjp l1461
 mst 2
 ldci 10
 cup 2 l740
 ldoa 61
 sroa 343
l1461
 mst 3
 loda 0 16
 ldoa 343
 cup 4 l368
i10390
 fjp l1462
 loda 0 16
 indi 3
 ordi
 ujp l1463
l1465
 ldob 52
 fjp l1466
 mst 2
 loda 0 16
 cup 2 l896
l1466
i10400
 mst 2
 lda 0 16
 cup 2 l845
 ujp l1464
l1467
 ldob 52
 fjp l1468
 mst 2
 ldci 45
 ldci 0
 ldci 32767
i10410
 ldoa 55
 cup 8 l811
l1468
 mst 2
 lda 0 16
 cup 2 l845
 ujp l1464
l1469
 mst 2
 lda 0 16
 cup 2 l845
 ujp l1464
l1470
i10420
 mst 2
 ldci 40
 loda 0 16
 indi 1
 cup 4 l744
 ujp l1464
l1471
 mst 4
 ldci 146
 cup 2 l26
 ujp l1464
l1463
i10430
 chki 0 6
 ldci 0
 sbi
 xjp l1472
l1472
 ujp l1465
 ujp l1465
 ujp l1467
 ujp l1469
 ujp l1470
 ujp l1470
i10440
 ujp l1471
l1464
 ujp l1473
l1462
 mst 4
 ldci 129
 cup 2 l26
l1473
l1460
 ujp l1474
l1454
 mst 4
 ldci 51
 cup 2 l26
l1474
 retp
l1452=26
l1453=128
l1475
i10450
 ent 1 l1476
 ent 2 l1477
 ldoi 18
 ldci 1
 equi
 fjp l1478
 ldcb 0
 strb 0 16
 ldoi 87
 stri 0 19
l1479
i10460
 lao 91
 lodi 0 19
 ixa 10
 indi 4
 ldci 0
 neqi
 fjp l1480
 lodi 0 19
 ldci 1
 sbi
i10470
 stri 0 19
 ujp l1479
l1480
 lodi 0 19
 stri 0 17
l1481
 lao 91
 lodi 0 19
 ixa 10
 inda 2
 stra 0 14
l1482
 loda 0 14
i10480
 ldcn
 neqa
 lodb 0 16
 not
 and
 fjp l1483
 loda 0 14
 stra 0 21
 loda 0 21
 indi 5
i10490
 ldoi 23
 equi
 fjp l1484
 ldcb 1
 strb 0 16
 lodi 0 19
 lodi 0 17
 equi
 fjp l1485
 mst 2
i10500
 ldci 57
 loda 0 21
 indi 3
 cup 4 l888
 ujp l1486
l1485
 mst 4
 ldci 399
 cup 2 l26
l1486
 ujp l1487
l1484
 loda 0 21
i10510
 inda 0
 stra 0 14
l1487
 ujp l1482
l1483
 lodi 0 19
 ldci 1
 sbi
 stri 0 19
 lodb 0 16
 lodi 0 19
 ldci 0
i10520
 equi
 ior
 fjp l1481
 lodb 0 16
 not
 fjp l1488
 mst 4
 ldci 167
 cup 2 l26
l1488
 mst 4
i10530
 cup 0 l31
 ujp l1489
l1478
 mst 4
 ldci 15
 cup 2 l26
l1489
 retp
l1476=23
l1477=50
l1490
 ent 1 l1491
 ent 2 l1492
l1493
l1494
 mst 2
 lods 1 14
i10540
 ldc( 13 39)
 uni
 cup 6 l907
 ldoi 18
 ordi
 ldos 359
 inn
 not
 fjp l1494
 ldoi 18
i10550
 ldci 13
 neqi
 strb 3 26
 lodb 3 26
 not
 fjp l1495
 mst 4
 cup 0 l31
l1495
 lodb 3 26
 fjp l1493
i10560
 ldoi 18
 ldci 39
 equi
 fjp l1496
 mst 4
 cup 0 l31
 ujp l1497
l1496
 mst 4
 ldci 13
 cup 2 l26
l1497
i10570
 retp
l1491=14
l1492=32
l1498
 ent 1 l1499
 ent 2 l1500
 mst 1
 lods 1 14
 ldc( 46)
 uni
 cup 6 l909
 mst 4
 lda 0 16
i10580
 cup 2 l320
 mst 2
 lodi 0 16
 cup 2 l882
 ldoi 18
 ldci 46
 equi
 fjp l1501
 mst 4
 cup 0 l31
i10590
 ujp l1502
l1501
 mst 4
 ldci 52
 cup 2 l26
l1502
 mst 2
 lods 1 14
 ldc( 40)
 uni
 cup 6 l907
 ldoi 18
i10600
 ldci 40
 equi
 fjp l1503
 mst 4
 lda 0 14
 cup 2 l320
 mst 2
 ldci 57
 lodi 0 14
 cup 4 l888
i10610
 mst 2
 lodi 0 16
 cup 2 l903
 mst 4
 cup 0 l31
 mst 2
 lods 1 14
 cup 6 l907
 mst 2
 lodi 0 14
i10620
 cup 2 l903
 ujp l1504
l1503
 mst 2
 lodi 0 16
 cup 2 l903
l1504
 retp
l1499=18
l1500=86
l1505
 ent 1 l1507
 ent 2 l1508
 mst 1
 lods 1 14
i10630
 ldc( 12 16 42)
 uni
 cup 6 l909
 mst 2
 cup 0 l815
 mst 4
 lda 0 35
 cup 2 l320
 ldoa 343
 stra 0 16
i10640
 loda 0 16
 ldcn
 neqa
 fjp l1509
 loda 0 16
 indi 3
 ldci 0
 neqi
 loda 0 16
 ldoa 61
i10650
 equa
 ior
 fjp l1510
 mst 4
 ldci 144
 cup 2 l26
 ldcn
 stra 0 16
 ujp l1511
l1510
 mst 3
i10660
 loda 0 16
 ldoa 63
 cup 4 l368
 not
 fjp l1512
 mst 2
 ldci 58
 loda 0 16
 cup 4 l803
l1512
l1511
l1509
 mst 2
i10670
 ldci 57
 lodi 0 35
 cup 4 l888
 ldoi 18
 ldci 42
 equi
 fjp l1513
 mst 4
 cup 0 l31
 ujp l1514
l1513
i10680
 mst 4
 ldci 8
 cup 2 l26
l1514
 ldcn
 stra 0 24
 mst 4
 lda 0 37
 cup 2 l320
l1515
 ldcn
 stra 0 18
i10690
 mst 4
 lda 0 33
 cup 2 l320
 ldoi 18
 ordi
 ldc( 13 39)
 inn
 not
 fjp l1516
l1517
 mst 3
i10700
 lods 1 14
 ldc( 12 16)
 uni
 lda 0 14
 lda 0 26
 cup 10 l331
 loda 0 16
 ldcn
 neqa
 fjp l1518
i10710
 mst 3
 loda 0 16
 loda 0 14
 cup 4 l368
 fjp l1519
 loda 0 24
 stra 0 22
 ldcn
 stra 0 20
l1520
 loda 0 22
i10720
 ldcn
 neqa
 fjp l1521
 loda 0 22
 stra 0 39
 loda 0 39
 indi 4
 lodi 0 27
 leqi
 fjp l1522
i10730
 loda 0 39
 indi 4
 lodi 0 27
 equi
 fjp l1523
 mst 4
 ldci 156
 cup 2 l26
l1523
 ujp l1506
l1522
 loda 0 22
i10740
 stra 0 20
 loda 0 39
 inda 0
 stra 0 22
 ujp l1520
l1521
l1506
 lda 0 18
 ldci 6
 csp         new
 loda 0 18
 stra 0 39
i10750
 loda 0 39
 loda 0 22
 stoa
 loda 0 39
 inca 4
 lodi 0 27
 stoi
 loda 0 39
 inca 2
 lodi 0 33
i10760
 stoi
 loda 0 20
 ldcn
 equa
 fjp l1524
 loda 0 18
 stra 0 24
 ujp l1525
l1524
 loda 0 20
 loda 0 18
i10770
 stoa
l1525
 ujp l1526
l1519
 mst 4
 ldci 147
 cup 2 l26
l1526
l1518
 ldoi 18
 ldci 12
 neqi
 strb 3 26
 lodb 3 26
i10780
 not
 fjp l1527
 mst 4
 cup 0 l31
l1527
 lodb 3 26
 fjp l1517
 ldoi 18
 ldci 16
 equi
 fjp l1528
i10790
 mst 4
 cup 0 l31
 ujp l1529
l1528
 mst 4
 ldci 5
 cup 2 l26
l1529
 mst 2
 lodi 0 33
 cup 2 l903
l1530
 mst 2
i10800
 lods 1 14
 ldc( 13)
 uni
 cup 6 l907
 ldoi 18
 ordi
 ldos 359
 inn
 not
 fjp l1530
i10810
 loda 0 18
 ldcn
 neqa
 fjp l1531
 mst 2
 ldci 57
 lodi 0 37
 cup 4 l888
l1531
l1516
 ldoi 18
 ldci 13
i10820
 neqi
 strb 3 26
 lodb 3 26
 not
 fjp l1532
 mst 4
 cup 0 l31
l1532
 lodb 3 26
 fjp l1515
 mst 2
i10830
 lodi 0 35
 cup 2 l903
 loda 0 24
 ldcn
 neqa
 fjp l1533
 loda 0 24
 indi 4
 stri 0 29
 loda 0 24
i10840
 stra 0 22
 ldcn
 stra 0 24
l1534
 loda 0 22
 inda 0
 stra 0 20
 loda 0 22
 loda 0 24
 stoa
 loda 0 22
i10850
 stra 0 24
 loda 0 20
 stra 0 22
 loda 0 22
 ldcn
 equa
 fjp l1534
 loda 0 24
 indi 4
 stri 0 31
i10860
 lodi 0 29
 lodi 0 31
 sbi
 ldci 1000
 lesi
 fjp l1535
 mst 2
 ldci 45
 lodi 0 31
 lodi 0 29
i10870
 ldoa 63
 cup 8 l811
 mst 2
 ldci 51
 ldci 1
 lodi 0 31
 cup 6 l757
 mst 2
 ldci 21
 cup 2 l740
i10880
 mst 4
 lda 0 35
 cup 2 l320
 mst 2
 ldci 44
 lodi 0 35
 cup 4 l888
 mst 2
 lodi 0 35
 cup 2 l903
l1536
i10890
 loda 0 24
 stra 0 39
l1537
 loda 0 39
 indi 4
 lodi 0 31
 grti
 fjp l1538
 mst 2
 ldci 60
 cup 2 l740
i10900
 lodi 0 31
 ldci 1
 adi
 stri 0 31
 ujp l1537
l1538
 mst 2
 ldci 57
 loda 0 39
 indi 2
 cup 4 l888
i10910
 loda 0 39
 inda 0
 stra 0 24
 lodi 0 31
 ldci 1
 adi
 stri 0 31
 loda 0 24
 ldcn
 equa
i10920
 fjp l1536
 mst 2
 lodi 0 37
 cup 2 l903
 ujp l1539
l1535
 mst 4
 ldci 157
 cup 2 l26
l1539
l1533
 ldoi 18
 ldci 39
i10930
 equi
 fjp l1540
 mst 4
 cup 0 l31
 ujp l1541
l1540
 mst 4
 ldci 13
 cup 2 l26
l1541
 retp
l1507=41
l1508=266
l1542
 ent 1 l1543
i10940
 ent 2 l1544
 mst 4
 lda 0 14
 cup 2 l320
 mst 2
 lodi 0 14
 cup 2 l903
l1545
 mst 2
 lods 1 14
 ldc( 13 41)
i10950
 uni
 cup 6 l907
 ldoi 18
 ordi
 ldos 359
 inn
 fjp l1546
 mst 4
 ldci 14
 cup 2 l26
l1546
i10960
 ldoi 18
 ordi
 ldos 359
 inn
 not
 fjp l1545
l1547
 ldoi 18
 ldci 13
 equi
 fjp l1548
i10970
 mst 4
 cup 0 l31
l1549
 mst 2
 lods 1 14
 ldc( 13 41)
 uni
 cup 6 l907
 ldoi 18
 ordi
 ldos 359
i10980
 inn
 fjp l1550
 mst 4
 ldci 14
 cup 2 l26
l1550
 ldoi 18
 ordi
 ldos 359
 inn
 not
i10990
 fjp l1549
 ujp l1547
l1548
 ldoi 18
 ldci 41
 equi
 fjp l1551
 mst 4
 cup 0 l31
 mst 1
 lods 1 14
i11000
 cup 6 l909
 mst 2
 lodi 0 14
 cup 2 l882
 ujp l1552
l1551
 mst 4
 ldci 53
 cup 2 l26
l1552
 retp
l1543=16
l1544=68
l1553
 ent 1 l1554
i11010
 ent 2 l1555
 mst 4
 lda 0 16
 cup 2 l320
 mst 2
 lodi 0 16
 cup 2 l903
 mst 1
 lods 1 14
 ldc( 43)
i11020
 uni
 cup 6 l909
 mst 4
 lda 0 14
 cup 2 l320
 mst 2
 lodi 0 14
 cup 2 l882
 ldoi 18
 ldci 43
i11030
 equi
 fjp l1556
 mst 4
 cup 0 l31
 ujp l1557
l1556
 mst 4
 ldci 54
 cup 2 l26
l1557
 mst 2
 lods 1 14
i11040
 cup 6 l907
 mst 2
 ldci 57
 lodi 0 16
 cup 4 l888
 mst 2
 lodi 0 14
 cup 2 l903
 retp
l1554=18
l1555=74
l1558
 ent 1 l1559
i11050
 ent 2 l1560
 ldoi 43
 stri 0 30
 ldcn
 stra 0 14
 ldci 1
 stri 0 16
 ldci 0
 stri 0 18
 ldoi 85
i11060
 stri 0 20
 ldci 0
 stri 0 22
 ldcc 'i'
 strc 0 32
 ldoi 18
 ldci 0
 equi
 fjp l1561
 mst 4
i11070
 ldc( 2)
 lda 1 20
 cup 8 l163
 loda 1 20
 stra 0 33
 loda 0 33
 inda 12
 stra 0 14
 ldci 1
 stri 0 16
i11080
 loda 0 33
 indi 18
 ldci 0
 equi
 fjp l1562
 ldci 0
 stri 0 18
 loda 0 33
 indi 20
 stri 0 20
i11090
 loda 0 33
 indi 22
 stri 0 22
 ujp l1563
l1562
 mst 4
 ldci 155
 cup 2 l26
 ldcn
 stra 0 14
l1563
 loda 0 14
i11100
 ldoa 57
 equa
 fjp l1564
 ldcc 'b'
 strc 0 32
 ujp l1565
l1564
 loda 0 14
 ldoa 59
 equa
 fjp l1566
i11110
 ldcc 'c'
 strc 0 32
l1566
l1565
 loda 0 14
 ldcn
 neqa
 fjp l1567
 loda 0 14
 indi 3
 ldci 1
 grti
i11120
 mst 3
 ldoa 61
 loda 0 14
 cup 4 l368
 ior
 fjp l1568
 mst 4
 ldci 143
 cup 2 l26
 ldcn
i11130
 stra 0 14
l1568
l1567
 mst 4
 cup 0 l31
 ujp l1569
l1561
 mst 4
 ldci 2
 cup 2 l26
 mst 3
 lods 1 14
 ldc( 17 43 44 45)
i11140
 uni
 cup 6 l324
l1569
 ldoi 18
 ldci 17
 equi
 fjp l1570
 mst 4
 cup 0 l31
 mst 1
 lods 1 14
i11150
 ldc( 43 44 45)
 uni
 cup 6 l909
 ldoa 343
 ldcn
 neqa
 fjp l1571
 ldoa 343
 indi 3
 ldci 0
i11160
 neqi
 fjp l1572
 mst 4
 ldci 144
 cup 2 l26
 ujp l1573
l1572
 mst 3
 loda 0 14
 ldoa 343
 cup 4 l368
i11170
 fjp l1574
 mst 2
 cup 0 l815
 mst 2
 lda 0 14
 cup 2 l845
 ujp l1575
l1574
 mst 4
 ldci 145
 cup 2 l26
l1575
l1573
l1571
i11180
 ujp l1576
l1570
 mst 4
 ldci 51
 cup 2 l26
 mst 3
 lods 1 14
 ldc( 43 44 45)
 uni
 cup 6 l324
l1576
 ldoi 18
i11190
 ordi
 ldc( 44 45)
 inn
 fjp l1577
 ldoi 18
 stri 0 24
 mst 4
 cup 0 l31
 mst 1
 lods 1 14
i11200
 ldc( 43)
 uni
 cup 6 l909
 ldoa 343
 ldcn
 neqa
 fjp l1578
 ldoa 343
 indi 3
 ldci 0
i11210
 neqi
 fjp l1579
 mst 4
 ldci 144
 cup 2 l26
 ujp l1580
l1579
 mst 3
 loda 0 14
 ldoa 343
 cup 4 l368
i11220
 fjp l1581
 mst 2
 cup 0 l815
 mst 3
 loda 0 14
 ldoa 63
 cup 4 l368
 not
 fjp l1582
 mst 2
i11230
 ldci 58
 ldoa 343
 cup 4 l803
l1582
 mst 4
 ldoa 63
 lao 43
 cup 4 l223
 mst 2
 ldci 56
 ldci 0
i11240
 ldoi 43
 ldoa 63
 cup 8 l811
 mst 4
 lda 0 26
 cup 2 l320
 mst 2
 lodi 0 26
 cup 2 l903
 lao 343
i11250
 lda 0 14
 mov 10
 mst 2
 cup 0 l815
 mst 3
 ldoa 343
 ldoa 63
 cup 4 l368
 not
 fjp l1583
i11260
 mst 2
 ldci 58
 ldoa 343
 cup 4 l803
l1583
 mst 2
 ldci 54
 ldci 0
 ldoi 43
 ldoa 63
 cup 8 l811
i11270
 ldoi 43
 ldci 2
 adi
 sroi 43
 ldoi 43
 lodi 2 844
 grti
 fjp l1584
 ldoi 43
 stri 2 844
l1584
i11280
 lodi 0 24
 ldci 44
 equi
 fjp l1585
 mst 2
 ldci 52
 lodc 0 32
 ordc
 ldci 1
 cup 6 l757
i11290
 ujp l1586
l1585
 mst 2
 ldci 48
 lodc 0 32
 ordc
 ldci 1
 cup 6 l757
l1586
 ujp l1587
l1581
 mst 4
 ldci 145
i11300
 cup 2 l26
l1587
l1580
l1578
 ujp l1588
l1577
 mst 4
 ldci 55
 cup 2 l26
 mst 3
 lods 1 14
 ldc( 43)
 uni
 cup 6 l324
l1588
i11310
 mst 4
 lda 0 28
 cup 2 l320
 mst 2
 ldci 33
 lodi 0 28
 cup 4 l888
 ldoi 18
 ldci 43
 equi
i11320
 fjp l1589
 mst 4
 cup 0 l31
 ujp l1590
l1589
 mst 4
 ldci 54
 cup 2 l26
l1590
 mst 2
 lods 1 14
 cup 6 l907
i11330
 lao 343
 lda 0 14
 mov 10
 mst 2
 cup 0 l815
 lodi 0 24
 ldci 44
 equi
 fjp l1591
 mst 2
i11340
 ldci 34
 ldci 1
 ldoa 343
 cup 6 l807
 ujp l1592
l1591
 mst 2
 ldci 31
 ldci 1
 ldoa 343
 cup 6 l807
l1592
i11350
 mst 2
 lda 0 14
 cup 2 l845
 mst 2
 ldci 57
 lodi 0 26
 cup 4 l888
 mst 2
 lodi 0 28
 cup 2 l903
i11360
 lodi 0 30
 sroi 43
 retp
l1559=35
l1560=374
l1593
 ent 1 l1594
 ent 2 l1595
 ldci 0
 stri 0 16
 ldoi 43
 stri 0 18
l1596
 ldoi 18
i11370
 ldci 0
 equi
 fjp l1597
 mst 4
 ldc( 2 3)
 lda 0 14
 cup 8 l163
 mst 4
 cup 0 l31
 ujp l1598
l1597
i11380
 mst 4
 ldci 2
 cup 2 l26
 ldoa 75
 stra 0 14
l1598
 mst 1
 lods 1 14
 ldc( 12 43)
 uni
 loda 0 14
i11390
 cup 8 l910
 ldoa 343
 ldcn
 neqa
 fjp l1599
 ldoa 343
 indi 3
 ldci 5
 equi
 fjp l1600
i11400
 ldoi 87
 ldci 20
 lesi
 fjp l1601
 ldoi 87
 ldci 1
 adi
 sroi 87
 lodi 0 16
 ldci 1
i11410
 adi
 stri 0 16
 lao 91
 ldoi 87
 ixa 10
 stra 0 20
 loda 0 20
 ldoa 343
 inda 5
 stoa
i11420
 loda 0 20
 inca 2
 ldcn
 stoa
 ldoi 347
 ldci 0
 equi
 fjp l1602
 lao 91
 ldoi 87
i11430
 ixa 10
 stra 0 20
 loda 0 20
 inca 4
 ldci 1
 stoi
 loda 0 20
 inca 6
 ldoi 349
 stoi
i11440
 loda 0 20
 inca 8
 ldoi 351
 stoi
 ujp l1603
l1602
 mst 2
 cup 0 l859
 mst 4
 ldoa 55
 lao 43
i11450
 cup 4 l223
 mst 2
 ldci 56
 ldci 0
 ldoi 43
 ldoa 55
 cup 8 l811
 lao 91
 ldoi 87
 ixa 10
i11460
 stra 0 20
 loda 0 20
 inca 4
 ldci 2
 stoi
 loda 0 20
 inca 6
 ldoi 43
 stoi
 ldoi 43
i11470
 ldci 2
 adi
 sroi 43
 ldoi 43
 lodi 2 844
 grti
 fjp l1604
 ldoi 43
 stri 2 844
l1604
l1603
 ujp l1605
l1601
i11480
 mst 4
 ldci 250
 cup 2 l26
l1605
 ujp l1606
l1600
 mst 4
 ldci 140
 cup 2 l26
l1606
l1599
 ldoi 18
 ldci 12
 neqi
i11490
 strb 3 26
 lodb 3 26
 not
 fjp l1607
 mst 4
 cup 0 l31
l1607
 lodb 3 26
 fjp l1596
 ldoi 18
 ldci 43
i11500
 equi
 fjp l1608
 mst 4
 cup 0 l31
 ujp l1609
l1608
 mst 4
 ldci 54
 cup 2 l26
l1609
 mst 2
 lods 1 14
i11510
 cup 6 l907
 ldoi 87
 lodi 0 16
 sbi
 sroi 87
 lodi 0 18
 sroi 43
 retp
l1594=22
l1595=116
l907
 ent 1 l1610
 ent 2 l1611
i11520
 ldoi 18
 ldci 1
 equi
 fjp l1612
 lao 91
 ldoi 85
 ixa 10
 inda 2
 stra 0 22
l1613
 loda 0 22
i11530
 ldcn
 neqa
 fjp l1614
 loda 0 22
 stra 0 24
 loda 0 24
 indi 5
 ldoi 23
 equi
 fjp l1615
i11540
 loda 0 24
 indb 2
 fjp l1616
 mst 3
 ldci 165
 cup 2 l26
l1616
 mst 1
 loda 0 24
 indi 3
 cup 2 l903
i11550
 loda 0 24
 inca 2
 ldcb 1
 stob
 ujp l908
 ujp l1617
l1615
 loda 0 24
 inda 0
 stra 0 22
l1617
 ujp l1613
l1614
i11560
 mst 3
 ldci 167
 cup 2 l26
l908
 mst 3
 cup 0 l31
 ldoi 18
 ldci 16
 equi
 fjp l1618
 mst 3
i11570
 cup 0 l31
 ujp l1619
l1618
 mst 3
 ldci 5
 cup 2 l26
l1619
l1612
 ldoi 18
 ordi
 lods 0 14
 ldc( 0)
 uni
i11580
 inn
 not
 fjp l1620
 mst 3
 ldci 6
 cup 2 l26
 mst 2
 lods 0 14
 cup 6 l324
l1620
 ldoi 18
i11590
 ordi
 ldos 359
 ldc( 0)
 uni
 inn
 fjp l1621
 ldoi 18
 ordi
 ujp l1622
l1624
 mst 3
i11600
 ldc( 2 3 4 5)
 lda 0 20
 cup 8 l163
 mst 3
 cup 0 l31
 loda 0 20
 indi 16
 ldci 4
 equi
 fjp l1625
i11610
 mst 0
 lods 0 14
 loda 0 20
 cup 8 l975
 ujp l1626
l1625
 mst 0
 loda 0 20
 cup 2 l1451
l1626
 ujp l1623
l1627
 mst 3
i11620
 cup 0 l31
 mst 0
 cup 0 l1490
 ujp l1623
l1628
 mst 3
 cup 0 l31
 mst 0
 cup 0 l1475
 ujp l1623
l1629
 mst 3
i11630
 cup 0 l31
 mst 0
 cup 0 l1498
 ujp l1623
l1630
 mst 3
 cup 0 l31
 mst 0
 cup 0 l1505
 ujp l1623
l1631
 mst 3
i11640
 cup 0 l31
 mst 0
 cup 0 l1553
 ujp l1623
l1632
 mst 3
 cup 0 l31
 mst 0
 cup 0 l1542
 ujp l1623
l1633
 mst 3
i11650
 cup 0 l31
 mst 0
 cup 0 l1558
 ujp l1623
l1634
 mst 3
 cup 0 l31
 mst 0
 cup 0 l1593
 ujp l1623
l1622
 chki 0 38
i11660
 ldci 0
 sbi
 xjp l1635
l1635
 ujp l1624
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
i11670
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
i11680
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
 ujc
i11690
 ujc
 ujc
 ujc
 ujc
 ujp l1627
 ujp l1629
 ujp l1630
 ujp l1632
 ujp l1631
 ujp l1633
i11700
 ujp l1634
 ujp l1628
l1623
 ldoi 18
 ordi
 ldc( 13 39 40 41)
 inn
 not
 fjp l1636
 mst 3
 ldci 6
i11710
 cup 2 l26
 mst 2
 lods 0 14
 cup 6 l324
l1636
l1621
 retp
l1610=26
l1611=92
l731
 ent 1 l1637
 ent 2 l1638
 loda 1 22
 ldcn
 neqa
i11720
 fjp l1639
 loda 1 22
 indi 22
 stri 0 834
 ujp l1640
l1639
 mst 2
 lda 0 834
 cup 2 l320
l1640
 ldci 0
 stri 0 830
i11730
 ldci 14
 stri 0 838
 ldci 14
 stri 0 836
 mst 0
 lodi 0 834
 cup 2 l903
 mst 2
 lda 0 832
 cup 2 l320
i11740
 mst 2
 lda 0 840
 cup 2 l320
 mst 0
 ldci 32
 ldci 1
 lodi 0 832
 cup 6 l892
 mst 0
 ldci 32
i11750
 ldci 2
 lodi 0 840
 cup 6 l892
 loda 1 22
 ldcn
 neqa
 fjp l1641
 ldci 14
 stri 0 842
 loda 1 22
i11760
 inda 14
 stra 0 846
l1642
 loda 0 846
 ldcn
 neqa
 fjp l1643
 loda 0 846
 stra 0 850
 mst 2
 ldoa 65
i11770
 lda 0 842
 cup 4 l223
 loda 0 850
 indi 16
 ldci 2
 equi
 fjp l1644
 loda 0 850
 inda 12
 ldcn
i11780
 neqa
 fjp l1645
 loda 0 850
 inda 12
 indi 3
 ldci 3
 grti
 fjp l1646
 loda 0 850
 indi 18
i11790
 ldci 0
 equi
 fjp l1647
 mst 0
 ldci 50
 ldci 0
 loda 0 850
 indi 22
 cup 6 l757
 mst 0
i11800
 ldci 54
 ldci 0
 lodi 0 842
 ldoa 55
 cup 8 l811
 mst 0
 ldci 40
 loda 0 850
 inda 12
 indi 1
i11810
 cup 4 l744
l1647
 lodi 0 842
 ldci 2
 adi
 stri 0 842
 ujp l1648
l1646
 lodi 0 842
 loda 0 850
 inda 12
 indi 1
i11820
 adi
 stri 0 842
l1648
l1645
l1644
 loda 0 846
 inda 14
 stra 0 846
 ujp l1642
l1643
l1641
 ldoi 43
 stri 0 844
l1649
l1650
 mst 0
 lods 0 14
i11830
 ldc( 13 39)
 uni
 cup 6 l907
 ldoi 18
 ordi
 ldos 359
 inn
 not
 fjp l1650
 ldoi 18
i11840
 ldci 13
 neqi
 strb 1 26
 lodb 1 26
 not
 fjp l1651
 mst 2
 cup 0 l31
l1651
 lodb 1 26
 fjp l1649
i11850
 ldoi 18
 ldci 39
 equi
 fjp l1652
 mst 2
 cup 0 l31
 ujp l1653
l1652
 mst 2
 ldci 13
 cup 2 l26
l1653
i11860
 lao 91
 ldoi 87
 ixa 10
 inda 2
 stra 0 848
l1654
 loda 0 848
 ldcn
 neqa
 fjp l1655
 loda 0 848
i11870
 stra 0 850
 loda 0 850
 indb 2
 not
 fjp l1656
 mst 2
 ldci 168
 cup 2 l26
 lda 2 15
 csp         wln
i11880
 lca' label '
 ldci 7
 ldci 7
 lda 2 15
 csp         wrs
 loda 0 850
 indi 5
 ldci 10
 lda 2 15
 csp         wri
i11890
 lda 2 15
 csp         wln
 ldcc ' '
 ldoi 39
 ldci 16
 adi
 lda 2 15
 csp         wrc
l1656
 loda 0 850
 inda 0
i11900
 stra 0 848
 ujp l1654
l1655
 loda 1 22
 ldcn
 neqa
 fjp l1657
 loda 1 22
 inda 12
 ldcn
 equa
i11910
 fjp l1658
 mst 0
 ldci 42
 ldcc 'p'
 ordc
 cup 4 l744
 ujp l1659
l1658
 mst 0
 ldci 42
 loda 1 22
i11920
 inda 12
 cup 4 l803
l1659
 mst 2
 ldoa 65
 lda 0 844
 cup 4 l223
 ldob 48
 fjp l1660
 ldcc 'l'
 ldci 1
i11930
 lda 2 17
 csp         wrc
 lodi 0 832
 ldci 1
 lda 2 17
 csp         wri
 ldcc '='
 ldci 1
 lda 2 17
 csp         wrc
i11940
 lodi 0 844
 ldci 1
 lda 2 17
 csp         wri
 lda 2 17
 csp         wln
 ldcc 'l'
 ldci 1
 lda 2 17
 csp         wrc
i11950
 lodi 0 840
 ldci 1
 lda 2 17
 csp         wri
 ldcc '='
 ldci 1
 lda 2 17
 csp         wrc
 lodi 0 836
 ldci 1
i11960
 lda 2 17
 csp         wri
 lda 2 17
 csp         wln
l1660
 ujp l1661
l1657
 mst 0
 ldci 42
 ldcc 'p'
 ordc
 cup 4 l744
i11970
 mst 2
 ldoa 65
 lda 0 844
 cup 4 l223
 ldob 48
 fjp l1662
 ldcc 'l'
 ldci 1
 lda 2 17
 csp         wrc
i11980
 lodi 0 832
 ldci 1
 lda 2 17
 csp         wri
 ldcc '='
 ldci 1
 lda 2 17
 csp         wrc
 lodi 0 844
 ldci 1
i11990
 lda 2 17
 csp         wri
 lda 2 17
 csp         wln
 ldcc 'l'
 ldci 1
 lda 2 17
 csp         wrc
 lodi 0 840
 ldci 1
i12000
 lda 2 17
 csp         wri
 ldcc '='
 ldci 1
 lda 2 17
 csp         wrc
 lodi 0 836
 ldci 1
 lda 2 17
 csp         wri
i12010
 lda 2 17
 csp         wln
 ldcc 'q'
 ldci 1
 lda 2 17
 csp         wrc
 lda 2 17
 csp         wln
l1662
 ldci 0
 sroi 41
i12020
 mst 0
 ldci 41
 ldci 0
 cup 4 l744
 mst 0
 ldci 46
 ldci 0
 lodi 0 834
 cup 6 l892
 mst 0
i12030
 ldci 29
 cup 2 l740
 ldob 48
 fjp l1663
 ldcc 'q'
 ldci 1
 lda 2 17
 csp         wrc
 lda 2 17
 csp         wln
l1663
i12040
 lda 0 22
 lao 27
 mov 8
l1664
 ldoa 81
 ldcn
 neqa
 fjp l1665
 ldoa 81
 stra 0 850
 loda 0 850
i12050
 lca'input   '
 equm 8
 loda 0 850
 lca'output  '
 equm 8
 ior
 loda 0 850
 lca'prd     '
 equm 8
 ior
i12060
 loda 0 850
 lca'prr     '
 equm 8
 ior
 not
 fjp l1666
 lao 27
 loda 0 850
 mov 8
 mst 2
i12070
 ldc( 2)
 lda 0 20
 cup 8 l163
 loda 0 20
 inda 12
 ldcn
 neqa
 fjp l1667
 loda 0 20
 inda 12
i12080
 indi 3
 ldci 6
 neqi
 fjp l1668
 lda 2 15
 csp         wln
 ldcc ' '
 ldci 8
 lda 2 15
 csp         wrc
i12090
 lca'undeclared '
 ldci 11
 ldci 11
 lda 2 15
 csp         wrs
 lca'external '
 ldci 9
 ldci 9
 lda 2 15
 csp         wrs
i12100
 lca'file'
 ldci 4
 ldci 4
 lda 2 15
 csp         wrs
 ldoa 81
 ldci 8
 ldci 8
 lda 2 15
 csp         wrs
i12110
 lda 2 15
 csp         wln
 ldcc ' '
 ldoi 39
 ldci 16
 adi
 lda 2 15
 csp         wrc
l1668
l1667
l1666
 ldoa 81
 inda 8
i12120
 sroa 81
 ujp l1664
l1665
 lao 27
 lda 0 22
 mov 8
 ldob 47
 fjp l1669
 lda 2 15
 csp         wln
 mst 2
i12130
 ldcb 1
 cup 1 l226
l1669
l1661
 retp
l1637=852
l1638=290
l323
 ent 1 l1670
 ent 2 l1671
 ldcb 1
 srob 51
l1672
 ldoi 18
 ldci 18
 equi
i12140
 fjp l1673
 mst 1
 cup 0 l31
 mst 0
 cup 0 l554
l1673
 ldoi 18
 ldci 19
 equi
 fjp l1674
 mst 1
i12150
 cup 0 l31
 mst 0
 cup 0 l569
l1674
 ldoi 18
 ldci 20
 equi
 fjp l1675
 mst 1
 cup 0 l31
 mst 0
i12160
 cup 0 l580
l1675
 ldoi 18
 ldci 21
 equi
 fjp l1676
 mst 1
 cup 0 l31
 mst 0
 cup 0 l600
l1676
l1677
 ldoi 18
i12170
 ordi
 ldc( 22 24)
 inn
 fjp l1678
 ldoi 18
 stri 0 24
 mst 1
 cup 0 l31
 mst 0
 lodi 0 24
i12180
 cup 2 l619
 ujp l1677
l1678
 ldoi 18
 ldci 31
 neqi
 fjp l1679
 mst 1
 ldci 18
 cup 2 l26
 mst 0
i12190
 lods 0 14
 cup 6 l324
l1679
 ldoi 18
 ordi
 ldos 359
 inn
 lao 14
 eof
 ior
 fjp l1672
i12200
 ldcb 0
 srob 51
 ldoi 18
 ldci 31
 equi
 fjp l1680
 mst 1
 cup 0 l31
 ujp l1681
l1680
 mst 1
i12210
 ldci 17
 cup 2 l26
l1681
l1682
 mst 0
 lods 0 14
 ldc( 33)
 uni
 cup 6 l731
 ldoi 18
 lodi 0 20
 neqi
i12220
 fjp l1683
 mst 1
 ldci 6
 cup 2 l26
 mst 0
 lods 0 14
 cup 6 l324
l1683
 ldoi 18
 lodi 0 20
 equi
i12230
 ldoi 18
 ordi
 ldos 377
 inn
 ior
 lao 14
 eof
 ior
 fjp l1682
 retp
l1670=27
l1671=74
l1684
i12240
 ent 1 l1685
 ent 2 l1686
 ldoi 18
 ldci 23
 equi
 fjp l1687
 mst 1
 cup 0 l31
 ldoi 18
 ldci 0
i12250
 neqi
 fjp l1688
 mst 1
 ldci 2
 cup 2 l26
l1688
 mst 1
 cup 0 l31
 ldoi 18
 ordi
 ldc( 8 13)
i12260
 inn
 not
 fjp l1689
 mst 1
 ldci 14
 cup 2 l26
l1689
 ldoi 18
 ldci 8
 equi
 fjp l1690
l1691
i12270
 mst 1
 cup 0 l31
 ldoi 18
 ldci 0
 equi
 fjp l1692
 lda 0 20
 ldci 10
 csp         new
 loda 0 20
i12280
 stra 0 22
 loda 0 22
 lao 27
 mov 8
 loda 0 22
 inca 8
 ldoa 81
 stoa
 loda 0 20
 sroa 81
i12290
 mst 1
 cup 0 l31
 ldoi 18
 ordi
 ldc( 9 12)
 inn
 not
 fjp l1693
 mst 1
 ldci 20
i12300
 cup 2 l26
l1693
 ujp l1694
l1692
 mst 1
 ldci 2
 cup 2 l26
l1694
 ldoi 18
 ldci 12
 neqi
 fjp l1691
 ldoi 18
i12310
 ldci 9
 neqi
 fjp l1695
 mst 1
 ldci 4
 cup 2 l26
l1695
 mst 1
 cup 0 l31
l1690
 ldoi 18
 ldci 13
i12320
 neqi
 fjp l1696
 mst 1
 ldci 14
 cup 2 l26
 ujp l1697
l1696
 mst 1
 cup 0 l31
l1697
l1687
l1698
 mst 1
 lods 0 14
i12330
 ldci 14
 ldcn
 cup 10 l323
 ldoi 18
 ldci 14
 neqi
 fjp l1699
 mst 1
 ldci 21
 cup 2 l26
l1699
i12340
 ldoi 18
 ldci 14
 equi
 lao 14
 eof
 ior
 fjp l1698
 ldob 49
 fjp l1700
 lda 1 15
i12350
 csp         wln
l1700
 ldoi 301
 ldci 0
 neqi
 fjp l1701
 ldcb 0
 srob 49
 mst 1
 cup 0 l9
l1701
 retp
l1685=24
l1686=86
l1702
i12360
 ent 1 l1703
 ent 2 l1704
 lao 2375
 ldci 1
 deci 1
 ixa 8
 lca'false   '
 mov 8
 lao 2375
 ldci 2
i12370
 deci 1
 ixa 8
 lca'true    '
 mov 8
 lao 2375
 ldci 3
 deci 1
 ixa 8
 lca'input   '
 mov 8
i12380
 lao 2375
 ldci 4
 deci 1
 ixa 8
 lca'output  '
 mov 8
 lao 2375
 ldci 5
 deci 1
 ixa 8
i12390
 lca'get     '
 mov 8
 lao 2375
 ldci 6
 deci 1
 ixa 8
 lca'put     '
 mov 8
 lao 2375
 ldci 7
i12400
 deci 1
 ixa 8
 lca'reset   '
 mov 8
 lao 2375
 ldci 8
 deci 1
 ixa 8
 lca'rewrite '
 mov 8
i12410
 lao 2375
 ldci 9
 deci 1
 ixa 8
 lca'read    '
 mov 8
 lao 2375
 ldci 10
 deci 1
 ixa 8
i12420
 lca'write   '
 mov 8
 lao 2375
 ldci 11
 deci 1
 ixa 8
 lca'pack    '
 mov 8
 lao 2375
 ldci 12
i12430
 deci 1
 ixa 8
 lca'unpack  '
 mov 8
 lao 2375
 ldci 13
 deci 1
 ixa 8
 lca'new     '
 mov 8
i12440
 lao 2375
 ldci 14
 deci 1
 ixa 8
 lca'release '
 mov 8
 lao 2375
 ldci 15
 deci 1
 ixa 8
i12450
 lca'readln  '
 mov 8
 lao 2375
 ldci 16
 deci 1
 ixa 8
 lca'writeln '
 mov 8
 lao 2375
 ldci 17
i12460
 deci 1
 ixa 8
 lca'abs     '
 mov 8
 lao 2375
 ldci 18
 deci 1
 ixa 8
 lca'sqr     '
 mov 8
i12470
 lao 2375
 ldci 19
 deci 1
 ixa 8
 lca'trunc   '
 mov 8
 lao 2375
 ldci 20
 deci 1
 ixa 8
i12480
 lca'odd     '
 mov 8
 lao 2375
 ldci 21
 deci 1
 ixa 8
 lca'ord     '
 mov 8
 lao 2375
 ldci 22
i12490
 deci 1
 ixa 8
 lca'chr     '
 mov 8
 lao 2375
 ldci 23
 deci 1
 ixa 8
 lca'pred    '
 mov 8
i12500
 lao 2375
 ldci 24
 deci 1
 ixa 8
 lca'succ    '
 mov 8
 lao 2375
 ldci 25
 deci 1
 ixa 8
i12510
 lca'eof     '
 mov 8
 lao 2375
 ldci 26
 deci 1
 ixa 8
 lca'eoln    '
 mov 8
 lao 2375
 ldci 27
i12520
 deci 1
 ixa 8
 lca'sin     '
 mov 8
 lao 2375
 ldci 28
 deci 1
 ixa 8
 lca'cos     '
 mov 8
i12530
 lao 2375
 ldci 29
 deci 1
 ixa 8
 lca'exp     '
 mov 8
 lao 2375
 ldci 30
 deci 1
 ixa 8
i12540
 lca'sqrt    '
 mov 8
 lao 2375
 ldci 31
 deci 1
 ixa 8
 lca'ln      '
 mov 8
 lao 2375
 ldci 32
i12550
 deci 1
 ixa 8
 lca'arctan  '
 mov 8
 lao 2375
 ldci 33
 deci 1
 ixa 8
 lca'prd     '
 mov 8
i12560
 lao 2375
 ldci 34
 deci 1
 ixa 8
 lca'prr     '
 mov 8
 lao 2375
 ldci 35
 deci 1
 ixa 8
i12570
 lca'mark    '
 mov 8
 retp
l1703=14
l1704=26
l1705
 ent 1 l1706
 ent 2 l1707
 lao 63
 ldci 7
 csp         new
 ldoa 63
 stra 0 14
i12580
 loda 0 14
 inca 1
 ldci 2
 stoi
 loda 0 14
 inca 3
 ldci 0
 stoi
 loda 0 14
 inca 5
i12590
 ldci 0
 stoi
 lao 61
 ldci 7
 csp         new
 ldoa 61
 stra 0 14
 loda 0 14
 inca 1
 ldci 4
i12600
 stoi
 loda 0 14
 inca 3
 ldci 0
 stoi
 loda 0 14
 inca 5
 ldci 0
 stoi
 lao 59
i12610
 ldci 7
 csp         new
 ldoa 59
 stra 0 14
 loda 0 14
 inca 1
 ldci 1
 stoi
 loda 0 14
 inca 3
i12620
 ldci 0
 stoi
 loda 0 14
 inca 5
 ldci 0
 stoi
 lao 57
 ldci 9
 csp         new
 ldoa 57
i12630
 stra 0 14
 loda 0 14
 inca 1
 ldci 1
 stoi
 loda 0 14
 inca 3
 ldci 0
 stoi
 loda 0 14
i12640
 inca 5
 ldci 1
 stoi
 lao 55
 ldci 7
 csp         new
 ldoa 55
 stra 0 14
 loda 0 14
 inca 5
i12650
 ldcn
 stoa
 loda 0 14
 inca 1
 ldci 2
 stoi
 loda 0 14
 inca 3
 ldci 2
 stoi
i12660
 lao 65
 ldci 7
 csp         new
 ldoa 65
 stra 0 14
 loda 0 14
 inca 1
 ldci 2
 stoi
 loda 0 14
i12670
 inca 3
 ldci 0
 stoi
 loda 0 14
 inca 5
 ldci 0
 stoi
 lao 53
 ldci 7
 csp         new
i12680
 ldoa 53
 stra 0 14
 loda 0 14
 inca 5
 ldoa 59
 stoa
 loda 0 14
 inca 1
 ldci 1
 stoi
i12690
 loda 0 14
 inca 3
 ldci 6
 stoi
 retp
l1706=16
l1707=26
l1708
 ent 1 l1709
 ent 2 l1710
 lda 0 16
 ldci 18
 csp         new
i12700
 loda 0 16
 stra 0 20
 loda 0 20
 lca'integer '
 mov 8
 loda 0 20
 inca 12
 ldoa 63
 stoa
 loda 0 20
i12710
 inca 16
 ldci 0
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 lda 0 16
 ldci 18
 csp         new
 loda 0 16
i12720
 stra 0 20
 loda 0 20
 lca'real    '
 mov 8
 loda 0 20
 inca 12
 ldoa 61
 stoa
 loda 0 20
 inca 16
i12730
 ldci 0
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 lda 0 16
 ldci 18
 csp         new
 loda 0 16
 stra 0 20
i12740
 loda 0 20
 lca'char    '
 mov 8
 loda 0 20
 inca 12
 ldoa 59
 stoa
 loda 0 20
 inca 16
 ldci 0
i12750
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 lda 0 16
 ldci 18
 csp         new
 loda 0 16
 stra 0 20
 loda 0 20
i12760
 lca'boolean '
 mov 8
 loda 0 20
 inca 12
 ldoa 57
 stoa
 loda 0 20
 inca 16
 ldci 0
 stoi
i12770
 mst 1
 loda 0 16
 cup 2 l141
 ldcn
 stra 0 14
 ldci 1
 stri 0 18
 ldci 2
 stri 0 20
l1711
 lodi 0 18
i12780
 lodi 0 20
 leqi
 fjp l1712
 lda 0 16
 ldci 21
 csp         new
 loda 0 16
 stra 0 22
 loda 0 22
 lao 2375
i12790
 lodi 0 18
 deci 1
 ixa 8
 mov 8
 loda 0 22
 inca 12
 ldoa 57
 stoa
 loda 0 22
 inca 14
i12800
 loda 0 14
 stoa
 loda 0 22
 inca 19
 lodi 0 18
 ldci 1
 sbi
 stoi
 loda 0 22
 inca 16
i12810
 ldci 1
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 loda 0 16
 stra 0 14
 lodi 0 18
 inci 1
 stri 0 18
i12820
 ujp l1711
l1712
 ldoa 57
 inca 7
 loda 0 16
 stoa
 lda 0 16
 ldci 21
 csp         new
 loda 0 16
 stra 0 20
i12830
 loda 0 20
 lca'nil     '
 mov 8
 loda 0 20
 inca 12
 ldoa 55
 stoa
 loda 0 20
 inca 14
 ldcn
i12840
 stoa
 loda 0 20
 inca 19
 ldci 0
 stoi
 loda 0 20
 inca 16
 ldci 1
 stoi
 mst 1
i12850
 loda 0 16
 cup 2 l141
 ldci 3
 stri 0 18
 ldci 4
 stri 0 20
l1713
 lodi 0 18
 lodi 0 20
 leqi
 fjp l1714
i12860
 lda 0 16
 ldci 24
 csp         new
 loda 0 16
 stra 0 22
 loda 0 22
 lao 2375
 lodi 0 18
 deci 1
 ixa 8
i12870
 mov 8
 loda 0 22
 inca 12
 ldoa 53
 stoa
 loda 0 22
 inca 16
 ldci 2
 stoi
 loda 0 22
i12880
 inca 18
 ldci 0
 stoi
 loda 0 22
 inca 14
 ldcn
 stoa
 loda 0 22
 inca 20
 ldci 1
i12890
 stoi
 loda 0 22
 inca 22
 ldci 14
 lodi 0 18
 ldci 3
 sbi
 ldci 1
 mpi
 adi
i12900
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 lodi 0 18
 inci 1
 stri 0 18
 ujp l1713
l1714
 ldci 33
 stri 0 18
i12910
 ldci 34
 stri 0 20
l1715
 lodi 0 18
 lodi 0 20
 leqi
 fjp l1716
 lda 0 16
 ldci 24
 csp         new
 loda 0 16
i12920
 stra 0 22
 loda 0 22
 lao 2375
 lodi 0 18
 deci 1
 ixa 8
 mov 8
 loda 0 22
 inca 12
 ldoa 53
i12930
 stoa
 loda 0 22
 inca 16
 ldci 2
 stoi
 loda 0 22
 inca 18
 ldci 0
 stoi
 loda 0 22
i12940
 inca 14
 ldcn
 stoa
 loda 0 22
 inca 20
 ldci 1
 stoi
 loda 0 22
 inca 22
 ldci 14
i12950
 lodi 0 18
 ldci 31
 sbi
 ldci 1
 mpi
 adi
 stoi
 mst 1
 loda 0 16
 cup 2 l141
i12960
 lodi 0 18
 inci 1
 stri 0 18
 ujp l1715
l1716
 ldci 5
 stri 0 18
 ldci 16
 stri 0 20
l1717
 lodi 0 18
 lodi 0 20
i12970
 leqi
 fjp l1718
 lda 0 16
 ldci 22
 csp         new
 loda 0 16
 stra 0 22
 loda 0 22
 lao 2375
 lodi 0 18
i12980
 deci 1
 ixa 8
 mov 8
 loda 0 22
 inca 12
 ldcn
 stoa
 loda 0 22
 inca 14
 ldcn
i12990
 stoa
 loda 0 22
 inca 20
 lodi 0 18
 ldci 4
 sbi
 stoi
 loda 0 22
 inca 16
 ldci 4
i13000
 stoi
 loda 0 22
 inca 18
 ldci 0
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 lodi 0 18
 inci 1
i13010
 stri 0 18
 ujp l1717
l1718
 lda 0 16
 ldci 22
 csp         new
 loda 0 16
 stra 0 20
 loda 0 20
 lao 2375
 ldci 35
i13020
 deci 1
 ixa 8
 mov 8
 loda 0 20
 inca 12
 ldcn
 stoa
 loda 0 20
 inca 14
 ldcn
i13030
 stoa
 loda 0 20
 inca 20
 ldci 13
 stoi
 loda 0 20
 inca 16
 ldci 4
 stoi
 loda 0 20
i13040
 inca 18
 ldci 0
 stoi
 mst 1
 loda 0 16
 cup 2 l141
 ldci 17
 stri 0 18
 ldci 26
 stri 0 20
l1719
i13050
 lodi 0 18
 lodi 0 20
 leqi
 fjp l1720
 lda 0 16
 ldci 22
 csp         new
 loda 0 16
 stra 0 22
 loda 0 22
i13060
 lao 2375
 lodi 0 18
 deci 1
 ixa 8
 mov 8
 loda 0 22
 inca 12
 ldcn
 stoa
 loda 0 22
i13070
 inca 14
 ldcn
 stoa
 loda 0 22
 inca 20
 lodi 0 18
 ldci 16
 sbi
 stoi
 loda 0 22
i13080
 inca 16
 ldci 5
 stoi
 loda 0 22
 inca 18
 ldci 0
 stoi
 mst 1
 loda 0 16
 cup 2 l141
i13090
 lodi 0 18
 inci 1
 stri 0 18
 ujp l1719
l1720
 lda 0 16
 ldci 24
 csp         new
 loda 0 16
 stra 0 20
 loda 0 20
i13100
 lca'        '
 mov 8
 loda 0 20
 inca 12
 ldoa 61
 stoa
 loda 0 20
 inca 16
 ldci 2
 stoi
i13110
 loda 0 20
 inca 18
 ldci 0
 stoi
 loda 0 20
 inca 14
 ldcn
 stoa
 loda 0 20
 inca 20
i13120
 ldci 1
 stoi
 loda 0 20
 inca 22
 ldci 0
 stoi
 ldci 27
 stri 0 18
 ldci 32
 stri 0 20
l1721
i13130
 lodi 0 18
 lodi 0 20
 leqi
 fjp l1722
 lda 0 14
 ldci 28
 csp         new
 loda 0 14
 stra 0 22
 loda 0 22
i13140
 lao 2375
 lodi 0 18
 deci 1
 ixa 8
 mov 8
 loda 0 22
 inca 12
 ldoa 61
 stoa
 loda 0 22
i13150
 inca 14
 loda 0 16
 stoa
 loda 0 22
 inca 27
 ldcb 0
 stob
 loda 0 22
 inca 26
 ldcb 1
i13160
 stob
 loda 0 22
 inca 20
 ldci 0
 stoi
 loda 0 22
 inca 22
 lodi 0 18
 ldci 12
 sbi
i13170
 stoi
 loda 0 22
 inca 16
 ldci 5
 stoi
 loda 0 22
 inca 18
 ldci 1
 stoi
 loda 0 22
i13180
 inca 24
 ldci 0
 stoi
 mst 1
 loda 0 14
 cup 2 l141
 lodi 0 18
 inci 1
 stri 0 18
 ujp l1721
l1722
i13190
 retp
l1709=24
l1710=98
l1723
 ent 1 l1724
 ent 2 l1725
 lao 79
 ldci 18
 csp         new
 ldoa 79
 stra 0 14
 loda 0 14
 lca'        '
i13200
 mov 8
 loda 0 14
 inca 12
 ldcn
 stoa
 loda 0 14
 inca 16
 ldci 0
 stoi
 lao 77
i13210
 ldci 21
 csp         new
 ldoa 77
 stra 0 14
 loda 0 14
 lca'        '
 mov 8
 loda 0 14
 inca 12
 ldcn
i13220
 stoa
 loda 0 14
 inca 14
 ldcn
 stoa
 loda 0 14
 inca 19
 ldci 0
 stoi
 loda 0 14
i13230
 inca 16
 ldci 1
 stoi
 lao 75
 ldci 24
 csp         new
 ldoa 75
 stra 0 14
 loda 0 14
 lca'        '
i13240
 mov 8
 loda 0 14
 inca 12
 ldcn
 stoa
 loda 0 14
 inca 18
 ldci 0
 stoi
 loda 0 14
i13250
 inca 14
 ldcn
 stoa
 loda 0 14
 inca 20
 ldci 0
 stoi
 loda 0 14
 inca 22
 ldci 0
i13260
 stoi
 loda 0 14
 inca 16
 ldci 2
 stoi
 lao 73
 ldci 20
 csp         new
 ldoa 73
 stra 0 14
i13270
 loda 0 14
 lca'        '
 mov 8
 loda 0 14
 inca 12
 ldcn
 stoa
 loda 0 14
 inca 14
 ldcn
i13280
 stoa
 loda 0 14
 inca 18
 ldci 0
 stoi
 loda 0 14
 inca 16
 ldci 3
 stoi
 lao 71
i13290
 ldci 28
 csp         new
 ldoa 71
 stra 0 14
 loda 0 14
 lca'        '
 mov 8
 loda 0 14
 inca 12
 ldcn
i13300
 stoa
 loda 0 14
 inca 27
 ldcb 0
 stob
 loda 0 14
 inca 14
 ldcn
 stoa
 loda 0 14
i13310
 inca 26
 ldcb 0
 stob
 loda 0 14
 inca 20
 ldci 0
 stoi
 mst 1
 loda 0 14
 inca 22
i13320
 cup 2 l320
 loda 0 14
 inca 16
 ldci 4
 stoi
 loda 0 14
 inca 18
 ldci 1
 stoi
 loda 0 14
i13330
 inca 24
 ldci 0
 stoi
 lao 69
 ldci 28
 csp         new
 ldoa 69
 stra 0 14
 loda 0 14
 lca'        '
i13340
 mov 8
 loda 0 14
 inca 12
 ldcn
 stoa
 loda 0 14
 inca 14
 ldcn
 stoa
 loda 0 14
i13350
 inca 27
 ldcb 0
 stob
 loda 0 14
 inca 26
 ldcb 0
 stob
 loda 0 14
 inca 20
 ldci 0
i13360
 stoi
 mst 1
 loda 0 14
 inca 22
 cup 2 l320
 loda 0 14
 inca 16
 ldci 5
 stoi
 loda 0 14
i13370
 inca 18
 ldci 1
 stoi
 loda 0 14
 inca 24
 ldci 0
 stoi
 retp
l1724=16
l1725=38
l1726
 ent 1 l1727
 ent 2 l1728
i13380
 ldcn
 sroa 67
 ldcb 0
 srob 47
 ldcb 1
 srob 49
 ldcb 1
 srob 48
 ldcb 1
 srob 52
i13390
 ldcb 1
 srob 51
 ldcb 1
 srob 50
 ldci 0
 sroi 301
 ldci 0
 sroi 3675
 ldci 8
 sroi 35
i13400
 ldcn
 sroa 81
 ldci 14
 ldci 4
 ldci 1
 mpi
 adi
 sroi 43
 ldci 3
 sroi 41
i13410
 ldcb 1
 srob 38
 ldci 0
 sroi 45
 ldcc ' '
 sroc 37
 ldci 0
 sroi 39
 ldcn
 sroa 83
i13420
 ldci 32767
 ldci 10
 dvi
 sroi 3673
 ldci 64
 ldci 1
 sbi
 sroi 3671
 retp
l1727=14
l1728=32
l1729
 ent 1 l1730
i13430
 ent 2 l1731
 ldc( 0 1 2 3 6)
 sros 395
 ldc( 8)
 ldos 395
 uni
 sros 389
 ldc( 15 25 26 27 28 29)
 ldos 389
 uni
i13440
 sros 383
 ldc( 25 27 28 29)
 sros 353
 ldc( 18 19 20 21 22 24 31)
 sros 377
 ldc( 10 14 15)
 sros 371
 ldc( 0 1 2 3 4 8 10)
 sros 365
 ldc( 31 32 33 34 35 36 37 38)
i13450
 sros 359
 retp
l1730=14
l1731=26
l1733
 ent 1 l1734
 ent 2 l1735
 lao 913
 ldci 1
 deci 1
 ixa 8
 lca'if      '
 mov 8
i13460
 lao 913
 ldci 2
 deci 1
 ixa 8
 lca'do      '
 mov 8
 lao 913
 ldci 3
 deci 1
 ixa 8
i13470
 lca'of      '
 mov 8
 lao 913
 ldci 4
 deci 1
 ixa 8
 lca'to      '
 mov 8
 lao 913
 ldci 5
i13480
 deci 1
 ixa 8
 lca'in      '
 mov 8
 lao 913
 ldci 6
 deci 1
 ixa 8
 lca'or      '
 mov 8
i13490
 lao 913
 ldci 7
 deci 1
 ixa 8
 lca'end     '
 mov 8
 lao 913
 ldci 8
 deci 1
 ixa 8
i13500
 lca'for     '
 mov 8
 lao 913
 ldci 9
 deci 1
 ixa 8
 lca'var     '
 mov 8
 lao 913
 ldci 10
i13510
 deci 1
 ixa 8
 lca'div     '
 mov 8
 lao 913
 ldci 11
 deci 1
 ixa 8
 lca'mod     '
 mov 8
i13520
 lao 913
 ldci 12
 deci 1
 ixa 8
 lca'set     '
 mov 8
 lao 913
 ldci 13
 deci 1
 ixa 8
i13530
 lca'and     '
 mov 8
 lao 913
 ldci 14
 deci 1
 ixa 8
 lca'not     '
 mov 8
 lao 913
 ldci 15
i13540
 deci 1
 ixa 8
 lca'then    '
 mov 8
 lao 913
 ldci 16
 deci 1
 ixa 8
 lca'else    '
 mov 8
i13550
 lao 913
 ldci 17
 deci 1
 ixa 8
 lca'with    '
 mov 8
 lao 913
 ldci 18
 deci 1
 ixa 8
i13560
 lca'goto    '
 mov 8
 lao 913
 ldci 19
 deci 1
 ixa 8
 lca'case    '
 mov 8
 lao 913
 ldci 20
i13570
 deci 1
 ixa 8
 lca'type    '
 mov 8
 lao 913
 ldci 21
 deci 1
 ixa 8
 lca'file    '
 mov 8
i13580
 lao 913
 ldci 22
 deci 1
 ixa 8
 lca'begin   '
 mov 8
 lao 913
 ldci 23
 deci 1
 ixa 8
i13590
 lca'until   '
 mov 8
 lao 913
 ldci 24
 deci 1
 ixa 8
 lca'while   '
 mov 8
 lao 913
 ldci 25
i13600
 deci 1
 ixa 8
 lca'array   '
 mov 8
 lao 913
 ldci 26
 deci 1
 ixa 8
 lca'const   '
 mov 8
i13610
 lao 913
 ldci 27
 deci 1
 ixa 8
 lca'label   '
 mov 8
 lao 913
 ldci 28
 deci 1
 ixa 8
i13620
 lca'repeat  '
 mov 8
 lao 913
 ldci 29
 deci 1
 ixa 8
 lca'record  '
 mov 8
 lao 913
 ldci 30
i13630
 deci 1
 ixa 8
 lca'downto  '
 mov 8
 lao 913
 ldci 31
 deci 1
 ixa 8
 lca'packed  '
 mov 8
i13640
 lao 913
 ldci 32
 deci 1
 ixa 8
 lca'forward '
 mov 8
 lao 913
 ldci 33
 deci 1
 ixa 8
i13650
 lca'program '
 mov 8
 lao 913
 ldci 34
 deci 1
 ixa 8
 lca'function'
 mov 8
 lao 913
 ldci 35
i13660
 deci 1
 ixa 8
 lca'procedur'
 mov 8
 lao 1193
 ldci 1
 deci 1
 ixa 2
 ldci 1
 stoi
i13670
 lao 1193
 ldci 2
 deci 1
 ixa 2
 ldci 1
 stoi
 lao 1193
 ldci 3
 deci 1
 ixa 2
i13680
 ldci 7
 stoi
 lao 1193
 ldci 4
 deci 1
 ixa 2
 ldci 15
 stoi
 lao 1193
 ldci 5
i13690
 deci 1
 ixa 2
 ldci 22
 stoi
 lao 1193
 ldci 6
 deci 1
 ixa 2
 ldci 28
 stoi
i13700
 lao 1193
 ldci 7
 deci 1
 ixa 2
 ldci 32
 stoi
 lao 1193
 ldci 8
 deci 1
 ixa 2
i13710
 ldci 34
 stoi
 lao 1193
 ldci 9
 deci 1
 ixa 2
 ldci 36
 stoi
 retp
l1734=14
l1735=26
l1736
 ent 1 l1737
i13720
 ent 2 l1738
 lao 1211
 ldci 1
 deci 1
 ixa 2
 ldci 32
 stoi
 lao 1211
 ldci 2
 deci 1
i13730
 ixa 2
 ldci 43
 stoi
 lao 1211
 ldci 3
 deci 1
 ixa 2
 ldci 42
 stoi
 lao 1211
i13740
 ldci 4
 deci 1
 ixa 2
 ldci 44
 stoi
 lao 1211
 ldci 5
 deci 1
 ixa 2
 ldci 7
i13750
 stoi
 lao 1211
 ldci 6
 deci 1
 ixa 2
 ldci 6
 stoi
 lao 1211
 ldci 7
 deci 1
i13760
 ixa 2
 ldci 39
 stoi
 lao 1211
 ldci 8
 deci 1
 ixa 2
 ldci 36
 stoi
 lao 1211
i13770
 ldci 9
 deci 1
 ixa 2
 ldci 21
 stoi
 lao 1211
 ldci 10
 deci 1
 ixa 2
 ldci 5
i13780
 stoi
 lao 1211
 ldci 11
 deci 1
 ixa 2
 ldci 5
 stoi
 lao 1211
 ldci 12
 deci 1
i13790
 ixa 2
 ldci 25
 stoi
 lao 1211
 ldci 13
 deci 1
 ixa 2
 ldci 5
 stoi
 lao 1211
i13800
 ldci 14
 deci 1
 ixa 2
 ldci 4
 stoi
 lao 1211
 ldci 15
 deci 1
 ixa 2
 ldci 46
i13810
 stoi
 lao 1211
 ldci 16
 deci 1
 ixa 2
 ldci 40
 stoi
 lao 1211
 ldci 17
 deci 1
i13820
 ixa 2
 ldci 37
 stoi
 lao 1211
 ldci 18
 deci 1
 ixa 2
 ldci 38
 stoi
 lao 1211
i13830
 ldci 19
 deci 1
 ixa 2
 ldci 33
 stoi
 lao 1211
 ldci 20
 deci 1
 ixa 2
 ldci 20
i13840
 stoi
 lao 1211
 ldci 21
 deci 1
 ixa 2
 ldci 29
 stoi
 lao 1211
 ldci 22
 deci 1
i13850
 ixa 2
 ldci 31
 stoi
 lao 1211
 ldci 23
 deci 1
 ixa 2
 ldci 41
 stoi
 lao 1211
i13860
 ldci 24
 deci 1
 ixa 2
 ldci 35
 stoi
 lao 1211
 ldci 25
 deci 1
 ixa 2
 ldci 27
i13870
 stoi
 lao 1211
 ldci 26
 deci 1
 ixa 2
 ldci 19
 stoi
 lao 1211
 ldci 27
 deci 1
i13880
 ixa 2
 ldci 18
 stoi
 lao 1211
 ldci 28
 deci 1
 ixa 2
 ldci 34
 stoi
 lao 1211
i13890
 ldci 29
 deci 1
 ixa 2
 ldci 28
 stoi
 lao 1211
 ldci 30
 deci 1
 ixa 2
 ldci 45
i13900
 stoi
 lao 1211
 ldci 31
 deci 1
 ixa 2
 ldci 26
 stoi
 lao 1211
 ldci 32
 deci 1
i13910
 ixa 2
 ldci 30
 stoi
 lao 1211
 ldci 33
 deci 1
 ixa 2
 ldci 23
 stoi
 lao 1211
i13920
 ldci 34
 deci 1
 ixa 2
 ldci 22
 stoi
 lao 1211
 ldci 35
 deci 1
 ixa 2
 ldci 24
i13930
 stoi
 lao 1281
 ldcc '+'
 ordc
 ixa 2
 ldci 6
 stoi
 lao 1281
 ldcc '-'
 ordc
i13940
 ixa 2
 ldci 6
 stoi
 lao 1281
 ldcc '*'
 ordc
 ixa 2
 ldci 5
 stoi
 lao 1281
i13950
 ldcc '/'
 ordc
 ixa 2
 ldci 5
 stoi
 lao 1281
 ldcc '('
 ordc
 ixa 2
 ldci 8
i13960
 stoi
 lao 1281
 ldcc ')'
 ordc
 ixa 2
 ldci 9
 stoi
 lao 1281
 ldcc '$'
 ordc
i13970
 ixa 2
 ldci 47
 stoi
 lao 1281
 ldcc '='
 ordc
 ixa 2
 ldci 7
 stoi
 lao 1281
i13980
 ldcc ' '
 ordc
 ixa 2
 ldci 47
 stoi
 lao 1281
 ldcc ','
 ordc
 ixa 2
 ldci 12
i13990
 stoi
 lao 1281
 ldcc '.'
 ordc
 ixa 2
 ldci 14
 stoi
 lao 1281
 ldcc '''
 ordc
i14000
 ixa 2
 ldci 47
 stoi
 lao 1281
 ldcc '['
 ordc
 ixa 2
 ldci 10
 stoi
 lao 1281
i14010
 ldcc ']'
 ordc
 ixa 2
 ldci 11
 stoi
 lao 1281
 ldcc ':'
 ordc
 ixa 2
 ldci 16
i14020
 stoi
 lao 1281
 ldcc '^'
 ordc
 ixa 2
 ldci 15
 stoi
 lao 1281
 ldcc '<'
 ordc
i14030
 ixa 2
 ldci 7
 stoi
 lao 1281
 ldcc '>'
 ordc
 ixa 2
 ldci 7
 stoi
 lao 1281
i14040
 ldcc ';'
 ordc
 ixa 2
 ldci 13
 stoi
 retp
l1737=14
l1738=26
l1739
 ent 1 l1740
 ent 2 l1741
 ldci 1
 stri 0 14
i14050
 ldci 35
 stri 0 16
l1742
 lodi 0 14
 lodi 0 16
 leqi
 fjp l1743
 lao 1793
 lodi 0 14
 deci 1
 ixa 2
i14060
 ldci 15
 stoi
 lodi 0 14
 inci 1
 stri 0 14
 ujp l1742
l1743
 lao 1793
 ldci 5
 deci 1
 ixa 2
i14070
 ldci 14
 stoi
 lao 1793
 ldci 10
 deci 1
 ixa 2
 ldci 3
 stoi
 lao 1793
 ldci 11
i14080
 deci 1
 ixa 2
 ldci 4
 stoi
 lao 1793
 ldci 6
 deci 1
 ixa 2
 ldci 7
 stoi
i14090
 lao 1793
 ldci 13
 deci 1
 ixa 2
 ldci 2
 stoi
 ldci 0
 stri 0 14
 ldci 255
 stri 0 16
l1744
i14100
 lodi 0 14
 lodi 0 16
 leqi
 fjp l1745
 lao 1863
 lodi 0 14
 chr
 ordc
 ixa 2
 ldci 15
i14110
 stoi
 lodi 0 14
 inci 1
 stri 0 14
 ujp l1744
l1745
 lao 1863
 ldcc '+'
 ordc
 ixa 2
 ldci 5
i14120
 stoi
 lao 1863
 ldcc '-'
 ordc
 ixa 2
 ldci 6
 stoi
 lao 1863
 ldcc '*'
 ordc
i14130
 ixa 2
 ldci 0
 stoi
 lao 1863
 ldcc '/'
 ordc
 ixa 2
 ldci 1
 stoi
 lao 1863
i14140
 ldcc '='
 ordc
 ixa 2
 ldci 13
 stoi
 lao 1863
 ldcc '<'
 ordc
 ixa 2
 ldci 8
i14150
 stoi
 lao 1863
 ldcc '>'
 ordc
 ixa 2
 ldci 11
 stoi
 retp
l1740=18
l1741=26
l1746
 ent 1 l1747
 ent 2 l1748
i14160
 lao 2899
 ldci 1
 deci 1
 ixa 4
 lca' get'
 mov 4
 lao 2899
 ldci 2
 deci 1
 ixa 4
i14170
 lca' put'
 mov 4
 lao 2899
 ldci 3
 deci 1
 ixa 4
 lca' rdi'
 mov 4
 lao 2899
 ldci 4
i14180
 deci 1
 ixa 4
 lca' rdr'
 mov 4
 lao 2899
 ldci 5
 deci 1
 ixa 4
 lca' rdc'
 mov 4
i14190
 lao 2899
 ldci 6
 deci 1
 ixa 4
 lca' wri'
 mov 4
 lao 2899
 ldci 7
 deci 1
 ixa 4
i14200
 lca' wro'
 mov 4
 lao 2899
 ldci 8
 deci 1
 ixa 4
 lca' wrr'
 mov 4
 lao 2899
 ldci 9
i14210
 deci 1
 ixa 4
 lca' wrc'
 mov 4
 lao 2899
 ldci 10
 deci 1
 ixa 4
 lca' wrs'
 mov 4
i14220
 lao 2899
 ldci 11
 deci 1
 ixa 4
 lca' pak'
 mov 4
 lao 2899
 ldci 12
 deci 1
 ixa 4
i14230
 lca' new'
 mov 4
 lao 2899
 ldci 13
 deci 1
 ixa 4
 lca' rst'
 mov 4
 lao 2899
 ldci 14
i14240
 deci 1
 ixa 4
 lca' eln'
 mov 4
 lao 2899
 ldci 15
 deci 1
 ixa 4
 lca' sin'
 mov 4
i14250
 lao 2899
 ldci 16
 deci 1
 ixa 4
 lca' cos'
 mov 4
 lao 2899
 ldci 17
 deci 1
 ixa 4
i14260
 lca' exp'
 mov 4
 lao 2899
 ldci 18
 deci 1
 ixa 4
 lca' sqt'
 mov 4
 lao 2899
 ldci 19
i14270
 deci 1
 ixa 4
 lca' log'
 mov 4
 lao 2899
 ldci 20
 deci 1
 ixa 4
 lca' atn'
 mov 4
i14280
 lao 2899
 ldci 21
 deci 1
 ixa 4
 lca' rln'
 mov 4
 lao 2899
 ldci 22
 deci 1
 ixa 4
i14290
 lca' wln'
 mov 4
 lao 2899
 ldci 23
 deci 1
 ixa 4
 lca' sav'
 mov 4
 retp
l1747=14
l1748=26
l1749
 ent 1 l1750
i14300
 ent 2 l1751
 lao 2655
 ldci 0
 ixa 4
 lca' abi'
 mov 4
 lao 2655
 ldci 1
 ixa 4
 lca' abr'
i14310
 mov 4
 lao 2655
 ldci 2
 ixa 4
 lca' adi'
 mov 4
 lao 2655
 ldci 3
 ixa 4
 lca' adr'
i14320
 mov 4
 lao 2655
 ldci 4
 ixa 4
 lca' and'
 mov 4
 lao 2655
 ldci 5
 ixa 4
 lca' dif'
i14330
 mov 4
 lao 2655
 ldci 6
 ixa 4
 lca' dvi'
 mov 4
 lao 2655
 ldci 7
 ixa 4
 lca' dvr'
i14340
 mov 4
 lao 2655
 ldci 8
 ixa 4
 lca' eof'
 mov 4
 lao 2655
 ldci 9
 ixa 4
 lca' flo'
i14350
 mov 4
 lao 2655
 ldci 10
 ixa 4
 lca' flt'
 mov 4
 lao 2655
 ldci 11
 ixa 4
 lca' inn'
i14360
 mov 4
 lao 2655
 ldci 12
 ixa 4
 lca' int'
 mov 4
 lao 2655
 ldci 13
 ixa 4
 lca' ior'
i14370
 mov 4
 lao 2655
 ldci 14
 ixa 4
 lca' mod'
 mov 4
 lao 2655
 ldci 15
 ixa 4
 lca' mpi'
i14380
 mov 4
 lao 2655
 ldci 16
 ixa 4
 lca' mpr'
 mov 4
 lao 2655
 ldci 17
 ixa 4
 lca' ngi'
i14390
 mov 4
 lao 2655
 ldci 18
 ixa 4
 lca' ngr'
 mov 4
 lao 2655
 ldci 19
 ixa 4
 lca' not'
i14400
 mov 4
 lao 2655
 ldci 20
 ixa 4
 lca' odd'
 mov 4
 lao 2655
 ldci 21
 ixa 4
 lca' sbi'
i14410
 mov 4
 lao 2655
 ldci 22
 ixa 4
 lca' sbr'
 mov 4
 lao 2655
 ldci 23
 ixa 4
 lca' sgs'
i14420
 mov 4
 lao 2655
 ldci 24
 ixa 4
 lca' sqi'
 mov 4
 lao 2655
 ldci 25
 ixa 4
 lca' sqr'
i14430
 mov 4
 lao 2655
 ldci 26
 ixa 4
 lca' sto'
 mov 4
 lao 2655
 ldci 27
 ixa 4
 lca' trc'
i14440
 mov 4
 lao 2655
 ldci 28
 ixa 4
 lca' uni'
 mov 4
 lao 2655
 ldci 29
 ixa 4
 lca' stp'
i14450
 mov 4
 lao 2655
 ldci 30
 ixa 4
 lca' csp'
 mov 4
 lao 2655
 ldci 31
 ixa 4
 lca' dec'
i14460
 mov 4
 lao 2655
 ldci 32
 ixa 4
 lca' ent'
 mov 4
 lao 2655
 ldci 33
 ixa 4
 lca' fjp'
i14470
 mov 4
 lao 2655
 ldci 34
 ixa 4
 lca' inc'
 mov 4
 lao 2655
 ldci 35
 ixa 4
 lca' ind'
i14480
 mov 4
 lao 2655
 ldci 36
 ixa 4
 lca' ixa'
 mov 4
 lao 2655
 ldci 37
 ixa 4
 lca' lao'
i14490
 mov 4
 lao 2655
 ldci 38
 ixa 4
 lca' lca'
 mov 4
 lao 2655
 ldci 39
 ixa 4
 lca' ldo'
i14500
 mov 4
 lao 2655
 ldci 40
 ixa 4
 lca' mov'
 mov 4
 lao 2655
 ldci 41
 ixa 4
 lca' mst'
i14510
 mov 4
 lao 2655
 ldci 42
 ixa 4
 lca' ret'
 mov 4
 lao 2655
 ldci 43
 ixa 4
 lca' sro'
i14520
 mov 4
 lao 2655
 ldci 44
 ixa 4
 lca' xjp'
 mov 4
 lao 2655
 ldci 45
 ixa 4
 lca' chk'
i14530
 mov 4
 lao 2655
 ldci 46
 ixa 4
 lca' cup'
 mov 4
 lao 2655
 ldci 47
 ixa 4
 lca' equ'
i14540
 mov 4
 lao 2655
 ldci 48
 ixa 4
 lca' geq'
 mov 4
 lao 2655
 ldci 49
 ixa 4
 lca' grt'
i14550
 mov 4
 lao 2655
 ldci 50
 ixa 4
 lca' lda'
 mov 4
 lao 2655
 ldci 51
 ixa 4
 lca' ldc'
i14560
 mov 4
 lao 2655
 ldci 52
 ixa 4
 lca' leq'
 mov 4
 lao 2655
 ldci 53
 ixa 4
 lca' les'
i14570
 mov 4
 lao 2655
 ldci 54
 ixa 4
 lca' lod'
 mov 4
 lao 2655
 ldci 55
 ixa 4
 lca' neq'
i14580
 mov 4
 lao 2655
 ldci 56
 ixa 4
 lca' str'
 mov 4
 lao 2655
 ldci 57
 ixa 4
 lca' ujp'
i14590
 mov 4
 lao 2655
 ldci 58
 ixa 4
 lca' ord'
 mov 4
 lao 2655
 ldci 59
 ixa 4
 lca' chr'
i14600
 mov 4
 lao 2655
 ldci 60
 ixa 4
 lca' ujc'
 mov 4
 retp
l1750=14
l1751=26
l1752
 ent 1 l1753
 ent 2 l1754
 ldci 0
i14610
 stri 0 14
 ldci 255
 stri 0 16
l1755
 lodi 0 14
 lodi 0 16
 leqi
 fjp l1756
 lao 401
 lodi 0 14
 chr
i14620
 ordc
 ixa 2
 ldci 3
 stoi
 lodi 0 14
 inci 1
 stri 0 14
 ujp l1755
l1756
 lao 401
 ldcc 'a'
i14630
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'b'
 ordc
 ixa 2
 ldci 0
 stoi
i14640
 lao 401
 ldcc 'c'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'd'
 ordc
 ixa 2
i14650
 ldci 0
 stoi
 lao 401
 ldcc 'e'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'f'
i14660
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'g'
 ordc
 ixa 2
 ldci 0
 stoi
i14670
 lao 401
 ldcc 'h'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'i'
 ordc
 ixa 2
i14680
 ldci 0
 stoi
 lao 401
 ldcc 'j'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'k'
i14690
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'l'
 ordc
 ixa 2
 ldci 0
 stoi
i14700
 lao 401
 ldcc 'm'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'n'
 ordc
 ixa 2
i14710
 ldci 0
 stoi
 lao 401
 ldcc 'o'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'p'
i14720
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'q'
 ordc
 ixa 2
 ldci 0
 stoi
i14730
 lao 401
 ldcc 'r'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 's'
 ordc
 ixa 2
i14740
 ldci 0
 stoi
 lao 401
 ldcc 't'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'u'
i14750
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'v'
 ordc
 ixa 2
 ldci 0
 stoi
i14760
 lao 401
 ldcc 'w'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'x'
 ordc
 ixa 2
i14770
 ldci 0
 stoi
 lao 401
 ldcc 'y'
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc 'z'
i14780
 ordc
 ixa 2
 ldci 0
 stoi
 lao 401
 ldcc '0'
 ordc
 ixa 2
 ldci 1
 stoi
i14790
 lao 401
 ldcc '1'
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '2'
 ordc
 ixa 2
i14800
 ldci 1
 stoi
 lao 401
 ldcc '3'
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '4'
i14810
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '5'
 ordc
 ixa 2
 ldci 1
 stoi
i14820
 lao 401
 ldcc '6'
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '7'
 ordc
 ixa 2
i14830
 ldci 1
 stoi
 lao 401
 ldcc '8'
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '9'
i14840
 ordc
 ixa 2
 ldci 1
 stoi
 lao 401
 ldcc '+'
 ordc
 ixa 2
 ldci 2
 stoi
i14850
 lao 401
 ldcc '-'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc '*'
 ordc
 ixa 2
i14860
 ldci 2
 stoi
 lao 401
 ldcc '/'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc '('
i14870
 ordc
 ixa 2
 ldci 9
 stoi
 lao 401
 ldcc ')'
 ordc
 ixa 2
 ldci 2
 stoi
i14880
 lao 401
 ldcc '$'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc '='
 ordc
 ixa 2
i14890
 ldci 2
 stoi
 lao 401
 ldcc ' '
 ordc
 ixa 2
 ldci 10
 stoi
 lao 401
 ldcc ','
i14900
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc '.'
 ordc
 ixa 2
 ldci 6
 stoi
i14910
 lao 401
 ldcc '''
 ordc
 ixa 2
 ldci 4
 stoi
 lao 401
 ldcc '['
 ordc
 ixa 2
i14920
 ldci 2
 stoi
 lao 401
 ldcc ']'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc ':'
i14930
 ordc
 ixa 2
 ldci 5
 stoi
 lao 401
 ldcc '^'
 ordc
 ixa 2
 ldci 2
 stoi
i14940
 lao 401
 ldcc ';'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 401
 ldcc '<'
 ordc
 ixa 2
i14950
 ldci 7
 stoi
 lao 401
 ldcc '>'
 ordc
 ixa 2
 ldci 8
 stoi
 lao 3159
 ldcc '0'
i14960
 ordc
 ixa 2
 ldci 0
 stoi
 lao 3159
 ldcc '1'
 ordc
 ixa 2
 ldci 1
 stoi
i14970
 lao 3159
 ldcc '2'
 ordc
 ixa 2
 ldci 2
 stoi
 lao 3159
 ldcc '3'
 ordc
 ixa 2
i14980
 ldci 3
 stoi
 lao 3159
 ldcc '4'
 ordc
 ixa 2
 ldci 4
 stoi
 lao 3159
 ldcc '5'
i14990
 ordc
 ixa 2
 ldci 5
 stoi
 lao 3159
 ldcc '6'
 ordc
 ixa 2
 ldci 6
 stoi
i15000
 lao 3159
 ldcc '7'
 ordc
 ixa 2
 ldci 7
 stoi
 lao 3159
 ldcc '8'
 ordc
 ixa 2
i15010
 ldci 8
 stoi
 lao 3159
 ldcc '9'
 ordc
 ixa 2
 ldci 9
 stoi
 retp
l1753=18
l1754=26
l1757
 ent 1 l1758
i15020
 ent 2 l1759
 lao 2991
 ldci 0
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 1
 ixa 2
 ldci 0
i15030
 stoi
 lao 2991
 ldci 2
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 3
 ixa 2
i15040
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 4
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
i15050
 ldci 5
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 6
 ixa 2
 ldci 1
 ngi
i15060
 stoi
 lao 2991
 ldci 7
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 8
 ixa 2
i15070
 ldci 0
 stoi
 lao 2991
 ldci 9
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 10
 ixa 2
i15080
 ldci 0
 stoi
 lao 2991
 ldci 11
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 12
i15090
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 13
 ixa 2
 ldci 1
 ngi
 stoi
i15100
 lao 2991
 ldci 14
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 15
 ixa 2
 ldci 1
i15110
 ngi
 stoi
 lao 2991
 ldci 16
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 17
i15120
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 18
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 19
i15130
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 20
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 21
i15140
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 22
 ixa 2
 ldci 1
 ngi
 stoi
i15150
 lao 2991
 ldci 23
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 24
 ixa 2
 ldci 0
 stoi
i15160
 lao 2991
 ldci 25
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 26
 ixa 2
 ldci 2
 ngi
i15170
 stoi
 lao 2991
 ldci 27
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 28
 ixa 2
 ldci 1
i15180
 ngi
 stoi
 lao 2991
 ldci 29
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 30
 ixa 2
i15190
 ldci 0
 stoi
 lao 2991
 ldci 31
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 32
 ixa 2
i15200
 ldci 0
 stoi
 lao 2991
 ldci 33
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 34
i15210
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 35
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 36
i15220
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 37
 ixa 2
 ldci 1
 stoi
 lao 2991
i15230
 ldci 38
 ixa 2
 ldci 1
 stoi
 lao 2991
 ldci 39
 ixa 2
 ldci 1
 stoi
 lao 2991
i15240
 ldci 40
 ixa 2
 ldci 2
 ngi
 stoi
 lao 2991
 ldci 41
 ixa 2
 ldci 0
 stoi
i15250
 lao 2991
 ldci 42
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 43
 ixa 2
 ldci 1
 ngi
i15260
 stoi
 lao 2991
 ldci 44
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 45
 ixa 2
i15270
 ldci 0
 stoi
 lao 2991
 ldci 46
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 47
 ixa 2
i15280
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 48
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
i15290
 ldci 49
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 50
 ixa 2
 ldci 1
 stoi
i15300
 lao 2991
 ldci 51
 ixa 2
 ldci 1
 stoi
 lao 2991
 ldci 52
 ixa 2
 ldci 1
 ngi
i15310
 stoi
 lao 2991
 ldci 53
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 54
 ixa 2
i15320
 ldci 1
 stoi
 lao 2991
 ldci 55
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 56
i15330
 ixa 2
 ldci 1
 ngi
 stoi
 lao 2991
 ldci 57
 ixa 2
 ldci 0
 stoi
 lao 2991
i15340
 ldci 58
 ixa 2
 ldci 0
 stoi
 lao 2991
 ldci 59
 ixa 2
 ldci 0
 stoi
 lao 2991
i15350
 ldci 60
 ixa 2
 ldci 0
 stoi
 lao 3113
 ldci 1
 deci 1
 ixa 2
 ldci 1
 ngi
i15360
 stoi
 lao 3113
 ldci 2
 deci 1
 ixa 2
 ldci 1
 ngi
 stoi
 lao 3113
 ldci 3
i15370
 deci 1
 ixa 2
 ldci 2
 ngi
 stoi
 lao 3113
 ldci 4
 deci 1
 ixa 2
 ldci 2
i15380
 ngi
 stoi
 lao 3113
 ldci 5
 deci 1
 ixa 2
 ldci 2
 ngi
 stoi
 lao 3113
i15390
 ldci 6
 deci 1
 ixa 2
 ldci 3
 ngi
 stoi
 lao 3113
 ldci 7
 deci 1
 ixa 2
i15400
 ldci 3
 ngi
 stoi
 lao 3113
 ldci 8
 deci 1
 ixa 2
 ldci 3
 ngi
 stoi
i15410
 lao 3113
 ldci 9
 deci 1
 ixa 2
 ldci 3
 ngi
 stoi
 lao 3113
 ldci 10
 deci 1
i15420
 ixa 2
 ldci 4
 ngi
 stoi
 lao 3113
 ldci 11
 deci 1
 ixa 2
 ldci 0
 stoi
i15430
 lao 3113
 ldci 12
 deci 1
 ixa 2
 ldci 2
 ngi
 stoi
 lao 3113
 ldci 13
 deci 1
i15440
 ixa 2
 ldci 1
 ngi
 stoi
 lao 3113
 ldci 14
 deci 1
 ixa 2
 ldci 0
 stoi
i15450
 lao 3113
 ldci 15
 deci 1
 ixa 2
 ldci 0
 stoi
 lao 3113
 ldci 16
 deci 1
 ixa 2
i15460
 ldci 0
 stoi
 lao 3113
 ldci 17
 deci 1
 ixa 2
 ldci 0
 stoi
 lao 3113
 ldci 18
i15470
 deci 1
 ixa 2
 ldci 0
 stoi
 lao 3113
 ldci 19
 deci 1
 ixa 2
 ldci 0
 stoi
i15480
 lao 3113
 ldci 20
 deci 1
 ixa 2
 ldci 0
 stoi
 lao 3113
 ldci 21
 deci 1
 ixa 2
i15490
 ldci 1
 ngi
 stoi
 lao 3113
 ldci 22
 deci 1
 ixa 2
 ldci 1
 ngi
 stoi
i15500
 lao 3113
 ldci 23
 deci 1
 ixa 2
 ldci 1
 ngi
 stoi
 retp
l1758=14
l1759=26
l1732
 ent 1 l1760
 ent 2 l1761
i15510
 mst 0
 cup 0 l1733
 mst 0
 cup 0 l1736
 mst 0
 cup 0 l1739
 mst 0
 cup 0 l1749
 mst 0
 cup 0 l1746
i15520
 mst 0
 cup 0 l1752
 mst 0
 cup 0 l1757
 retp
l1760=14
l1761=14
l1762
 ent 1 l1763
 ent 2 l1764
 mst 0
 cup 0 l1726
 mst 0
i15530
 cup 0 l1729
 mst 0
 cup 0 l1732
 ldci 0
 sroi 85
 ldci 0
 sroi 87
 lao 91
 ldci 0
 ixa 10
i15540
 stra 0 3677
 ldoa 3677
 ldcn
 stoa
 ldoa 3677
 inca 2
 ldcn
 stoa
 ldoa 3677
 inca 4
i15550
 ldci 0
 stoi
 mst 0
 cup 0 l1705
 mst 0
 cup 0 l1702
 mst 0
 cup 0 l1708
 mst 0
 cup 0 l1723
i15560
 ldci 1
 sroi 87
 ldci 1
 sroi 85
 lao 91
 ldci 1
 ixa 10
 stra 0 3677
 ldoa 3677
 ldcn
i15570
 stoa
 ldoa 3677
 inca 2
 ldcn
 stoa
 ldoa 3677
 inca 4
 ldci 0
 stoi
 mst 0
i15580
 cup 0 l31
 mst 0
 ldos 377
 ldos 359
 uni
 ldc( 33)
 dif
 cup 6 l1684
 retp
l1763=3679
l1764=26
q
i    0
 mst 0
 cup 0 l1762
 stp
q
