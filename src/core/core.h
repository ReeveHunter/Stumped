/* Stumped's shared core: the rules of the game, for the small machines (Game Boy, NES, C64) as well
 * as for testing against the full game (src/main.c). Plain C89, no malloc, no floats, nothing about
 * screens or sound: each version draws, plays and reads buttons around it.
 *
 *   levels   load a level from text or from the packed form in ROM (tools/pack_levels.py)
 *   moves    walking, pushing, undo and redo, with a history of the last CORE_HIST moves
 *   checks   solved, stuck acorns, the dead squares
 *   codes    level codes and progress codes, the same letters as the full game, so codes made
 *            in the browser or on the Miyoo work on every version and the other way round
 *
 * Sizes are set per machine before including this file (defaults suit a computer):
 *   CORE_CELLS  squares a level may have (width x height); the largest built-in level is 49 x 44
 *   CORE_HIST   moves of history kept for undo (a power of two)
 * RAM used is about 3 x CORE_CELLS + CORE_HIST bytes.
 */
#ifndef STUMPED_CORE_H
#define STUMPED_CORE_H

#ifndef CORE_CELLS
#define CORE_CELLS 2200
#endif
#ifndef CORE_HIST
#define CORE_HIST 4096
#endif
#define CORE_MAXW 64
#define CORE_MAXH 64

typedef unsigned char  c_u8;
typedef unsigned short c_u16;
typedef unsigned long  c_u32;

/* a square's bits */
#define C_WALL   0x01   /* hedge */
#define C_FLOOR  0x02   /* inside the level (grass) */
#define C_GOAL   0x04   /* a spot */
#define C_BOX    0x08   /* an acorn */
#define C_DEAD   0x10   /* floor an acorn can never get from to a spot */
#define C_IGN    0x20   /* an acorn off its spot the animal can never reach: it doesn't count */
#define C_SBOX   0x40   /* an acorn here at the start (for restart) */
#define C_MARK   0x80   /* used while loading */

/* directions, in the full game's order: left, right, up, down */
enum { D_LEFT, D_RIGHT, D_UP, D_DOWN };

typedef struct {
    c_u8 w, h;
    c_u8 cell[CORE_CELLS];          /* row by row, w squares to a row */
    c_u16 player, start;            /* square numbers (y * w + x) */
    c_u16 nboxes;                   /* acorns in play */
    c_u16 nignored;                 /* acorns that don't count */
    c_u16 pushes;
    c_u16 dropped;                  /* moves too old to undo (history is a ring) */
    c_u16 hbase, hlen, hpos;        /* history: hpos moves made, hlen - hpos can be redone */
    c_u8 hist[CORE_HIST];           /* each move: direction (bits 0-1), 4 = push */
} CoreLevel;

extern CoreLevel CL;

/* loading; 0 = no animal in it, or too big */
int core_load_text(const char *map);
int core_load_packed(const c_u8 *src);          /* returns 1; see core_packed_size */
unsigned core_packed_size(const c_u8 *src);     /* bytes the packed level at src takes */
void core_restart(void);

/* playing: 0 = blocked, 1 = a step, 2 = a push */
int core_move(int dir);
int core_undo(void);
int core_redo(void);
int core_solved(void);
int core_stuck(c_u16 sq);                       /* the acorn on sq can never be moved home */
#define core_moves() (CL.dropped + CL.hpos)
#define core_x(sq) ((sq) % CL.w)
#define core_y(sq) ((sq) / CL.w)
/* the history as the full game writes it ("lrud" steps, "LRUD" pushes); returns its length */
int core_history(char *out, int cap);

/* level codes: map text <-> code; out needs CORE_CODE_MAX bytes, map 20 x 17 + 1 */
#define CORE_CODE_MAX 520
int core_code_from_map(const char *map, char *out);
int core_code_to_map(const char *code, char *map, int cap);

/* progress codes. A set is known by its fingerprint (from its levels' text; tools/pack_levels.py
   works it out at build time) and its number of levels. */
c_u32 core_fp_start(void);
c_u32 core_fp_level(c_u32 h, const char *map);  /* add one level's text */
c_u32 core_fp_end(c_u32 h);
typedef int (*CoreGetSolved)(int level);
typedef void (*CoreSetSolved)(int level);
int core_progress_code(c_u32 fp, int n, CoreGetSolved get, char *out);
/* 1 = applied (calls set() for each solved level), 0 = not a progress code, -1 = for another set */
int core_progress_apply(const char *code, c_u32 fp, int n, CoreSetSolved set);
/* the code's kind: 1 level code, 2 progress code, 0 not a code */
int core_code_kind(const char *code);

#endif
