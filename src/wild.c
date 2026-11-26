/* The Endless Wild: level N is grown from seed N, the same on every device.
 *
 * A room is built from 3 x 3 blocks, acorn spots are placed, and a reverse (pulling) breadth-first
 * search from the solved position finds the fewest pushes from every position. The start is picked
 * from the hardest positions by how much switching between acorns it needs, the same scoring that
 * chose Wild Wood. Integer maths only, so every device makes exactly the same levels.
 *
 * This is generator version 1. Changing anything below changes every level; don't, or bump
 * WILD_GEN and keep v1 for saves made with it. */

#define WILD_GEN 1
#define WILD_MAXF 40            /* floor squares (fits a 64-bit mask) */
#define WILD_TBITS 20
#define WILD_TSIZE (1u << WILD_TBITS)
#define WILD_LIMIT 400000       /* positions the search may visit */
#define WILD_TRIES 400          /* attempts per level before taking the best found so far */
#define WILD_WANT 3             /* candidates in the right difficulty to choose between */

typedef unsigned long long u64;

typedef struct { u64 boxes; unsigned char norm, depth, rep, used; } WEnt;

static WEnt *w_tab;
static unsigned *w_q, w_used;   /* the search queue; w_used: slots of the last search still to clear */
static unsigned w_rng;

static unsigned w_next(void) { w_rng ^= w_rng << 13; w_rng ^= w_rng >> 17; w_rng ^= w_rng << 5; return w_rng; }
static int w_below(int n) { return (int)(w_next() % (unsigned)n); }
static void w_seed(unsigned n, unsigned attempt)
{
    unsigned h = n * 2654435761u ^ (attempt + 1) * 2246822519u ^ 0x9E3779B9u;
    h ^= h >> 16; h *= 0x7feb352du; h ^= h >> 15; h *= 0x846ca68bu; h ^= h >> 16;
    w_rng = h ? h : 1;
    for (int i = 0; i < 4; i++) w_next();
}

static const char *const W_BLOCKS[][3] = {
 {"...",".#.",".#."}, {"#..","...",".#."}, {"..#","...","#.."}, {"...","#.#","..."},
 {"##.","##.","..."}, {".##","...","..."}, {"#.#","#..","..."}, {"...","...",".##"},
 {"...","...","..."}, {"#..","...","..."}, {"##.","...","..."}, {"###","...","..."},
 {"#..","#..","..."}, {"#..","...","..#"}, {"#..","...","#.."}, {".#.","...","..."},
 {"##.","#..","..."}, {"...",".#.","..."}, {"#.#","...","..."}, {"...","...","#.#"},
 {".#.",".#.","..."}, {"#..","##.","..."}, {"...","##.","..."}, {"#.#","...",".#."},
 {"...",".##","..."}, {"##.","...","..#"},
};
#define W_NBLOCKS ((int)(sizeof W_BLOCKS / sizeof W_BLOCKS[0]))
static const int W_DX[4] = { 1, -1, 0, 0 }, W_DY[4] = { 0, 0, 1, -1 };   /* d ^ 1 is the opposite way */

#define WG 14                    /* room grid, walls included */
typedef struct {
    int W, H;
    char g[WG][WG];              /* 1 = floor */
    int n;                       /* floor squares */
    int fx[WILD_MAXF], fy[WILD_MAXF];
    int idx[WG][WG];
    int nb[WILD_MAXF][4];
    u64 nbm[WILD_MAXF];
} WRoom;

