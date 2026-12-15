// Tail calls to other functions (CcTests.GeneralTailCalls): a call that is a recursive function's
// last action drops its frame before the callee's arguments are stored (they are worked out
// first, from its parameters and locals), and asm makes the call and return one JMP.
int calls;

// mutual recursion 1000 deep: without tail calls it would overrun the 6502 stack and the frames
char isEven(int n) {
    if (n == 0) {
        return 1;
    }
    return isOdd(n - 1);
}

char isOdd(int n) {
    if (n == 0) {
        return 0;
    }
    return isEven(n - 1);
}

// to a function with fewer parameter bytes (9 to 6), more (6 to 9), and to one in zero page
long fin(long v, char k) {
    return v * 10 + k;
}

long big(int n, long x, char c, int d) {
    long t;
    t = x + d;
    if (n <= 0) {
        return t + c;
    }
    return step(n - 1, t * 3 + c);
}

long step(int n, long x) {
    if (n == 1) {
        return fin(x, 5);
    }
    return big(n - 1, x, 7, n);
}

// void: a call a return follows, and a last statement
void mark(int n) {
    calls = calls + 100;
}

void ping(int n) {
    calls++;
    if (n == 0) {
        return;
    }
    pong(n - 1);
}

void pong(int n) {
    calls++;
    if (n == 7) {
        mark(n);
        return;
    }
    ping(n - 1);
}

// a call that is not a tail call beside one that is
int plus1(int v) {
    return v + 1;
}

int mix(int n) {
    int r;
    if (n == 0) {
        return 0;
    }
    r = mix(n - 1);
    return plus1(r);
}

void main() {
    printf("%d %d %d\n", isEven(1000), isOdd(1001), isEven(777));
    printf("%ld %ld\n", big(5, 1, 2, 3), step(6, 4));
    calls = 0;
    ping(1000);
    printf("%d\n", calls);
    printf("%d\n", mix(50));
}
