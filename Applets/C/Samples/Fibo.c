// Recursive Fibonacci benchmark (time it with `time fibo`)
int fibo(int n) {
    if (n <= 1) {
        return n;
    }
    return fibo(n-1) + fibo(n-2);
}

void benchmark(char* name, int arg, int loops) {
    int result;
    int count;

    for (count = 0; count < loops; count++) {
        result = fibo(arg);
    }

    printf("%s(%d) = %d\n", name, arg, result);
}

void main() {
    benchmark("Fibo", 10, 5);
}
