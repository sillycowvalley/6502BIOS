int fibo(int n) {
    if (n <= 1) {
        return n;
    }
    return fibo(n-1) + fibo(n-2);
}

void main() {
    int f = 12;
    int total = fibo(f);
    printf("Fibo(%d)=%d\n", f, total);
}
