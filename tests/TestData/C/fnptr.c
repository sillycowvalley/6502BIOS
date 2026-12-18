// Function pointers (CcTests.FunctionPointers): declared as void (*f)() or int (*f)(), set from a
// function's name or an int, called as f() (no arguments; an int back), held in a const byte
// array (two bytes each, low first). A function called through a pointer gets zero page apart
// from its callers', and a recursion through a pointer saves what it needs.

int total;
int depth;
int (*op)();
void (*hook)();

void a() { total = total + 1; }
void b() { total = total + 20; }
void c() { total = total + 300; }
int seven() { return 7; }

const char* table = { 9, 0, a, b, 0, c, 7 };

void call(int n) {
    void (*f)();
    char* p;
    p = table + 2 + n + n;
    if (n > 1) { p = p + 1; }
    f = p[0] + p[1] * 256;
    f();
}

void loop3(int n) {
    void (*f)();
    int i;
    f = a;
    if (n > 5) { f = b; }
    for (i = 0; i < 3; i++) { f(); }
}

int clobber() {
    int x;
    int y;
    x = 100;
    y = 200;
    return x + y;
}

int keeps() {
    int x;
    int y;
    int (*f)();
    x = 11;
    y = 22;
    f = clobber;
    return f() + x + y;
}

int down() {
    int keep;
    keep = depth;
    if (depth == 0) { return 0; }
    depth = depth - 1;
    return op() + keep;
}

void main() {
    int (*g)();
    total = 0;
    call(0);
    call(1);
    call(2);
    printf("table %d %d %d %d\n", total, table[0], table[6], table[9]);
    total = 0;
    loop3(1);
    loop3(9);
    hook = c;
    hook();
    g = seven;
    printf("calls %d %d\n", total, g());
    printf("zp %d\n", keeps());
    depth = 5;
    op = down;
    printf("cycle %d\n", op());
}