static int w_room(WRoom *R)
{
    static const int SZ[][2] = { {2,2},{3,2},{2,3},{3,3},{3,3},{4,2},{2,4},{4,3},{3,4} };
    int s = w_below(9), bw = SZ[s][0], bh = SZ[s][1];
    R->W = bw * 3 + 2; R->H = bh * 3 + 2;
    memset(R->g, 0, sizeof R->g);
    for (int by = 0; by < bh; by++)
        for (int bx = 0; bx < bw; bx++) {
            char b[3][3], t[3][3];
            int k = w_below(W_NBLOCKS);
            for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) b[y][x] = W_BLOCKS[k][y][x] == '.';
            for (int r = w_below(4); r > 0; r--) {
                for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) t[y][x] = b[2 - x][y];
                memcpy(b, t, sizeof b);
            }
            if (w_below(2)) for (int y = 0; y < 3; y++) { char c = b[y][0]; b[y][0] = b[y][2]; b[y][2] = c; }
            for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) R->g[1 + by * 3 + y][1 + bx * 3 + x] = b[y][x];
        }
    if (bw * bh >= 6) {                                  /* a ragged outline: some corners left solid */
        int cx[4] = { 0, bw - 1, 0, bw - 1 }, cy[4] = { 0, 0, bh - 1, bh - 1 };
        for (int c = 0; c < 4; c++)
            if (w_below(100) < 35)
                for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) R->g[1 + cy[c] * 3 + y][1 + cx[c] * 3 + x] = 0;
    }
    for (int changed = 1; changed; ) {                   /* fill dead ends */
        changed = 0;
        for (int y = 1; y < R->H - 1; y++)
            for (int x = 1; x < R->W - 1; x++) {
                if (!R->g[y][x]) continue;
                int k = 0;
                for (int d = 0; d < 4; d++) k += R->g[y + W_DY[d]][x + W_DX[d]];
                if (k <= 1) { R->g[y][x] = 0; changed = 1; }
            }
    }
    /* keep the largest connected area */
    static char comp[WG][WG];
    memset(comp, 0, sizeof comp);
    int best = 0, bestc = 0, nc = 0;
    for (int y = 0; y < R->H; y++)
        for (int x = 0; x < R->W; x++) {
            if (!R->g[y][x] || comp[y][x]) continue;
            int st[WG * WG], sp = 0, cnt = 0;
            nc++;
            comp[y][x] = (char)nc; st[sp++] = y * WG + x;
            while (sp) {
                int c = st[--sp], cx = c % WG, cy = c / WG;
                cnt++;
                for (int d = 0; d < 4; d++) {
                    int nx = cx + W_DX[d], ny = cy + W_DY[d];
                    if (R->g[ny][nx] && !comp[ny][nx]) { comp[ny][nx] = (char)nc; st[sp++] = ny * WG + nx; }
                }
            }
            if (cnt > best) { best = cnt; bestc = nc; }
        }
    if (best < 14 || best > WILD_MAXF) return 0;
    R->n = 0;
    for (int y = 0; y < WG; y++)
        for (int x = 0; x < WG; x++) {
            R->idx[y][x] = -1;
            if (R->g[y][x] && comp[y][x] != bestc) R->g[y][x] = 0;
            if (R->g[y][x]) { R->idx[y][x] = R->n; R->fx[R->n] = x; R->fy[R->n] = y; R->n++; }
        }
    for (int i = 0; i < R->n; i++) {
        R->nbm[i] = 0;
        for (int d = 0; d < 4; d++) {
            int x = R->fx[i] + W_DX[d], y = R->fy[i] + W_DY[d];
            R->nb[i][d] = (x >= 0 && y >= 0 && x < WG && y < WG) ? R->idx[y][x] : -1;
            if (R->nb[i][d] >= 0) R->nbm[i] |= 1ull << R->nb[i][d];
        }
    }
    return 1;
}

static int w_low(u64 m) { int i = 0; while (!(m & 1)) { m >>= 1; i++; } return i; }

static u64 w_region(const WRoom *R, int p, u64 boxes)
{
    u64 reg = 1ull << p, fr = reg;
    while (fr) {
        u64 nf = 0;
        for (u64 m = fr; m; m &= m - 1) nf |= R->nbm[w_low(m)];
        nf &= ~boxes & ~reg;
        reg |= nf; fr = nf;
    }
    return reg;
}

