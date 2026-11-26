/* Stumped's shared core; see core.h. Kept to C89 so cc65 (NES, C64), GBDK (Game Boy) and llvm-mos
 * all take it. Behaviour matches src/main.c and src/maker.c exactly; tools/core_test.c checks that
 * on every built-in level. */
#include <string.h>
#include "core.h"

CoreLevel CL;

static const signed char DXS[4] = { -1, 1, 0, 0 }, DYS[4] = { 0, 0, -1, 1 };
static c_u16 q[CORE_CELLS];              /* scratch for the searches while loading */

/* the square next to sq in direction d, or 0xFFFF off the edge */
static c_u16 step(c_u16 sq, int d)
{
    int x = sq % CL.w + DXS[d], y = sq / CL.w + DYS[d];
    if (x < 0 || y < 0 || x >= CL.w || y >= CL.h) return 0xFFFF;
    return (c_u16)(y * CL.w + x);
}
#define OUT(c) (!((c) & (C_WALL | C_FLOOR | C_MARK)))

/* after the squares are in: everything the full game works out when it reads a level */
static int finish_load(void)
{
    c_u16 n = (c_u16)(CL.w * CL.h), i, sq, t;
    int d, sp, open;
    c_u8 *c = CL.cell;
    if (CL.player == 0xFFFF) return 0;
    /* flood fill from the animal: what it can reach is floor */
    sp = 0;
    q[sp++] = CL.player;
    c[CL.player] |= C_FLOOR;
    while (sp) {
        sq = q[--sp];
        for (d = 0; d < 4; d++) {
            t = step(sq, d);
            if (t == 0xFFFF || !OUT(c[t])) continue;
            c[t] |= C_FLOOR;
            q[sp++] = t;
        }
    }
    /* acorns off their spots it can't reach don't count */
    CL.nignored = 0;
    for (i = 0; i < n; i++)
        if ((c[i] & (C_BOX | C_GOAL)) == C_BOX && OUT(c[i])) { c[i] |= C_IGN; CL.nignored++; }
    /* unreachable acorns and spots: a pocket closed off by hedges becomes grass; out in the open they
       stay on the forest floor (C_MARK on the open area while this runs) */
    for (i = 0; i < n; i++) {
        if (!(c[i] & (C_BOX | C_GOAL)) || !OUT(c[i])) continue;
        open = 0; sp = 0;
        q[sp++] = i;
        c[i] |= C_FLOOR | C_MARK;
        while (sp) {
            int x, y;
            sq = q[--sp];
            x = sq % CL.w; y = sq / CL.w;
            if (x == 0 || y == 0 || x == CL.w - 1 || y == CL.h - 1) open = 1;
            for (d = 0; d < 4; d++) {
                t = step(sq, d);
                if (t == 0xFFFF || !OUT(c[t])) continue;
                c[t] |= C_FLOOR | C_MARK;
                q[sp++] = t;
            }
        }
        /* this pocket: closed -> floor (keep), open -> back to forest but marked as searched */
        for (t = 0; t < n; t++)
            if ((c[t] & (C_FLOOR | C_MARK)) == (C_FLOOR | C_MARK) && !(c[t] & C_WALL)) {
                if (open) c[t] &= (c_u8)~C_FLOOR; else c[t] &= (c_u8)~C_MARK;
            }
    }
    for (i = 0; i < n; i++) c[i] &= (c_u8)~C_MARK;
    CL.nboxes = 0;
    for (i = 0; i < n; i++) if ((c[i] & C_BOX) && !(c[i] & C_IGN)) CL.nboxes++;
    /* dead squares: pull an acorn backwards from every spot; floor it can't reach is dead */
    {
        c_u16 qh = 0, qt = 0;
        for (i = 0; i < n; i++)
            if ((c[i] & (C_GOAL | C_FLOOR)) == (C_GOAL | C_FLOOR)) { c[i] |= C_MARK; q[qt++] = i; }
        while (qh < qt) {
            sq = q[qh++];
            for (d = 0; d < 4; d++) {
                c_u16 a = step(sq, d), b;
                if (a == 0xFFFF) continue;
                b = step(a, d);
                if (b == 0xFFFF) continue;
                if (!(c[a] & C_FLOOR) || (c[a] & C_WALL) || !(c[b] & C_FLOOR) || (c[b] & C_WALL) || (c[a] & C_MARK)) continue;
                c[a] |= C_MARK;
                q[qt++] = a;
            }
        }
        for (i = 0; i < n; i++) {
            if ((c[i] & C_FLOOR) && !(c[i] & C_WALL) && !(c[i] & C_MARK)) c[i] |= C_DEAD;
            c[i] &= (c_u8)~C_MARK;
            if (c[i] & C_BOX) c[i] |= C_SBOX;
        }
    }
    CL.start = CL.player;
    CL.pushes = 0; CL.dropped = 0;
    CL.hbase = CL.hlen = CL.hpos = 0;
    return 1;
}

