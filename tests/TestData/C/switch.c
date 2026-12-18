// cc's switch test (CcTests.Switch): cases, default (last, first, in the middle), fall-through,
// break (also in an if in a case), return in a case, switch on char, int, long, an expression
// and a call, a switch in a for, a while and a switch (break leaves the switch, continue goes
// to the loop), a loop in a switch, and a switch in a loop cc keeps a pointer for.
long lg;

int classify(int v) {
    switch (v) {
        case 1:
            return 10;
        case 2:
        case 3:
            return 23;
        case -4:
            return -4;
        default:
            return 0;
    }
    return 99;
}

int kind(char c) {
    int r;
    r = 0;
    switch (c) {
        case 'a':
            r = r + 1;
        default:
            r = r + 10;
        case 'b':
            r = r + 100;
            break;
        case 'c':
            r = 5;
    }
    return r;
}

int first(int v) {
    int r;
    r = 0;
    switch (v) {
        default:
            r = 7;
            break;
        case 1:
            r = 1;
    }
    return r;
}

int fall(int v) {
    int r;
    r = 0;
    switch (v) {
        case 0:
            r++;
        case 1:
            r++;
        case 2:
            r++;
            break;
        case 3:
            r = 50;
    }
    return r;
}

int sum(int a, int b) {
    switch (a + b) {
        case 5:
            return 1;
        case 10:
            return 2;
        default:
            return 3;
    }
    return 4;
}

int big(long v) {
    switch (v) {
        case 100000:
            return 1;
        case 7:
            return 2;
        case -100000:
            return 3;
    }
    return 4;
}

char next(char c) {
    return c + 1;
}

int called(char c) {
    switch (next(c)) {
        case 'b':
            return 1;
        case 'c':
            return 2;
    }
    return 0;
}

void main() {
    int i;
    int j;
    int k;
    int n;
    int d;
    char* s;

    printf("classify %d %d %d %d %d\n", classify(1), classify(2), classify(3), classify(-4), classify(5));
    printf("kind %d %d %d %d\n", kind('a'), kind('b'), kind('c'), kind('z'));
    printf("first %d %d\n", first(1), first(2));
    printf("fall %d %d %d %d %d\n", fall(0), fall(1), fall(2), fall(3), fall(4));
    printf("sum %d %d %d\n", sum(2, 3), sum(4, 6), sum(1, 1));
    lg = 100000;
    printf("long %d %d %d %d\n", big(lg), big(7), big(-lg), big(lg + 1));
    printf("call %d %d %d\n", called('a'), called('b'), called('x'));

    j = 0;
    for (i = 0; i < 10; i++) {
        switch (i % 4) {
            case 0:
                continue;
            case 1:
                j = j + 1;
                break;
            case 2:
                j = j + 10;
            case 3:
                if (i > 5) {
                    break;
                }
                j = j + 100;
                break;
        }
        j = j + 1000;
    }
    printf("for %d\n", j);

    i = 0;
    j = 0;
    while (i < 6) {
        i++;
        switch (i) {
            case 2:
            case 4:
                continue;
            default:
                j = j + i;
        }
    }
    printf("while %d\n", j);

    j = 0;
    for (i = 0; i < 4; i++) {
        switch (i & 1) {
            case 0:
                switch (i) {
                    case 2:
                        continue;
                    default:
                        j = j + 1;
                }
                j = j + 10;
                break;
            default:
                j = j + 100;
        }
        j = j + 1000;
    }
    printf("nested %d\n", j);

    j = 0;
    k = 1;
    switch (k) {
        case 1:
            for (i = 0; i < 10; i++) {
                if (i == 3) {
                    break;
                }
                j++;
            }
            j = j + 10;
            break;
        case 2:
            j = 99;
    }
    printf("loop %d\n", j);

    s = "a1b2c3";
    n = 0;
    d = 0;
    for (i = 0; i < 6; i++) {
        switch (s[i]) {
            case '1':
            case '2':
            case '3':
                d++;
                break;
            case 'b':
                continue;
            default:
                n++;
        }
    }
    printf("chars %d %d\n", n, d);
}
