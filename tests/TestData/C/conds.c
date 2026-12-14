// Conditions: &&, || and ! as branches (if, while, for) and as values (0 or 1), with C's
// order: left to right, the right side only if the left did not decide.

int calls;

int f(int r) {
    calls = calls + 1;
    return r;
}

int between(int x, int lo, int hi) {
    if (x >= lo && x <= hi) {
        return 1;
    }
    return 0;
}

void main() {
    int i;
    int j;
    int n;
    int v;
    char c;
    long big;
    long small;

    // short circuit: the right side runs only when it must
    calls = 0;
    i = 0;
    if (i++ && f(1)) { printf("bad "); }
    printf("and %d %d\n", i, calls);
    i = 0;
    calls = 0;
    if (i++ || f(1)) { printf("or "); }
    printf("%d %d\n", i, calls);
    calls = 0;
    if (f(1) || f(1)) { printf("or1 "); }
    if (f(0) && f(1)) { printf("bad "); }
    if (f(1) && f(0)) { printf("bad "); }
    printf("calls %d\n", calls);

    // if / else with compound conditions
    n = 0;
    for (i = -3; i <= 3; i++) {
        if (i < 0 || i > 1) {
            n = n + 1;
        } else {
            n = n + 10;
        }
    }
    printf("ifelse %d\n", n);
    n = 0;
    for (i = 0; i < 20; i++) {
        if ((i > 2 && i < 6) || (i > 10 && !(i > 13))) {
            n = n + i;
        }
    }
    printf("nested %d\n", n);
    n = 0;
    for (i = 0; i < 10; i++) {
        if (!(i == 3)) { n = n + 1; }
        if (!(i != 4)) { n = n + 100; }
        if (!i) { n = n + 1000; }
    }
    printf("not %d\n", n);

    // ! and comparisons as values
    i = 5;
    printf("val %d %d %d %d", !i, !0, !(i < 3), !!i);
    printf(" %d %d %d\n", i > 3 && i < 9, i < 3 || i > 9, (i == 5) + (i != 5));
    v = i > 3 && f(7);
    j = 0 || i;
    printf("set %d %d\n", v, j);

    // while and for with compound tests
    i = 0;
    j = 100;
    while (i < 10 && j > 95) {
        i++;
        j--;
    }
    printf("while %d %d\n", i, j);
    n = 0;
    for (i = 0; i < 100 && n < 50 || i == 0; i++) {
        n = n + 7;
    }
    printf("for %d %d\n", i, n);
    i = 0;
    while (!(i >= 4)) { i++; }
    printf("whilenot %d\n", i);
    n = 0;
    for (i = 0; i < 6; i++) {
        if (i == 1 || i == 3) { continue; }
        if (i > 4 && i < 100) { break; }
        n = n + i;
    }
    printf("contbreak %d %d\n", i, n);

    // signed, char and long sides
    i = -5;
    c = 200;
    big = 100000;
    small = -100000;
    if (i < 0 && c > 100) { printf("signed "); }
    if (big > 65535 && small < -65535) { printf("long "); }
    if (!(big == 100000) || c == 0) { printf("bad"); }
    if (i > -32768 && i < 32767 && !(c < 200)) { printf("edge "); }
    printf("%d %d %d\n", between(-5, -10, -1), between(0, -10, -1), between(32767, 0, 32767));

    // constants
    if (1 && i) { printf("k1 "); }
    if (0 || !i) { printf("bad "); }
    if (0 && f(1)) { printf("bad "); }
    printf("k %d\n", calls);
}