static void put_square(c_u16 sq, char ch)
{
    c_u8 *c = &CL.cell[sq];
    if (ch == '#') *c |= C_WALL;
    if (ch == '.' || ch == '*' || ch == '+') *c |= C_GOAL;
    if (ch == '$' || ch == '*') *c |= C_BOX;
    if (ch == '@' || ch == '+') CL.player = sq;
}

int core_load_text(const char *map)
{
    const char *p, *e;
    int minx = CORE_MAXW, w = 0, h = 0, x, l;
    /* the size: the leftmost thing on any row is column 0 */
    for (p = map; *p && h < CORE_MAXH; h++) {
        for (e = p; *e && *e != '\n'; e++) ;
        l = (int)(e - p); if (l > CORE_MAXW) l = CORE_MAXW;
        for (x = 0; x < l; x++) if (p[x] != ' ') { if (x < minx) minx = x; break; }
        if (!*e) { h++; break; }
        p = e + 1;
    }
    if (minx == CORE_MAXW) minx = 0;
    for (p = map, l = 0; l < h; l++) {
        int ll;
        for (e = p; *e && *e != '\n'; e++) ;
        ll = (int)(e - p); if (ll > CORE_MAXW) ll = CORE_MAXW;
        if (ll - minx > w) w = ll - minx;
        if (!*e) break;
        p = e + 1;
    }
    if (w < 1 || h < 1 || (long)w * h > CORE_CELLS) return 0;
    CL.w = (c_u8)w; CL.h = (c_u8)h;
    memset(CL.cell, 0, (size_t)w * h);
    CL.player = 0xFFFF;
    for (p = map, l = 0; l < h; l++) {
        int ll;
        for (e = p; *e && *e != '\n'; e++) ;
        ll = (int)(e - p); if (ll > CORE_MAXW) ll = CORE_MAXW;
        for (x = minx; x < ll; x++) put_square((c_u16)(l * w + x - minx), p[x]);
        if (!*e) break;
        p = e + 1;
    }
    return finish_load();
}

/* ---- bits, most significant first ---- */
static const c_u8 *rd_src; static c_u16 rd_pos;
static int rd_bit(void) { int b = (rd_src[rd_pos >> 3] >> (7 - (rd_pos & 7))) & 1; rd_pos++; return b; }
static int rd_bits(int n) { int v = 0; while (n--) v = v * 2 + rd_bit(); return v; }

/* Packed levels (tools/pack_levels.py): 6 bits width - 1, 6 bits height - 1, then the squares like a
   level code (a space 0 and a hedge 10, each with 3 bits of run length - 1; an acorn 110, a spot 1110,
   an acorn on a spot 11110, the animal 111110, the animal on a spot 111111), padded to a whole byte. */
