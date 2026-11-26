/* Checks the shared core (src/core) against the full game, on every built-in level:
 * loading (from text and packed), the dead squares, moves, undo/redo, stuck checks, solved,
 * level codes and progress codes. Run from the project folder:
 *   python3 tools/pack_levels.py --c build/levels_packed.h
 *   gcc -O2 -std=gnu99 -w $(sdl-config --cflags) -DAPP_VERSION='"t"' -o build/core_test \
 *       tools/core_test.c src/core/core.c $(sdl-config --libs) -lm && build/core_test
 */
#define main stumped_main
#include "../src/main.c"
#undef main
#include "../src/core/core.h"
#include "../build/levels_packed.h"

static int fails;
#define CHECK(c, ...) do { if (!(c)) { if (fails++ < 30) { fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } } while (0)

static unsigned rs = 12345;
static unsigned rnd(void) { rs = rs * 1103515245u + 12345u; return rs >> 16; }

static void compare(const char *what, int s, int lv)
{
    if (CL.w != P.w || CL.h != P.h) { CHECK(0, "%s %s %d: size %dx%d vs %dx%d", what, g_sets[s].name, lv + 1, CL.w, CL.h, P.w, P.h); return; }
    for (int y = 0; y < P.h; y++)
        for (int x = 0; x < P.w; x++) {
            uint8_t c = CL.cell[y * CL.w + x];
            int floor = P.cell[y][x] == CL_FLOOR, wall = P.cell[y][x] == CL_WALL && !P.gap[y][x];
            CHECK(!!(c & C_FLOOR) == floor && !!(c & C_WALL) == wall && !!(c & C_GOAL) == P.goal[y][x] &&
                  !!(c & C_BOX) == P.box[y][x] && !!(c & C_IGN) == P.ignored[y][x] && !!(c & C_DEAD) == P.dead[y][x],
                  "%s %s %d: square %d,%d differs (core %02x)", what, g_sets[s].name, lv + 1, x, y, c);
        }
    CHECK(core_x(CL.player) == P.px && core_y(CL.player) == P.py, "%s %s %d: animal", what, g_sets[s].name, lv + 1);
    CHECK(CL.nboxes == P.nboxes && CL.nignored == P.nignored, "%s %s %d: counts", what, g_sets[s].name, lv + 1);
    CHECK(CL.pushes == P.pushes && core_moves() == P.hpos, "%s %s %d: pushes/moves", what, g_sets[s].name, lv + 1);
}

static int g_ps;
static int get_solved(int i) { return g_sets[g_ps].best_moves[i] != 0; }
static uint8_t applied[2048];
static void mark_solved(int i) { applied[i] = 1; }

