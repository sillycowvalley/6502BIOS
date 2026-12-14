// cc's pointer loops (Docs/CC.md) and the loops around them: each line prints what it checks.
int limit;

int bump() {
    limit--;
    return 5;
}

int sum(char* p, int n) {
    int i;
    int s;
    s = 0;
    for (i = 0; i < n; i++) {
        s = s + p[i];
    }
    return s;
}

int find(char* p, int n, char x) {
    int i;
    for (i = 0; i < n; i++) {
        if (p[i] == x) {
            return i;
        }
    }
    return -1;
}

void main() {
    char* a;
    char* b;
    char* rom;
    int i;
    int j;
    int k;
    int n;
    int step;
    char c;
    char cs;

    a = malloc(64);
    b = malloc(64);

    // up to a constant (i not read after), then <= a variable (i read after)
    for (i = 0; i < 64; i++) {
        a[i] = 0;
    }
    n = 9;
    for (i = 0; i <= n; i++) {
        a[i] = 1;
    }
    printf("le %d %d\n", i, sum(a, 64));

    // a step of 3 to a constant, i read in the loop and after
    for (i = 0; i < 20; i += 3) {
        a[i] = i;
    }
    printf("step %d %d\n", i, sum(a, 20));

    // down to 0 by 1, i after
    for (i = 9; i >= 0; i--) {
        b[i] = 'a' + i;
    }
    b[10] = 0;
    printf("down %d %s\n", i, b);

    // down by 2 to a constant, j after
    for (j = 15; j > 2; j -= 2) {
        b[j] = 'X';
    }
    printf("odd %d %s\n", j, b);

    // a while, its step in its body, k after
    k = 2;
    while (k <= 20) {
        a[k] = 7;
        k += 4;
    }
    printf("while %d\n", k);

    // != with a step of -1 written += -1
    n = 0;
    for (i = 5; i != 0; i += -1) {
        n = n + a[i];
    }
    printf("ne %d %d\n", n, i);

    // loops that never run
    j = 0;
    for (i = 8; i < 3; i++) {
        a[i] = 99;
        j++;
    }
    k = 30;
    while (k < 10) {
        a[k] = 99;
        k++;
    }
    printf("never %d %d %d\n", j, i, k);

    // a char index (no pointer), then continue and break
    for (c = 0; c < 26; c++) {
        b[c] = 'A' + c;
    }
    b[26] = 0;
    n = 0;
    for (i = 0; i < 26; i++) {
        if (b[i] == 'E') {
            continue;
        }
        if (b[i] == 'K') {
            break;
        }
        n++;
    }
    printf("char %s %d %d\n", b, n, i);
    printf("find %d %d\n", find(b, 26, 'Q'), find(b, 26, '!'));

    // one in another, the inner starting at the outer's variable
    for (i = 0; i < 4; i++) {
        b[i] = '0' + i;
        for (j = i; j < 4; j++) {
            a[j] = a[j] + 1;
        }
    }
    b[4] = 0;
    printf("nest %d %d %d %d %s\n", a[0], a[1], a[2], a[3], b);

    // a bound the loop's call changes: no pointer
    limit = 3;
    n = 0;
    for (i = 0; i < limit; i++) {
        b[i] = bump();
        n++;
    }
    printf("call %d %d\n", n, limit);

    // steps in variables, int and char
    step = 5;
    for (k = 1; k < 30; k += step) {
        a[k] = 2;
    }
    cs = 4;
    for (j = 0; j < 10; j += cs) {
        b[j] = 1;
    }
    printf("var %d %d\n", k, j);

    // a while that steps first, with continue
    for (i = 0; i < 12; i++) {
        b[i] = 0;
    }
    b[3] = 2;
    b[7] = 2;
    k = 0;
    n = 0;
    while (k < 10) {
        k++;
        if (b[k] == 2) {
            continue;
        }
        n++;
    }
    printf("wcont %d %d %d\n", n, k, sum(b, 12));

    // a for with no init
    i = 60;
    for (; i < 64; i++) {
        a[i] = 3;
    }
    printf("noinit %d %d\n", i, sum(a, 64));

    // near the top of memory: the end (rom + 30000) is past 0xFFFF
    rom = 0xFE00;
    n = 0;
    for (k = 0; k <= 30000; k += 100) {
        c = rom[k];
        n++;
        if (k > 250) {
            break;
        }
    }
    printf("top %d %d\n", n, k);
    free(b);
    free(a);
}
