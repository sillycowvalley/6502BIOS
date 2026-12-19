// Pong that plays itself, on a 128 x 64 OLED (the OLED at 0x3C on the I2C
// header). After Wren's OledThing Pong. Each paddle follows the ball while it
// comes its way, aiming a little off: each time the ball heads for it, a
// paddle picks an error of up to 14 pixels either way, and it moves no faster
// than 2.5 pixels a frame, so a bad guess or a steep shot beats it. Where the
// ball meets the paddle sets its angle, and every hit is a little faster.
// First to 9 wins; then a new game. Any key ends it.
//
// Positions and speeds are in quarter pixels, so the ball can move at shallow
// angles.

const int PH = 16;              // paddle height in pixels
const int TOP = 192;            // lowest a paddle's top can be: (64 - PH) * 4

int bx;                         // the ball's top-left corner
int by;
int vx;                         // and its speed a frame
int vy;
int ly;                         // the paddles' tops
int ry;
int lerr;                       // where each paddle aims off the ball's middle
int rerr;
int lscore;
int rscore;
int pause;                      // frames before the ball moves again
long seed;

// 0 to n - 1
int random(int n) {
    seed = seed * 1103515245 + 12345;
    return (seed / 65536 & 32767) % n;
}

// The paddle the ball now heads for picks its error: -14 to 14 pixels, in
// quarter pixels.
void aim() {
    if (vx < 0) {
        lerr = (random(15) - 7) * 8;
    } else {
        rerr = (random(15) - 7) * 8;
    }
}

// The ball from the middle, toward the left (-1) or the right (1), at a random
// angle.
void serve(int toward) {
    bx = 62 * 4;
    by = 30 * 4;
    vx = 12 * toward;
    vy = (random(9) - 4) * 2;
    aim();
    pause = 25;
}

void newGame() {
    lscore = 0;
    rscore = 0;
    ly = TOP / 2;
    ry = TOP / 2;
    serve(1);
}

void point(int left) {
    if (left) {
        lscore++;
        serve(-1);
    } else {
        rscore++;
        serve(1);
    }
    if (lscore == 9 || rscore == 9) {
        pause = 100;            // the final score for 3 seconds
    }
}

// Off a paddle whose top is at py: the farther from its middle, the steeper.
void bounce(int x, int py) {
    bx = x;
    vy = (by + 8 - py - PH * 2) / 3;
    if (vx < 0) {
        vx = vx - 2;
        if (vx < -20) {
            vx = -20;
        }
    } else {
        vx = vx + 2;
        if (vx > 20) {
            vx = 20;
        }
    }
    vx = 0 - vx;
    aim();
}

void moveBall() {
    bx = bx + vx;
    by = by + vy;
    if (by < 0) {                               // off the top and bottom edges
        by = 0 - by;
        vy = 0 - vy;
    } else {
        if (by > 240) {
            by = 480 - by;
            vy = 0 - vy;
        }
    }
    // The left paddle's face is at x = 6, the right one's at 122 (the ball's
    // right edge at 472 / 4 + 4).
    if (vx < 0 && bx <= 24 && bx - vx > 24) {
        if (by + 16 >= ly && by <= ly + PH * 4) {
            bounce(24, ly);
        }
    } else {
        if (vx > 0 && bx >= 472 && bx - vx < 472) {
            if (by + 16 >= ry && by <= ry + PH * 4) {
                bounce(472, ry);
            }
        }
    }
    if (bx < -16) {
        point(0);
    }
    if (bx > 512) {
        point(1);
    }
}

// A paddle's new top: toward the ball, off by err, while it comes this way;
// back to the middle otherwise.
int follow(int py, int coming, int err) {
    int target;
    if (coming) {
        target = by + 8 - PH * 2 + err;
    } else {
        target = TOP / 2;
    }
    if (target > py + 10) {
        py = py + 10;
    } else {
        if (target < py - 10) {
            py = py - 10;
        } else {
            py = target;
        }
    }
    if (py < 0) {
        py = 0;
    }
    if (py > TOP) {
        py = TOP;
    }
    return py;
}

void draw() {
    int y;
    oledClear();
    for (y = 0; y < 64; y += 8) {
        oledRect(62, y, 4, 4, 1);               // the net
    }
    oledChar(48, 2, '0' + lscore);
    oledChar(76, 2, '0' + rscore);
    oledRect(2, ly / 4, 4, PH, 1);
    oledRect(122, ry / 4, 4, PH, 1);
    oledRect(bx / 4, by / 4, 4, 4, 1);
    oledShow();
}

void main() {
    long next;
    if (oledBegin() == 0) {
        printf("No OLED at 0x3C\n");
        return;
    }
    printf("Pong: any key ends it\n");
    seed = millis();
    newGame();
    next = millis();
    while (kbhit() == 0) {
        if (pause > 0) {
            pause--;
            if (pause == 0 && (lscore == 9 || rscore == 9)) {
                newGame();
            }
        } else {
            moveBall();
        }
        ly = follow(ly, vx < 0, lerr);
        ry = follow(ry, vx > 0, rerr);
        draw();
        next += 30;
        while (millis() < next) {
        }
    }
    getch();
}
