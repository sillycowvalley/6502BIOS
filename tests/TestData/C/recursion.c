// Recursion in cc: a recursive function with few variables keeps them in zero page, and a
// call in its cycle saves those it still reads after the call (CC.md, Calls). CcTests.Recursion
// checks what this prints.

int calls;

// one byte parameter, read after the call
int down(char c) {
    int r;
    if (c == 0) { return 0; }
    r = down(c - 1);
    return r + c;
}

// two int parameters; an argument that is itself a call
int ack(int m, int n) {
    calls++;
    if (m == 0) { return n + 1; }
    if (n == 0) { return ack(m - 1, 1); }
    return ack(m - 1, ack(m, n - 1));
}

// a pointer, an int and a byte, all read after the call
int fill(char* p, int n, char c) {
    int s;
    if (n == 0) { return 0; }
    *p = c;
    s = fill(p + 1, n - 1, c + 1);
    return s + *p + n;
}

// each other's
int odd(int n) {
    int r;
    if (n <= 0) { return 1; }
    r = even(n - 1);
    return r + n;
}
int even(int n) {
    int r;
    if (n <= 0) { return 2; }
    r = odd(n - 2);
    return r * 2 + n;
}

// in a loop: everything is kept
int tree(int d) {
    int i;
    int s;
    if (d == 0) { return 1; }
    s = 0;
    for (i = 0; i < 3; i++) {
        s = s + tree(d - 1);
    }
    return s + i;
}

// both sides of a + are calls
int fib(int n) {
    if (n < 2) { return n; }
    return fib(n - 1) + fib(n - 2);
}

// too many bytes for zero page: in a frame
long big(long a, long b, long n) {
    if (n == 0) { return a; }
    return big(b, a + b, n - 1) + 0;
}

int add3(int a, int b, int c) {
    return a + b + c;
}

int sq(int x) {
    return x * x;
}

void main() {
    char* buffer;
    int a;
    int b;
    buffer = malloc(16);
    printf("down %d\n", down(20));
    calls = 0;
    a = ack(2, 3);
    printf("ack %d %d\n", a, calls);
    a = fill(buffer, 10, 'a');
    printf("fill %d %c%c\n", a, buffer[0], buffer[9]);
    a = odd(9);
    b = even(10);
    printf("odd %d even %d\n", a, b);
    printf("tree %d\n", tree(4));
    printf("fib %d\n", fib(fib(7)));
    printf("big %ld\n", big(0, 1, 30));
    a = add3(sq(2), sq(3), add3(1, 2, sq(4)));
    b = add3(fib(5), down(3), ack(1, 2));
    printf("args %d %d\n", a, b);
}
