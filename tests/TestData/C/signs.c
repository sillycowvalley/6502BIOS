// Signs (Applets/C/Signs.asm): an int * / % whose two sides cc knows are not negative calls
// CMath's unsigned routine (Mul16U, Div16U, Mod16U); every other one stays signed and
// truncates toward zero, the remainder with the dividend's sign. (A variable is known not
// negative or not for the whole function.)

int g;

int half(int x) {
    return x / 2;               // a parameter: signed
}

void main() {
    int n;
    int k;
    int q;
    int r;
    int p;
    int a;
    int b;
    int s;
    int j;

    // unsigned: for counters from 0 and 1, bounded by literals
    q = 0;
    r = 0;
    p = 0;
    for (n = 0; n < 50; n++) {
        for (k = 1; k <= 7; k++) {
            q = q + n / k;
            r = r + n % k;
            p = p + n * k;
        }
    }
    printf("u %d %d %d\n", q, r, p);

    // signed: a negative store, a negative divisor, a global, a parameter
    a = 7;
    b = -2;
    printf("s %d %d", a / b, a % b);
    a = -7;
    b = 2;
    printf(" %d %d\n", a / b, a % b);
    for (n = 0; n < 5; n++) {
        printf("%d ", (n - 2) / 2);  // n - 2: not known not negative
    }
    g = -9;
    printf("g %d %d p %d\n", g / 4, g % 4, half(-9));

    // signed: a counter its for's body stores
    s = 0;
    for (j = 1; j < 4; j++) {
        s = s + 60 / j;
        j = j / 1;
    }
    printf("b %d\n", s);
}