static char rd_square(int *run)
{
    *run = 1;
    if (!rd_bit()) { *run = rd_bits(3) + 1; return ' '; }
    if (!rd_bit()) { *run = rd_bits(3) + 1; return '#'; }
    if (!rd_bit()) return '$';
    if (!rd_bit()) return '.';
    if (!rd_bit()) return '*';
    return rd_bit() ? '+' : '@';
}
int core_load_packed(const c_u8 *src)
{
    c_u16 i = 0, n;
    int run, k;
    rd_src = src; rd_pos = 0;
    CL.w = (c_u8)(rd_bits(6) + 1); CL.h = (c_u8)(rd_bits(6) + 1);
    n = (c_u16)(CL.w * CL.h);
    if (n > CORE_CELLS) return 0;
    memset(CL.cell, 0, n);
    CL.player = 0xFFFF;
    while (i < n) {
        char ch = rd_square(&run);
        for (k = 0; k < run && i < n; k++) put_square(i++, ch);
    }
    return finish_load();
}
unsigned core_packed_size(const c_u8 *src)
{
    c_u16 i = 0, n;
    int run, w, h;
    rd_src = src; rd_pos = 0;
    w = rd_bits(6) + 1; h = rd_bits(6) + 1;
    n = (c_u16)(w * h);
    while (i < n) { rd_square(&run); i = (c_u16)(i + run); }
    return (rd_pos + 7) >> 3;
}

void core_restart(void)
{
    c_u16 i, n = (c_u16)(CL.w * CL.h);
    for (i = 0; i < n; i++) {
        if (CL.cell[i] & C_SBOX) CL.cell[i] |= C_BOX; else CL.cell[i] &= (c_u8)~C_BOX;
    }
    CL.player = CL.start;
    CL.pushes = 0; CL.dropped = 0;
    CL.hbase = CL.hlen = CL.hpos = 0;
}

/* ---- moves ---- */
#define HIST(i) CL.hist[(CL.hbase + (i)) & (CORE_HIST - 1)]
static int open_sq(c_u16 t) { return t != 0xFFFF && (CL.cell[t] & (C_FLOOR | C_WALL)) == C_FLOOR; }

static int do_move(int d, int record)
{
    c_u16 t = step(CL.player, d), b;
    int push = 0;
    if (!open_sq(t)) return 0;
    if (CL.cell[t] & C_BOX) {
        b = step(t, d);
        if (!open_sq(b) || (CL.cell[b] & C_BOX)) return 0;
        CL.cell[t] &= (c_u8)~C_BOX;
        CL.cell[b] |= C_BOX;
        push = 1;
        CL.pushes++;
    }
    CL.player = t;
    if (record) {
        c_u8 m = (c_u8)(d | (push ? 4 : 0));
        if (CL.hpos < CL.hlen && HIST(CL.hpos) == m) CL.hpos++;     /* same as the redo path: keep it */
        else {
            if (CL.hpos == CORE_HIST) { CL.hbase = (c_u16)((CL.hbase + 1) & (CORE_HIST - 1)); CL.hpos--; CL.dropped++; }
            HIST(CL.hpos) = m;
            CL.hpos++; CL.hlen = CL.hpos;
        }
    }
    return push ? 2 : 1;
}
int core_move(int dir) { return do_move(dir, 1); }

int core_undo(void)
{
    c_u8 m;
    int d;
    if (!CL.hpos) return 0;
    m = HIST(--CL.hpos);
    d = m & 3;
    if (m & 4) {
        c_u16 b = step(CL.player, d);
        CL.cell[b] &= (c_u8)~C_BOX;
        CL.cell[CL.player] |= C_BOX;
        CL.pushes--;
    }
    CL.player = step(CL.player, d ^ 1);
    return m & 4 ? 2 : 1;
}

int core_redo(void)
{
    int r;
    if (CL.hpos >= CL.hlen) return 0;
    r = do_move(HIST(CL.hpos) & 3, 0);
    if (r) CL.hpos++;
    return r;
}

int core_solved(void)
{
    c_u16 i, n = (c_u16)(CL.w * CL.h);
    for (i = 0; i < n; i++)
        if ((CL.cell[i] & (C_BOX | C_GOAL | C_IGN)) == C_BOX) return 0;
    return 1;
}

int core_stuck(c_u16 sq)
{
    int x = sq % CL.w, y = sq / CL.w, ox, oy, i, j;
    if (!(CL.cell[sq] & C_GOAL) && (CL.cell[sq] & C_DEAD)) return 1;
    for (oy = -1; oy <= 0; oy++)
        for (ox = -1; ox <= 0; ox++) {
            int solid = 1, loose = 0;
            for (j = 0; j < 2; j++)
                for (i = 0; i < 2; i++) {
                    int cx = x + ox + i, cy = y + oy + j, wall;
                    c_u8 c = 0;
                    if (cx < 0 || cy < 0 || cx >= CL.w || cy >= CL.h) wall = 1;
                    else { c = CL.cell[cy * CL.w + cx]; wall = (c & (C_FLOOR | C_WALL)) != C_FLOOR; }
                    if (!wall && !(c & C_BOX)) solid = 0;
                    if (!wall && (c & C_BOX) && !(c & C_GOAL)) loose = 1;
                }
            if (solid && loose) return 1;
        }
    return 0;
}

