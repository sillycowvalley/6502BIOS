// Adds and subtracts of a constant under 256 whose carry or borrow moves the high byte
// (cc makes the last byte's ADC #0 / SBC #0 an INC or DEC under if (C) / if (NC)).

int g;

void main() {
    int a;
    int n;
    int i;
    long l;
    char c;

    a = 250;
    a = a + 10;
    printf("add %d", a);
    a = 32760;
    a = a + 10;
    printf(" %d", a);
    a = -1;
    a = a + 3;
    printf(" %d", a);
    a = 100;
    a += 7;
    printf(" %d\n", a);

    a = 256;
    a = a - 3;
    printf("sub %d", a);
    a = 0;
    a = a - 5;
    printf(" %d", a);
    a = -32766;
    a = a - 10;
    printf(" %d", a);
    a = 300;
    a -= 45;
    printf(" %d\n", a);

    l = 65535;
    l = l + 2;
    printf("long %ld", l);
    l = 16777215;
    l = l + 1;
    printf(" %ld", l);
    l = 0;
    l = l - 1;
    printf(" %ld", l);
    l = 16777216;
    l = l - 1;
    printf(" %ld\n", l);

    g = 200;
    g = g + 100;
    c = 250;
    c = c + 10;
    n = 0;
    for (i = 0; i < 100; i++) {
        n = n + 7;
    }
    printf("glob %d char %d loop %d\n", g, c, n);
}
