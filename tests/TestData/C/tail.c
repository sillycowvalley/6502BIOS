// Tail calls (CcTests.TailCalls): a call to the function itself that is its last action is
// stores into its own frame and a jump back to its start. The arguments are all worked out
// before any is stored: gcd's swap them, sum's and count's read the parameters they replace.
int calls;

int gcd(int a, int b) {
    if (b == 0) {
        return a;
    }
    return gcd(b, a % b);
}

// three parameters of three widths, rotated
long rot(char n, int x, long y) {
    if (n == 0) {
        return y + x;
    }
    return rot(n - 1, y, x * 10 + n);
}

// a local, and the result of another call as an argument
int sum(int n, int acc) {
    int t;
    t = n;
    if (n == 0) {
        return acc;
    }
    return sum(n - 1, acc + gcd(t, 6));
}

int count2(int n) {
    calls++;
    return 0;
}

// void: its last statement, with another function's call in its argument
void count(int n) {
    calls++;
    if (n <= 0) {
        return;
    }
    count(n - 1 - count2(n));
}

// not tail calls: the result is used
int depth(int n) {
    if (n == 0) {
        return 0;
    }
    return depth(n - 1) + 1;
}

void main() {
    printf("%d %d %d\n", gcd(1071, 462), gcd(462, 1071), gcd(17, 5));
    printf("%ld\n", rot(4, 1, 2));
    printf("%d\n", sum(300, 0));
    calls = 0;
    count(500);
    printf("%d\n", calls);
    printf("%d\n", depth(100));
}