int core_history(char *out, int cap)
{
    static const char DCH[4] = { 'l', 'r', 'u', 'd' };
    int i, n = 0;
    for (i = 0; i < CL.hpos && n < cap - 1; i++) {
        c_u8 m = HIST(i);
        out[n++] = (char)(DCH[m & 3] - ((m & 4) ? 32 : 0));
    }
    out[n] = 0;
    return n;
}

/* ---- codes: letters of 5 bits, two letters of checksum ---- */
static const char B32[] = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
#define ED_W 20
#define ED_H 16

static int b32_val(int c)
{
    const char *p;
    if (c >= 'a' && c <= 'z') c -= 32;
    if (c == 'O') c = '0';
    if (c == 'I' || c == 'L') c = '1';
    for (p = B32; *p; p++) if (*p == c) return (int)(p - B32);
    return -1;
}

/* writing: bits gather into letters */
static char *wr_out; static int wr_n, wr_acc, wr_k, wr_sum;
static void wr_start(char *out) { wr_out = out; wr_n = 0; wr_acc = 0; wr_k = 0; wr_sum = 0; }
static void wr_bits(c_u32 v, int n)
{
    while (n--) {
        wr_acc = wr_acc * 2 + (int)((v >> n) & 1);
        if (++wr_k == 5) {
            if (wr_n < CORE_CODE_MAX - 3) {
                wr_out[wr_n++] = B32[wr_acc];
                wr_sum = (int)(((long)wr_sum * 33 + wr_acc + 1) % 1021);
            } else wr_n = CORE_CODE_MAX;            /* too long */
            wr_acc = 0; wr_k = 0;
        }
    }
}
static int wr_end(void)
{
    if (wr_k) wr_bits(0, 5 - wr_k);
    if (wr_n >= CORE_CODE_MAX - 2) return 0;
    wr_out[wr_n++] = B32[wr_sum >> 5];
    wr_out[wr_n++] = B32[wr_sum & 31];
    wr_out[wr_n] = 0;
    return 1;
}

/* reading: letters (spaces, dashes, case don't matter), checked */
static const char *cr_code; static int cr_ns, cr_pos, cr_nbits;
static const char *cr_p; static int cr_pi;    /* reads go forward, so keep a cursor */
static int cr_open(const char *code)
{
    const char *p;
    int ns = 0, k = 0, s = 0, v, last1 = 0, last2 = 0;
    for (p = code; *p; p++) {
        if (*p == ' ' || *p == '-' || *p == '\n') continue;
        v = b32_val((unsigned char)*p);
        if (v < 0 || ns >= CORE_CODE_MAX) return 0;
        last2 = last1; last1 = v; ns++;
    }
    if (ns < 3) return 0;
    for (p = code; *p && k < ns - 2; p++) {     /* the checksum covers all but the last two letters */
        if (*p == ' ' || *p == '-' || *p == '\n') continue;
        s = (int)(((long)s * 33 + b32_val((unsigned char)*p) + 1) % 1021);
        k++;
    }
    if (s != last2 * 32 + last1) return 0;
    cr_code = code; cr_ns = ns; cr_pos = 0; cr_nbits = (ns - 2) * 5; cr_p = 0;
    return 1;
}
static int cr_sym(int i)
{
    if (!cr_p || i <= cr_pi) { cr_p = cr_code; cr_pi = -1; }
    for (; *cr_p; cr_p++) {
        if (*cr_p == ' ' || *cr_p == '-' || *cr_p == '\n') continue;
        if (++cr_pi == i) return b32_val((unsigned char)*cr_p++);
    }
    return 0;
}
static int cr_cur_i = -1, cr_cur_v;
static int cr_bit(void)         /* -1 past the end */
{
    int i, b;
    if (cr_pos >= cr_nbits) { cr_pos++; return -1; }
    i = cr_pos / 5;
    if (i != cr_cur_i) { cr_cur_i = i; cr_cur_v = cr_sym(i); }
    b = (cr_cur_v >> (4 - cr_pos % 5)) & 1;
    cr_pos++;
    return b;
}
static long cr_bits(int n)
{
    long v = 0;
    int b;
    while (n--) { b = cr_bit(); if (b < 0) return -1; v = v * 2 + b; }
    return v;
}

