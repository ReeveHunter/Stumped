/* The shared core on a real 6502 compiler: replays the proven solutions for Microban and Wild Wood
 * in cc65's simulator. Run from the project folder:
 *   python3 tools/pack_levels.py --sets "Microban,Wild Wood" --c build/levels_small.h \
 *       --solutions build/solutions_small.h
 *   cl65 -t sim6502 -O -DCORE_CELLS=700 -DCORE_HIST=256 -o build/core_sim tools/core_sim.c src/core/core.c
 *   sim65 build/core_sim
 */
#include <stdio.h>
#include <string.h>
#include "../src/core/core.h"
#include "../build/levels_small.h"
#include "../build/solutions_small.h"

static const unsigned char *level_at(int set, int lv)
{
    const unsigned char *p = PACKED_SETS[set].data;
    while (lv--) p += core_packed_size(p);
    return p;
}

int main(void)
{
    int i, ok = 0, bad = 0, r;
    const char *m;
    for (i = 0; i < NSOLS; i++) {
        if (!core_load_packed(level_at(SOLS[i].set, SOLS[i].lv))) { bad++; continue; }
        for (m = SOLS[i].sol; *m; m++) {
            int d = (*m | 32) == 'l' ? D_LEFT : (*m | 32) == 'r' ? D_RIGHT : (*m | 32) == 'u' ? D_UP : D_DOWN;
            r = core_move(d);
            if (!r || (r == 2) != (*m < 'a')) break;
        }
        if (!*m && core_solved() && core_moves() == SOLS[i].moves && CL.pushes == SOLS[i].pushes) ok++;
        else { bad++; printf("%s %d failed\n", PACKED_SETS[SOLS[i].set].name, SOLS[i].lv + 1); }
    }
    printf("%d solutions replayed, %d wrong\n", ok, bad);
    return bad != 0;
}
