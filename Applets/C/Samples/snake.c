// Snake that plays itself, on a 128 x 64 OLED (the OLED at 0x3C on the I2C
// header). After Wren's OledThing Snake. The snake heads for the blinking
// food, steering round the walls and its own body and away from dead ends; it
// grows a cell each time it eats, and when it is boxed in it shows GAME OVER
// and its score, then starts again. Any key ends it.
//
// The board is 31 x 15 cells of 4 x 4 pixels inside a border. Which cells the
// snake fills is kept in grid, a byte a cell, so a move is checked without
// searching the body; the body itself is a ring of cells, head at sx[head],
// sy[head]. (CC has no arrays: these are buffers from malloc.)

const int W = 31;               // cells across
const int H = 15;               // and down
const int RING = 64;            // the body's ring: at most RING - 1 cells long

char* sx;
char* sy;
char* grid;
int head;
int length;
int dir;                        // 0 right, 1 down, 2 left, 3 up
int fx;                         // the food
int fy;
int score;
int over;                       // frames left of GAME OVER, else 0
int blink;
long seed;

// 0 to n - 1
int random(int n) {
    seed = seed * 1103515245 + 12345;
    return (seed / 65536 & 32767) % n;
}

// A cell on the screen: on (1) or off (0).
void cell(int x, int y, int on) {
    oledRect(2 + 4 * x, 2 + 4 * y, 4, 4, on);
}

// Fills (1) or empties (0) a cell, on the screen and in grid.
void mark(int x, int y, int v) {
    grid[y * W + x] = v;
    cell(x, y, v);
}

// 1 for a wall or a cell of the snake.
int taken(int x, int y) {
    if (x < 0 || x >= W || y < 0 || y >= H) {
        return 1;
    }
    return grid[y * W + x];
}

// How many ways on there are from a cell.
int exits(int x, int y) {
    int n;
    n = 0;
    if (taken(x + 1, y) == 0) {
        n++;
    }
    if (taken(x - 1, y) == 0) {
        n++;
    }
    if (taken(x, y + 1) == 0) {
        n++;
    }
    if (taken(x, y - 1) == 0) {
        n++;
    }
    return n;
}

void border() {
    oledRect(0, 0, 128, 2, 1);
    oledRect(0, 62, 128, 2, 1);
    oledRect(0, 0, 2, 64, 1);
    oledRect(126, 0, 2, 64, 1);
}

// The food, on a free cell.
void placeFood() {
    fx = random(W);
    fy = random(H);
    while (taken(fx, fy)) {
        fx = random(W);
        fy = random(H);
    }
    cell(fx, fy, 1);
}

void newGame() {
    int i;
    oledClear();
    border();
    for (i = 0; i < W * H; i++) {
        grid[i] = 0;
    }
    length = 3;
    head = 2;
    for (i = 0; i < 3; i++) {
        sx[i] = 5 + i;
        sy[i] = 7;
        mark(5 + i, 7, 1);
    }
    dir = 0;
    score = 0;
    placeFood();
}

// The tail's last cell goes.
void unmark() {
    int t;
    t = (head - length + 1) & (RING - 1);
    mark(sx[t], sy[t], 0);
}

void gameOver() {
    oledClear();
    border();
    oledText(37, 20, "GAME OVER");
    oledText(40, 36, "SCORE");
    oledChar(76, 36, '0' + score / 100);
    oledChar(82, 36, '0' + score / 10 % 10);
    oledChar(88, 36, '0' + score % 10);
    over = 40;                  // about 3 seconds
}

int abs(int v) {
    if (v < 0) {
        return 0 - v;
    }
    return v;
}

// The cell next to the head in direction d: 0 right, 1 down, 2 left, 3 up.
int nextX(int d) {
    return sx[head] + (d == 0) - (d == 2);
}

int nextY(int d) {
    return sy[head] + (d == 1) - (d == 3);
}

// What a move in direction d is worth (lower is better), 32767 if it cannot be
// made.
int cost(int d) {
    int nx;
    int ny;
    int e;
    int s;
    if (d == ((dir + 2) & 3)) {
        return 32767;                           // never straight back
    }
    nx = nextX(d);
    ny = nextY(d);
    if (taken(nx, ny)) {
        return 32767;
    }
    e = exits(nx, ny);
    s = (abs(nx - fx) + abs(ny - fy)) * 2 - e * 3;
    if (e == 0 && (nx != fx || ny != fy)) {
        s += 200;                               // a dead end
    }
    if (d == dir) {
        s--;                                    // straight on, all else equal
    }
    return s;
}

// One step: the best way on, then the body follows, eating or not.
void move() {
    int d;
    int best;
    int bestScore;
    int s;
    int nx;
    int ny;
    int eat;
    best = -1;
    bestScore = 32767;
    for (d = 0; d < 4; d++) {
        s = cost(d);
        if (s < bestScore) {
            bestScore = s;
            best = d;
        }
    }
    if (best < 0) {
        gameOver();
        return;
    }
    dir = best;
    nx = nextX(dir);
    ny = nextY(dir);
    eat = nx == fx && ny == fy;
    if (eat && length < RING - 1) {
        length++;
    } else {
        unmark();
    }
    head = (head + 1) & (RING - 1);
    sx[head] = nx;
    sy[head] = ny;
    mark(nx, ny, 1);
    if (eat) {
        score++;
        placeFood();
    } else {
        blink = 1 - blink;                      // the food blinks
        cell(fx, fy, blink);
    }
}

void main() {
    long next;
    if (oledBegin() == 0) {
        printf("No OLED at 0x3C\n");
        return;
    }
    sx = malloc(RING);
    sy = malloc(RING);
    grid = malloc(W * H);
    printf("Snake: any key ends it\n");
    seed = millis();
    over = 0;                   // globals start as whatever was there
    blink = 0;
    newGame();
    oledShow();
    next = millis();
    while (kbhit() == 0) {
        if (over > 0) {
            over--;
            if (over == 0) {
                newGame();
            }
        } else {
            move();
        }
        oledShow();
        next += 70;
        while (millis() < next) {
        }
    }
    getch();
}
