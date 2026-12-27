# C for Hopper BIOS: the language

## Overview
The C that `cc` compiles on the board: pointer operations, file I/O, dynamic memory, logical and bitwise operators, global variables and constants. How cc works, what it writes and how fast it is: [CC.md](CC.md).

## Language Specification

### Supported Types
- `void` - No value
- `char` - 8-bit value (unsigned)
- `int` - 16-bit signed integer (widened to 32 bits with its sign)
- `long` - 32-bit signed integer
- `char*` - 16-bit pointer to char (strings and buffers), unsigned
- `float` - 32-bit IEEE 754 single precision (`Applets/System/Float.asm`: round to nearest,
  denormals flushed to zero); `double` is the same type (32 bits, not 64)
- `void (*f)()` (`int (*f)()`, any return type) - a pointer to a function: a 16-bit address, as
  a `char*` ([Function pointers](#function-pointers))

### Function pointers
A global or a local (not a parameter) can hold a function's address:

```c
void (*hook)();
const char* handlers = { 0, 0, clear, run, list };   // addresses, 2 bytes each, low first

void dispatch(int n) {
    void (*f)();
    f = rd(handlers + n + n);   // any int or char* is an address
    f();
}
```

- A function's name used as a value (not called) is its address (a `char*`): `hook = clear;`.
- `f()` with `f` a variable calls the address it holds. Such a call takes no arguments (error
  0x0D), so a function called this way should have no parameters; its value comes back as an
  `int`. A machine-code routine at an address can be called the same way (`f = 0xC000; f();`).
- A `const char*` byte array may name functions: each name is the function's address, two bytes,
  low first.
- `(*f)()` and `&f` are not taken; write `f()` and `f`.
- cc counts a call through a pointer as a call to every function whose name is used as a value
  (in code or in a byte array), so their variables in zero page stay apart from the caller's and a
  recursion through a pointer saves what it needs, as a direct call's does.

### Type Conversion Rules
- **Implicit promotion**: Narrower types promote to wider in binary operations
- **Assignment truncation**: Wide to narrow assignments truncate without warning
- **Floats**: an operation with a `float` on either side is done in `float`; an integer becomes
  a float exactly (or rounded to nearest above 2^24) and a float becomes an integer toward zero
- **Function arguments**: Promote to match parameter type
- **Return values**: Convert to declared return type

### Literals

#### Integer Literals
Integer literals can be specified in decimal or hexadecimal format:
- **Decimal**: `42`, `100`, `65535`
- **Hexadecimal**: `0x2A`, `0xFF`, `0x1000` (case-insensitive: `0X2a` also valid)

#### Float Literals
Digits, a `.` and more digits: `1.5`, `0.0234375`, `2.`. cc works out the nearest float when it
compiles (up to 9 significant digits; no exponent, no leading `.`).

#### Character Literals
Single characters in single quotes: `'A'`, `'\n'`, `'\0'`

#### String Literals
Null-terminated strings in double quotes: `"Hello World\n"`

### Global Declarations

#### Global Constants
Global constants must be initialized with literal values only:
```c
const int MAX_SIZE = 100;
const char DELIMITER = ',';
const long BIG_NUMBER = 1000000;
const int HEX_VALUE = 0xFF;
```

**Special Case: const char* Initialization**

Constant string pointers can be initialized using either traditional string literals or byte array syntax:

```c
// Traditional string literal
const char* message = "Hello World!";

// Byte array initializer (new)
const char* data = { 'H', 'e', 'l', 'l', 'o', 
                     0x20,  // space character
                     'W', 'o', 'r', 'l', 'd', '!',
                     0x00   // null terminator
                   };

// Mixing character literals and hex values
const char* buffer = { 0x01, 0x02, 'A', 'B', 0x00 };
```

**Restrictions:**
- Must be initialized at declaration
- Initializer must be a literal value (no expressions)
- Array initializers for const char* can mix character literals and integer literals (decimal or hex)
- Stored in program memory as compile-time constants
- A byte array holds exactly the bytes written, 0s included (`{ 1, 0, 2 }` is three bytes; no 0
  is added at its end): end it with `0x00` to use it as a string

#### Global Variables
Global variables are declared without initialization:
```c
int counter;
char* buffer;
long total;
```

**Restrictions:**
- Cannot be initialized at declaration
- Must be explicitly initialized in code before use
- Allocated in zero page (from 0x70; with the variables of functions that are not recursive, up to 0xDF)
- Maximum space for globals limited by zero page availability

### Operators

#### Arithmetic Operators
- Binary: `+`, `-`, `*`, `/`, `%`
- Unary: `-` (negation)

#### Logical Operators
- `&&` (logical AND with short-circuit evaluation)
- `||` (logical OR with short-circuit evaluation)
- `!` (logical NOT: 1 if its operand is 0, else 0)

#### Bitwise Operators
- `&` (bitwise AND)
- `|` (bitwise OR)
- `^` (bitwise XOR)
- `~` (bitwise NOT: `~x` is `x ^ -1`; on a `char` it is an `int`, as in C)
- `<<`, `>>` (shifts): the result has the left side's type (a `char` is an `int` first). `>>` is
  arithmetic on an `int` or a `long` (the sign comes in at the top: `-100 >> 3` is `-13`) and
  logical on a `char*`. A count is 0 to the type's bits less 1; a larger or negative one is not
  defined (as in C)

#### Comparison Operators
- `<`, `>`, `<=`, `>=`, `==`, `!=`

#### Assignment Operators
- Simple assignment: `=`
- Compound assignment: `+=`, `-=`, `<<=`, `>>=`

#### Increment/Decrement Operators
- Postfix: `++`, `--` (e.g., `i++`, `count--`). On a `float` only where the value is not
  used (`f++;`, a `for`'s next): cc makes it `f = f + 1.0` (`f - 1.0`), as `f += 1.0` is

#### Pointer Operators
- Dereference: `*ptr` (read value at pointer)
- Address-of: `&var` (get address of variable) [planned]
- Array indexing: `buffer[n]` (equivalent to `*(buffer + n)`)

#### Not Supported
The lexer stops with `UnexpectedCharacter` (or the parser with a syntax error) on these:
- `?:` (the conditional operator)
- `&var` (address-of; see Pointer Operators)
- `*=`, `/=`, `%=`, `&=`, `|=`, `^=` (only `+=`, `-=`, `<<=` and `>>=`)
- prefix `++i` and `--i` (only postfix)

### Control Structures
- `if` / `else` statements
- `for` loops
- `while` loops
- `switch` with `case` and `default` labels: a `case` value is a constant (a literal, a `const`,
  or an expression of them); a case runs on into the next unless it ends with `break` (or
  `return`); the value switched on is worked out once. It can switch on a `char`, an `int` or a
  `long`, and the switch is a chain of tests, in order ([CC.md](CC.md#switch))
- `break` statement (exit from nearest enclosing loop or `switch`)
- `continue` statement (skip to the next iteration; in a `for`, its next expression runs first)
- `return` statements

### Grammar (Extended)
```
<program> ::= <global-decl>* <function>+

<global-decl> ::= <const-decl> | <var-decl>

<const-decl> ::= "const" <type> <identifier> "=" <initializer> ";"

<initializer> ::= <literal> | <array-initializer>

<array-initializer> ::= "{" <array-element> ("," <array-element>)* ","? "}"

<array-element> ::= <char-literal> | <integer>

<var-decl> ::= <type> <identifier> ";"

<function> ::= <type> <identifier> "(" <param-list>? ")" <compound-stmt>

<statement> ::= <var-decl>
              | <expr-stmt>
              | <if-stmt>
              | <while-stmt>
              | <for-stmt>
              | <switch-stmt>
              | <return-stmt>
              | <break-stmt>
              | <continue-stmt>
              | <compound-stmt>

<if-stmt> ::= "if" "(" <expression> ")" <statement> ("else" <statement>)?

<while-stmt> ::= "while" "(" <expression> ")" <statement>

<switch-stmt> ::= "switch" "(" <expression> ")" "{" <label>+ (<label> | <statement>)* "}"

<label> ::= "case" <expression> ":" | "default" ":"

<for-stmt> ::= "for" "(" <expr-stmt> <expression> ";" <expression>? ")" <statement>

<break-stmt> ::= "break" ";"

<continue-stmt> ::= "continue" ";"

<expression> ::= <assignment>
<assignment> ::= <logical-or> (("=" | "+=" | "-=" | "<<=" | ">>=") <assignment>)?
<logical-or> ::= <logical-and> ("||" <logical-and>)*
<logical-and> ::= <bitwise-or> ("&&" <bitwise-or>)*
<bitwise-or> ::= <bitwise-xor> ("|" <bitwise-xor>)*
<bitwise-xor> ::= <bitwise-and> ("^" <bitwise-and>)*
<bitwise-and> ::= <equality> ("&" <equality>)*
<equality> ::= <relational> (("==" | "!=") <relational>)*
<relational> ::= <shift> (("<" | ">" | "<=" | ">=") <shift>)*
<shift> ::= <additive> (("<<" | ">>") <additive>)*
<additive> ::= <multiplicative> (("+" | "-") <multiplicative>)*
<multiplicative> ::= <unary> (("*" | "/" | "%") <unary>)*
<unary> ::= ("*" | "-" | "!" | "~" | "+")* <postfix>
<postfix> ::= <primary> ("++" | "--" | "[" <expression> "]" | "(" <arg-list>? ")")*
<primary> ::= <identifier> | <literal> | "(" <expression> ")"
<literal> ::= <integer> | <string> | <char-literal>
<integer> ::= <decimal-integer> | <hex-integer>
<decimal-integer> ::= [0-9]+
<hex-integer> ::= "0" ("x" | "X") [0-9A-Fa-f]+
<char-literal> ::= "'" <character> "'"
<string> ::= '"' <character>* '"'
```

**Operator Precedence** (from highest to lowest):
1. Postfix: `++`, `--`, `[]`, `()`
2. Unary: `*`, `-`, `!`, `~`
3. Multiplicative: `*`, `/`, `%`
4. Additive: `+`, `-`
5. Shift: `<<`, `>>`
6. Relational: `<`, `>`, `<=`, `>=`
7. Equality: `==`, `!=`
8. Bitwise AND: `&`
9. Bitwise XOR: `^`
10. Bitwise OR: `|`
11. Logical AND: `&&`
12. Logical OR: `||`
13. Assignment: `=`, `+=`, `-=`, `<<=`, `>>=`

## Built-in Functions

- Console: `printf` (`%d %ld %u %x %X %s %c %f %%`; `%x` takes a width, `%f` digits after the
  point: `%.2f`, 6 if not given, rounded), `putchar(c)`, `getch()`, `kbhit()` (also true after
  Ctrl+C or the NMI button)
- Time: `millis()`, `seconds()`, `delay(ms)`
- Pins: `pinMode(pin, mode)` (0 input, 1 output), `digitalWrite(pin, value)` (0 or 1); pins 0-15, and 16-31 on the v3 board's GPIO card (`Samples/chase.c`)
- Memory: `malloc(size)`, `free(p)`
- Files: `fopen`, `fclose`, `fgetc`, `fputc`, `fread`, `fwrite`; `dirEntry(folder, n)`: the name of
  the folder's entry n (0 the first; `""` the current folder), with `/` after a folder's name, or 0
  past the last. The name is in a buffer the next call uses again. Asking for n + 1 straight after
  n carries on from there, so a listing is one BIOS call a name:
  `n = 0; s = dirEntry("", n); while (s != 0) { printf("%s\n", s); n++; s = dirEntry("", n); }`
- OLED (a 128 x 64 SSD1306 at I2C address 0x3C on the I2C header): `oledBegin()` (1 if it
  answered, 0 if not; call it once, first), `oledClear()`, `oledPixel(x, y, on)`,
  `oledRect(x, y, w, h, on)` (filled), `oledChar(x, y, c)`, `oledText(x, y, s)` (5 x 7 characters,
  6 pixels apart, a to z shown as A to Z), `oledShow()` (sends the picture: I2C fast mode, about 24 ms at 14.7456 MHz).
  They draw in a frame buffer; nothing off the screen is drawn. `on` is 0 to clear, else set.
  The driver is the C runtime's `COled` unit ([CC.md](CC.md#coled)): a program that calls an
  `oled` function uses it. It uses zero page 0x68-0x6F and M0-M16.

## Example Programs

### Using Hex Literals and Array Initializers
```c
// Hex literals in various contexts
const int MASK = 0xFF;
const long ADDRESS = 0x8000;

// Array initializer for const char*
const char* protocol = { 0x01, 0x02, 0x03, 0x04, 0x00 };
const char* mixed = { 'C', 'M', 'D', ':', 0x20, 0x00 };

void test_hex() {
    int value = 0xABCD;
    char byte = 0xFF;
    
    printf("Value: 0x%04X\n", value);
    printf("Byte: 0x%02X\n", byte);
    
    // Using hex in comparisons
    if (byte == 0xFF) {
        printf("Byte is all ones\n");
    }
    
    // Hex in expressions
    int masked = value & 0xFF00;
    printf("Masked: 0x%04X\n", masked);
}

void test_array_init() {
    // Traditional string
    const char* str1 = "Hello";
    
    // Array initializer - equivalent
    const char* str2 = { 'H', 'e', 'l', 'l', 'o', 0x00 };
    
    // Binary protocol data
    const char* header = { 
        0xAA, 0x55,      // Magic number
        0x01, 0x00,      // Version 1.0
        0x10, 0x00,      // Length = 16
        'D', 'A', 'T', 'A',  // Tag
        0x00
    };
    
    printf("str1: %s\n", str1);
    printf("str2: %s\n", str2);
    printf("Header magic: 0x%02X%02X\n", header[0], header[1]);
}
```

### Using Logical and Bitwise Operators
```c
void test_operators() {
    int a = 5;      // 0101 in binary
    int b = 3;      // 0011 in binary
    
    // Bitwise operations
    printf("5 & 3 = %d\n", a & b);   // 1 (0001)
    printf("5 | 3 = %d\n", a | b);   // 7 (0111)
    printf("5 ^ 3 = %d\n", a ^ b);   // 6 (0110)
    printf("~5 = %d\n", ~a);         // -6
    printf("5 << 2 = %d\n", a << 2); // 20
    printf("-20 >> 2 = %d\n", -20 >> 2); // -5 (the sign comes in)
    
    // Logical operations with short-circuit
    if (a > 0 && b > 0) {
        printf("Both positive\n");
    }
    
    if (a == 0 || check_condition()) {
        // check_condition() only called if a != 0
        printf("At least one true\n");
    }
    
    // Mixed operations showing precedence
    int c = 2 & 3 | 4;    // (2&3)|4 = 2|4 = 6
    int d = 5 & 7 == 7;   // 5&(7==7) = 5&1 = 1
    printf("c=%d d=%d\n", c, d);
}
```

### Loop Control with Break and Continue
```c
void find_prime() {
    int n, i, is_prime;
    
    for (n = 2; n < 100; n++) {
        is_prime = 1;
        
        for (i = 2; i < n; i++) {
            if (n % i == 0) {
                is_prime = 0;
                break;  // Exit inner loop early
            }
        }
        
        if (is_prime) {
            printf("%d ", n);
        }
    }
    printf("\n");
}

void skip_vowels(char* text) {
    int i = 0;
    
    while (text[i]) {
        char c = text[i++];
        
        // Skip vowels
        if (c == 'a' || c == 'e' || c == 'i' || 
            c == 'o' || c == 'u') {
            continue;  // Skip to next iteration
        }
        
        putchar(c);
    }
    putchar('\n');
}
```

### Bit Manipulation Example
```c
void print_bits(int value) {
    int i;
    
    for (i = 15; i >= 0; i--) {
        if ((value >> i) & 1) {  // the bits from the top
            putchar('1');
        } else {
            putchar('0');
        }
    }
    putchar('\n');
}

char hex_digit(char d) {
    switch (d) {
        case 10: case 11: case 12: case 13: case 14: case 15:
            return 'A' + d - 10;
        default:
            return '0' + d;
    }
    return '?';
}

void set_flags() {
    int flags = 0;
    const int FLAG_A = 0x01;
    const int FLAG_B = 0x02;
    const int FLAG_C = 0x04;
    const int FLAG_D = 0x08;
    
    // Set flags using hex values
    flags = flags | FLAG_A;  // Set bit 0
    flags = flags | FLAG_C;  // Set bit 2
    
    // Test flags
    if (flags & FLAG_A) {
        printf("FLAG_A is set\n");
    }
    
    // Clear a flag
    flags = flags & ~FLAG_B;
    flags = flags ^ FLAG_D;  // Toggle bit 3
}
```

## Not supported

- `%`, `&` and `|` on floats; `++` and `--` on a float whose value is used (`y = f++`: error
  0x0C, not implemented); C's `fmod`
- Initialising a global variable where it is declared
- Arrays other than through a `char*` (no multi-dimensional arrays)