static unsigned w_hash(u64 b, int norm)
{
    u64 h = b * 0x9E3779B97F4A7C15ull ^ (u64)(norm + 1) * 0xC2B2AE3D27D4EB4Full;
    h ^= h >> 29; h *= 0xBF58476D1CE4E5B9ull; h ^= h >> 32;
    return (unsigned)h & (WILD_TSIZE - 1);
}
/* the slot for (boxes, norm): found, or the empty slot where it goes */
static unsigned w_slot(u64 b, int norm)
{
    unsigned i = w_hash(b, norm);
    while (w_tab[i].used && (w_tab[i].boxes != b || w_tab[i].norm != norm)) i = (i + 1) & (WILD_TSIZE - 1);
    return i;
}
static int w_depth(const WRoom *R, u64 b, int p)
{
    unsigned i = w_slot(b, w_low(w_region(R, p, b)));
    return w_tab[i].used ? w_tab[i].depth : -1;
}

typedef struct { int ok, pushes, switches, traps, options, score, diff, boxes; char map[400]; } WCand;

static void w_text(const WRoom *R, u64 boxes, u64 goals, int p, char *out, int sz)
{
    int x0 = WG, x1 = -1, y0 = WG, y1 = -1;
    char g[WG][WG];
    for (int y = 0; y < WG; y++)
        for (int x = 0; x < WG; x++) {
            int i = R->idx[y][x];
            char c = ' ';
            if (i >= 0) {
                int b = (boxes >> i) & 1, gl = (goals >> i) & 1;
                c = b ? (gl ? '*' : '$') : i == p ? (gl ? '+' : '@') : gl ? '.' : ' ';
            } else {
                for (int dy = -1; dy <= 1; dy++)
                    for (int dx = -1; dx <= 1; dx++) {
                        int nx = x + dx, ny = y + dy;
                        if (nx >= 0 && ny >= 0 && nx < WG && ny < WG && R->idx[ny][nx] >= 0) c = '#';
                    }
            }
            g[y][x] = c;
            if (c == '#') { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
        }
    int o = 0;
    for (int y = y0; y <= y1; y++) {
        int e = x1;
        while (e >= x0 && g[y][e] == ' ') e--;
        for (int x = x0; x <= e && o < sz - 2; x++) out[o++] = g[y][x];
        if (y < y1 && o < sz - 2) out[o++] = '\n';
    }
    out[o] = 0;
}

/* One attempt, in three parts so the search can be spread over several frames:
   w_begin builds the room and the spots, w_search runs the search for a while (1 = finished),
   w_finish picks the start. */
static struct {
    WRoom R; u64 goals; int k, live;
    unsigned qh, qt, cnt, first_max; int maxd;
    unsigned rng;
} wa;

static int w_begin(unsigned n, unsigned attempt)
{
    WRoom *R = &wa.R;
    wa.live = 0;
    w_seed(n, attempt);
    if (!w_room(R)) return 0;
    static const int KS[6] = { 3, 3, 4, 4, 4, 5 };
    int k = KS[w_below(6)];
    if (k >= R->n / 4) return 0;
    int cand[WILD_MAXF], nc = 0;
    for (int i = 0; i < R->n; i++) {
        int f = 0;
        for (int d = 0; d < 4; d++) f += R->nb[i][d] >= 0;
        if (f >= 2) cand[nc++] = i;
    }
    if (nc < k) return 0;
    u64 goals = 0;
    for (int i = 0; i < k; i++) {                       /* k spots, without repeats */
        int j = i + w_below(nc - i), t = cand[i]; cand[i] = cand[j]; cand[j] = t;
        goals |= 1ull << cand[i];
    }
    /* reverse search: pull acorns away from the solved position */
    for (unsigned i = 0; i < w_used; i++) w_tab[w_q[i]].used = 0;
    w_used = 0;
    unsigned qt = 0;
    for (int p = 0; p < R->n; p++) {
        if ((goals >> p) & 1) continue;
        int nm = w_low(w_region(R, p, goals));
        unsigned s = w_slot(goals, nm);
        if (w_tab[s].used) continue;
        w_tab[s].used = 1; w_tab[s].boxes = goals; w_tab[s].norm = (unsigned char)nm; w_tab[s].depth = 0; w_tab[s].rep = (unsigned char)p;
        w_q[qt++] = s;
    }
    wa.goals = goals; wa.k = k; wa.qh = 0; wa.qt = wa.cnt = w_used = qt; wa.maxd = 0; wa.first_max = 0;
    wa.rng = w_rng; wa.live = 1;
    return 1;
}

static int w_search(int budget)
{
    const WRoom *R = &wa.R;
    unsigned qh = wa.qh, qt = wa.qt, cnt = wa.cnt;
    while (qh < qt && cnt < WILD_LIMIT) {
        if (budget-- <= 0) { wa.qh = qh; wa.qt = w_used = qt; wa.cnt = cnt; return 0; }
        unsigned s = w_q[qh++];
        u64 bx = w_tab[s].boxes;
        int d = w_tab[s].depth;
        if (d >= 250) break;
        u64 reg = w_region(R, w_tab[s].rep, bx);
        for (u64 m = bx; m && cnt < WILD_LIMIT; m &= m - 1) {
            int b = w_low(m);
            for (int di = 0; di < 4; di++) {
                int pc = R->nb[b][di];
                if (pc < 0 || !((reg >> pc) & 1)) continue;
                int pc2 = R->nb[pc][di];
                if (pc2 < 0 || ((bx >> pc2) & 1)) continue;
                u64 nb = (bx & ~(1ull << b)) | (1ull << pc);
                int nm = w_low(w_region(R, pc2, nb));
                unsigned t = w_slot(nb, nm);
                if (w_tab[t].used) continue;
                w_tab[t].used = 1; w_tab[t].boxes = nb; w_tab[t].norm = (unsigned char)nm;
                w_tab[t].depth = (unsigned char)(d + 1); w_tab[t].rep = (unsigned char)pc2;
                if (d + 1 > wa.maxd) { wa.maxd = d + 1; wa.first_max = qt; }
                w_q[qt++] = t; cnt++;
                if (cnt >= WILD_LIMIT) break;
            }
        }
    }
    wa.qh = qh; wa.qt = w_used = qt; wa.cnt = cnt;
    return 1;
}

static void w_finish(WCand *c)
{
    const WRoom *R = &wa.R;
    u64 goals = wa.goals;
    int maxd = wa.maxd, k = wa.k;
    c->ok = 0;
    wa.live = 0;
    w_rng = wa.rng;
    if (maxd < 6) return;
    /* score the first 40 of the hardest starts */
    int bestsc = -1000000; WCand best = { 0 };
    u64 bestbx = 0; int bestrep = 0;
    for (unsigned qi = wa.first_max, seen = 0; qi < wa.qt && seen < 40; qi++) {
        unsigned s = w_q[qi];
        if (w_tab[s].depth != maxd) break;
        seen++;
        u64 bx = w_tab[s].boxes;
        if ((bx & goals) && maxd < 10) continue;
        int p = w_tab[s].rep, traps = 0, options = 0, pushes = 0, switches = 0, last = -1;
        while (1) {
            int dcur = w_depth(R, bx, p);
            if (dcur <= 0) break;
            u64 reg = w_region(R, p, bx);
            int cb = -1, ct = -1, same = 0;
            for (u64 m = bx; m; m &= m - 1) {
                int b = w_low(m);
                for (int di = 0; di < 4; di++) {
                    int pc = R->nb[b][di ^ 1], t = R->nb[b][di];
                    if (pc < 0 || !((reg >> pc) & 1) || t < 0 || ((bx >> t) & 1)) continue;
                    u64 nb = (bx & ~(1ull << b)) | (1ull << t);
                    int dd = w_depth(R, nb, b);
                    options++;
                    if (dd < 0) traps++;
                    else if (dd == dcur - 1 && !same) {          /* keep pushing the same acorn if we can */
                        if (cb < 0 || b == last) { cb = b; ct = t; same = b == last; }
                    }
                }
            }
            if (cb < 0) break;
            if (pushes && cb != last) switches++;
            pushes++;
            bx = (bx & ~(1ull << cb)) | (1ull << ct);
            p = cb; last = ct;
        }
        int sc = switches * 200 + switches * 1500 / (pushes ? pushes : 1) + pushes * 50 - R->n * 10;
        if (sc > bestsc) {
            bestsc = sc; bestbx = w_tab[s].boxes; bestrep = w_tab[s].rep;
            best.pushes = pushes; best.switches = switches; best.traps = traps; best.options = options;
        }
    }
    if (bestsc == -1000000) return;
    u64 reg = w_region(R, bestrep, bestbx);
    int nr = 0, pick, p = 0;
    for (u64 m = reg; m; m &= m - 1) nr++;
    pick = w_below(nr);
    for (u64 m = reg; m; m &= m - 1, pick--) if (!pick) { p = w_low(m); break; }
    *c = best;
    c->ok = 1; c->boxes = k; c->score = bestsc;
    c->diff = 394 * c->traps / (c->options ? c->options : 1) - 82 * k;
    w_text(R, bestbx, goals, p, c->map, sizeof c->map);
}

static int w_tier(int diff) { return diff < -223 ? 0 : diff < -172 ? 1 : 2; }
static int w_good(const WCand *c) { return c->ok && c->pushes >= 14 && (c->switches >= 8 || c->switches * 2 >= c->pushes); }
/* the difficulty wanted for level n (0 easy, 1 medium, 2 hard): a sawtooth, starting gently */
static int w_want(unsigned n)
{
    static const char SAW[] = "EMEMHEMHMH";
    if (n < 3) return 0;
    if (n < 6) return n == 4;
    char c = SAW[n % 10];
    return c == 'E' ? 0 : c == 'M' ? 1 : 2;
}

/* A level being grown, an attempt at a time (so it can happen between frames). */
typedef struct { unsigned n, attempt, salt, cur; int found, done; WCand best, any; } WildJob;

static int wild_init(void)
{
    if (w_tab) return 1;
    w_tab = calloc(WILD_TSIZE, sizeof *w_tab);
    w_q = malloc(WILD_LIMIT * sizeof *w_q + 64);
    if (!w_tab || !w_q) { free(w_tab); free(w_q); w_tab = NULL; w_q = NULL; return 0; }
    return 1;
}
static void wild_job_start(WildJob *j, unsigned n) { memset(j, 0, sizeof *j); j->n = n; j->cur = ~0u; wa.live = 0; }
/* work on the level for about `budget` search steps; returns 1 once it's ready in j->best */
static int wild_job_step(WildJob *j, int budget)
{
    if (j->done) return 1;
    if (!wild_init()) return 0;
    while (budget > 0 && !j->done) {
        if (!wa.live || j->cur != j->attempt) {
            j->cur = j->attempt;
            if (!w_begin(j->n + j->salt * 1000003u, j->attempt)) { j->attempt++; budget -= 4; goto next; }
        }
        if (!w_search(budget)) return 0;       /* more next time */
        budget -= 64;
        {   WCand c;
            w_finish(&c);
            j->attempt++;
            if (w_good(&c)) {
                if (w_tier(c.diff) == w_want(j->n)) {
                    if (!j->found || c.score > j->best.score) j->best = c;
                    j->found++;
                } else if (!j->any.ok || c.score > j->any.score) j->any = c;
            }
        }
    next:
        if (j->found >= WILD_WANT || j->attempt >= WILD_TRIES) {
            if (!j->found) j->best = j->any;
            if (!j->best.ok) { j->attempt = 0; j->salt++; continue; }   /* never in practice */
            j->done = 1;
        }
    }
    return j->done;
}