int core_code_kind(const char *code)
{
    if (!cr_open(code)) return 0;
    cr_cur_i = -1;
    return (int)cr_bits(5);
}

/* the map's rows, as the level maker reads them (trailing spaces dropped, at most 20 x 16) */
static const char *g_row[ED_H]; static int g_len[ED_H], g_w, g_h;
static int grid_rows(const char *map)
{
    const char *p = map, *e;
    int h = 0, n = 0, l;
    g_w = 0;
    while (*p) {
        for (e = p; *e && *e != '\n'; e++) ;
        l = (int)(e - p);
        while (l > 0 && (p[l - 1] == ' ' || p[l - 1] == '\r')) l--;
        if (h >= ED_H || l > ED_W) {
            if (l == 0) { if (!*e) break; p = e + 1; continue; }
            return 0;
        }
        g_row[h] = p; g_len[h] = l;
        if (l > g_w) g_w = l;
        h++;
        if (l) n = h;
        if (!*e) break;
        p = e + 1;
    }
    g_h = n;
    return g_h && g_w;
}
static char grid_at(int i)
{
    int y = i / g_w, x = i % g_w;
    char c;
    if (x >= g_len[y]) return ' ';
    c = g_row[y][x];
    if (c == '-' || c == '_') c = ' ';
    if (c != '#' && c != '$' && c != '.' && c != '*' && c != '@' && c != '+') c = ' ';
    return c;
}

int core_code_from_map(const char *map, char *out)
{
    int i, total, r;
    char c;
    if (!grid_rows(map)) return 0;
    wr_start(out);
    wr_bits(1, 5); wr_bits((c_u32)(g_w - 1), 5); wr_bits((c_u32)(g_h - 1), 4);
    total = g_w * g_h;
    for (i = 0; i < total;) {
        c = grid_at(i);
        if (c == ' ' || c == '#') {
            r = 1;
            while (i + r < total && r < 8 && grid_at(i + r) == c) r++;
            if (c == ' ') wr_bits(0, 1); else wr_bits(2, 2);
            wr_bits((c_u32)(r - 1), 3);
            i += r;
            continue;
        }
        switch (c) {
        case '$': wr_bits(6, 3); break;
        case '.': wr_bits(14, 4); break;
        case '*': wr_bits(30, 5); break;
        case '@': wr_bits(62, 6); break;
        default:  wr_bits(63, 6); break;
        }
        i++;
    }
    return wr_end();
}