int main(void)
{
    load_sets();
    int nlev = 0, ncode = 0, nmoves = 0;
    static char hist[1 << 16], code1[CORE_CODE_MAX + 8], code2[CORE_CODE_MAX + 8], m1[4096], m2[4096];
    for (int s = 0; s < g_nsets; s++) {
        if (s == g_fav || s == g_my || s == g_wild || !g_sets[s].n) continue;
        int ps = -1;
        for (int k = 0; k < NUM_PACKED_SETS; k++) if (!strcmp(PACKED_SETS[k].name, g_sets[s].name)) ps = k;
        CHECK(ps >= 0 && PACKED_SETS[ps].n == g_sets[s].n, "%s: not packed", g_sets[s].name);
        /* fingerprints */
        uint32_t h = core_fp_start();
        for (int i = 0; i < g_sets[s].n; i++) h = core_fp_level(h, g_sets[s].maps[i]);
        CHECK(core_fp_end(h) == set_fingerprint(s), "%s: fingerprint", g_sets[s].name);
        CHECK(ps < 0 || PACKED_SETS[ps].fp == set_fingerprint(s), "%s: packed fingerprint", g_sets[s].name);
        const unsigned char *pk = ps >= 0 ? PACKED_SETS[ps].data : NULL;
        for (int lv = 0; lv < g_sets[s].n; lv++, nlev++) {
            const char *map = g_sets[s].maps[lv];
            parse_level(map);
            CHECK(core_load_text(map), "%s %d: core load", g_sets[s].name, lv + 1);
            compare("text", s, lv);
            if (pk) {
                static CoreLevel a;
                a = CL;
                unsigned sz = core_packed_size(pk);
                core_load_packed(pk);
                pk += sz;
                CHECK(a.w == CL.w && a.h == CL.h && !memcmp(a.cell, CL.cell, (size_t)a.w * a.h) && a.player == CL.player,
                      "%s %d: packed differs", g_sets[s].name, lv + 1);
            }
            /* a random walk with undos and redos, done by both */
            for (int k = 0; k < 400; k++, nmoves++) {
                int r = rnd() % 10, a, b;
                if (r < 7) {
                    int d = rnd() % 4;
                    a = do_move(d, 1); b = core_move(d);
                    CHECK(a == b, "%s %d: move %d gave %d vs %d", g_sets[s].name, lv + 1, k, a, b);
                    if (a == 2) {
                        int bx = P.px + DX[d], by = P.py + DY[d];
                        CHECK(acorn_stuck(bx, by) == core_stuck((c_u16)(by * CL.w + bx)), "%s %d: stuck", g_sets[s].name, lv + 1);
                        CHECK(solved() == core_solved(), "%s %d: solved", g_sets[s].name, lv + 1);
                    }
                } else if (r < 9) { a = undo_move(); b = core_undo(); CHECK(a == b, "%s %d: undo", g_sets[s].name, lv + 1); }
                else { a = redo_move(); b = core_redo(); CHECK(a == b, "%s %d: redo", g_sets[s].name, lv + 1); }
            }
            compare("walk", s, lv);
            core_history(hist, sizeof hist);
            CHECK((int)strlen(hist) == P.hpos && !strncmp(hist, P.hist, P.hpos), "%s %d: history", g_sets[s].name, lv + 1);
            core_restart();
            parse_level(map);
            compare("restart", s, lv);
            /* level codes */
            int a = code_from_map(map, code1), b = core_code_from_map(map, code2);
            CHECK(a == b && (!a || !strcmp(code1, code2)), "%s %d: code", g_sets[s].name, lv + 1);
            if (a) {
                ncode++;
                code_to_map(code1, m1, sizeof m1);
                core_code_to_map(code1, m2, sizeof m2);
                CHECK(!strcmp(m1, m2), "%s %d: code to map", g_sets[s].name, lv + 1);
                CHECK(core_code_kind(code1) == 1, "kind");
            }
        }
        /* progress codes: a few random patterns */
        for (int t = 0; t < 6; t++) {
            int dens = t * 20;
            for (int i = 0; i < g_sets[s].n; i++) g_sets[s].best_moves[i] = (int)(rnd() % 100) < dens ? 5 : 0;
            if (t == 5) for (int i = 0; i < g_sets[s].n; i++) g_sets[s].best_moves[i] = i < 20 ? 5 : 0;
            g_ps = s;
            int a = progress_code(s, code1), b = core_progress_code(set_fingerprint(s), g_sets[s].n, get_solved, code2);
            CHECK(a == b && (!a || !strcmp(code1, code2)), "%s: progress code %d\n%s\n%s", g_sets[s].name, t, code1, code2);
            memset(applied, 0, sizeof applied);
            CHECK(core_progress_apply(code1, set_fingerprint(s), g_sets[s].n, mark_solved) == 1, "%s: apply", g_sets[s].name);
            for (int i = 0; i < g_sets[s].n; i++) CHECK(applied[i] == (g_sets[s].best_moves[i] != 0), "%s: applied %d", g_sets[s].name, i);
            CHECK(core_progress_apply(code1, set_fingerprint(s) ^ 1, g_sets[s].n, mark_solved) == -1, "other set");
            CHECK(core_code_kind(code1) == 2, "kind 2");
            code1[3] = code1[3] == '7' ? '8' : '7';
            CHECK(core_progress_apply(code1, set_fingerprint(s), g_sets[s].n, mark_solved) == 0, "bad code accepted");
            for (int i = 0; i < g_sets[s].n; i++) g_sets[s].best_moves[i] = 0;
        }
    }
    /* undo history longer than the core keeps */
    parse_level(g_sets[0].maps[0]); core_load_text(g_sets[0].maps[0]);
    for (int k = 0; k < CORE_HIST * 3; k++) { int d = k & 1; do_move(d, 1); core_move(d); }
    CHECK(core_moves() == P.hpos, "long history count");
    for (int k = 0; k < CORE_HIST + 10; k++) core_undo();
    CHECK(core_moves() == P.hpos - CORE_HIST && CL.hpos == 0, "undo stops at the oldest kept move (%d)", core_moves());
    printf("%d levels, %d moves, %d codes: %s (%d problems)\n", nlev, nmoves, ncode, fails ? "FAIL" : "all match", fails);
    return fails != 0;
}