int core_code_to_map(const char *code, char *map, int cap)
{
    static char g[ED_H][ED_W];
    int w, h, i, k, r, x, y, x0, y0, x1, y1, n = 0, e;
    long b;
    char c;
    if (!cr_open(code)) return 0;
    cr_cur_i = -1;
    if (cr_bits(5) != 1) return 0;
    w = (int)cr_bits(5) + 1; h = (int)cr_bits(4) + 1;
    if (w <= 0 || h <= 0 || w > ED_W || h > ED_H) return 0;
    memset(g, ' ', sizeof g);
    for (i = 0; i < w * h;) {
        if ((b = cr_bits(1)) < 0) return 0;
        if (!b) c = ' ';
        else if ((b = cr_bits(1)) < 0) return 0;
        else if (!b) c = '#';
        else if ((b = cr_bits(1)) < 0) return 0;
        else if (!b) c = '$';
        else if ((b = cr_bits(1)) < 0) return 0;
        else if (!b) c = '.';
        else if ((b = cr_bits(1)) < 0) return 0;
        else if (!b) c = '*';
        else if ((b = cr_bits(1)) < 0) return 0;
        else c = b ? '+' : '@';
        r = 1;
        if (c == ' ' || c == '#') { b = cr_bits(3); if (b < 0) return 0; r = (int)b + 1; }
        for (k = 0; k < r && i < w * h; k++, i++) g[i / w][i % w] = c;
    }
    /* cropped to what's there */
    x0 = w; y0 = h; x1 = -1; y1 = -1;
    for (y = 0; y < h; y++)
        for (x = 0; x < w; x++)
            if (g[y][x] != ' ') { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    map[0] = 0;
    if (x1 < 0) return 0;
    for (y = y0; y <= y1; y++) {
        e = x1;
        while (e >= x0 && g[y][e] == ' ') e--;
        for (x = x0; x <= e && n < cap - 2; x++) map[n++] = g[y][x];
        if (n < cap - 1) map[n++] = '\n';
    }
    map[n] = 0;
    return map[0] != 0;
}

/* ---- progress codes (version 2) ---- */
c_u32 core_fp_start(void) { return 2166136261UL; }
c_u32 core_fp_level(c_u32 h, const char *map)
{
    for (; *map; map++) { h ^= (c_u8)*map; h = (h * 16777619UL) & 0xFFFFFFFFUL; }
    h ^= 0xff; h = (h * 16777619UL) & 0xFFFFFFFFUL;
    return h;
}
c_u32 core_fp_end(c_u32 h) { return (h ^ (h >> 20)) & 0xFFFFFUL; }

int core_progress_code(c_u32 fp, int n, CoreGetSolved get, char *out)
{
    int i, r, want, v, len, nr = 0, runs;
    if (n <= 0 || n >= 2048) return 0;
    /* how long the runs version would be */
    for (i = 0, want = 0; i < n; want = !want) {
        r = 0;
        while (i + r < n && (get(i + r) != 0) == want) r++;
        v = r + 1; len = 0;
        while ((v >> len) > 1) len++;
        nr += 2 * len + 1;
        i += r;
    }
    runs = nr < n;
    wr_start(out);
    wr_bits(2, 5); wr_bits(fp, 20); wr_bits((c_u32)n, 11); wr_bits((c_u32)runs, 1);
    if (runs) {
        for (i = 0, want = 0; i < n; want = !want) {
            r = 0;
            while (i + r < n && (get(i + r) != 0) == want) r++;
            v = r + 1; len = 0;
            while ((v >> len) > 1) len++;
            wr_bits(0, len); wr_bits((c_u32)v, len + 1);
            i += r;
        }
    } else
        for (i = 0; i < n; i++) wr_bits(get(i) != 0, 1);
    if (wr_n >= CORE_CODE_MAX - 2) return 0;
    return wr_end();
}

/* reads the code twice: once to check it all, then to apply it */
static int progress_walk(c_u32 fp, int n, CoreSetSolved set)
{
    long cfp, cn, runs, b;
    int i, j, want, len, r;
    long v;
    cr_cur_i = -1; cr_pos = 5;
    cfp = cr_bits(20); cn = cr_bits(11); runs = cr_bits(1);
    if (runs < 0 || cn <= 0) return 0;
    if ((c_u32)cfp != fp || cn != n) return -1;
    if (!runs) {
        for (i = 0; i < n; i++) { b = cr_bits(1); if (b < 0) return 0; if (b && set) set(i); }
    } else {
        i = 0; want = 0;
        while (i < n) {
            len = 0;
            for (;;) { b = cr_bits(1); if (b < 0 || len > 12) return 0; if (b) break; len++; }
            v = 1;
            for (j = 0; j < len; j++) { b = cr_bits(1); if (b < 0) return 0; v = v * 2 + b; }
            r = (int)(v - 1);
            if (r > n - i) return 0;
            for (j = 0; j < r; j++, i++) if (want && set) set(i);
            want = !want;
        }
    }
    return 1;
}
int core_progress_apply(const char *code, c_u32 fp, int n, CoreSetSolved set)
{
    int r;
    if (core_code_kind(code) != 2) return 0;
    r = progress_walk(fp, n, 0);
    if (r != 1) return r;
    return progress_walk(fp, n, set);
}
