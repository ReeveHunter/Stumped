#!/usr/bin/env python3
"""Builds the data for the Atari 2600 version (atari2600/): the packed levels, split into the
cartridge's 2 KB banks with an index, the animals as 8 x 12 sprites, and the line colours.
  python3 tools/atari_build.py    -> atari2600/levels.inc, atari2600/sprites.inc
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pack_levels as P

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "atari2600")
SETS = ["Microban", "Wild Wood"]
MAXW, MAXH = 20, 15
LEVEL_BANKS = 6           # banks 0-5 hold levels (bank 0 starts with the index)

# The four main animals, facing right (the game mirrors them for left). 'X' = drawn.
ANIMALS = {
 "Owl": ["""
X......X
XX....XX
XXXXXXXX
X..XX..X
X..XX..X
XXXXXXXX
XXX..XXX
.XXXXXX.
.XXXXXX.
.XXXXXX.
..X..X..
..X..X..""", """
........
X......X
XX....XX
XXXXXXXX
X..XX..X
X..XX..X
XXXXXXXX
XXX..XXX
.XXXXXX.
.XXXXXX.
.X....X.
.X....X.""" ],
 "Frog": ["""
........
........
.XX..XX.
X..XX..X
XXXXXXXX
XXXXXXXX
XXXXXX..
XXXXXXXX
.XXXXXX.
.XXXXXX.
XX....XX
XX....XX""", """
........
.XX..XX.
X..XX..X
XXXXXXXX
XXXXXXXX
XXXXXX..
XXXXXXXX
.XXXXXX.
.XXXXXX.
.X....X.
X......X
X......X""" ],
 "Fox": ["""
.....X.X
.....XXX
.....X.X
....XXXX
X...XXX.
XX.XXXX.
XXXXXXX.
XXXXXX..
.XXXXX..
..XXXX..
..X..X..
..X..X..""", """
........
.....X.X
.....XXX
.....X.X
X...XXXX
XX.XXXX.
XXXXXXX.
XXXXXX..
.XXXXX..
..XXXX..
.X....X.
.X....X.""" ],
 "Raccoon": ["""
....X.X.
....XXX.
...X.X.X
...XXXXX
X..XXXX.
.X.XXXX.
X.XXXXX.
.XXXXXX.
X.XXXXX.
..XXXX..
..X..X..
..X..X..""", """
........
....X.X.
....XXX.
...X.X.X
X..XXXXX
.X.XXXX.
X.XXXXX.
.XXXXXX.
X.XXXXX.
..XXXX..
.X....X.
.X....X.""" ],
}
ORDER = ["Owl", "Frog", "Fox", "Raccoon"]


def sprite_bytes(art):
    rows = art.strip("\n").split("\n")
    assert len(rows) == 12 and all(len(r) == 8 for r in rows), art
    return [int(r.replace("X", "1").replace(".", "0"), 2) for r in rows]


DIGITS = ["111101101101111", "010110010010111", "111001111100111", "111001111001111", "101101111001001",
          "111100111001111", "111100111101111", "111001001001001", "111101111101111", "111101111001111",
          "000000000000000"]   # 10: blank


# the title screen: the logo (7 rows) and the two sets (5 rows each), as playfield blocks
BIG = {  # 7 rows, any width
 "S": ["XXXX","X...","X...","XXXX","...X","...X","XXXX"],
 "T": ["XXX",".X.",".X.",".X.",".X.",".X.",".X."],
 "U": ["X..X","X..X","X..X","X..X","X..X","X..X","XXXX"],
 "M": ["X...X","XX.XX","X.X.X","X...X","X...X","X...X","X...X"],
 "P": ["XXXX","X..X","X..X","XXXX","X...","X...","X..."],
 "E": ["XXXX","X...","X...","XXX.","X...","X...","XXXX"],
 "D": ["XXX.","X..X","X..X","X..X","X..X","X..X","XXX."],
}
SMALL = {  # 5 rows
 "M": ["X...X","XX.XX","X.X.X","X...X","X...X"], "I": ["X","X","X","X","X"],
 "C": ["XXX","X..","X..","X..","XXX"], "R": ["XX.","X.X","XX.","X.X","X.X"],
 "O": ["XXX","X.X","X.X","X.X","XXX"], "B": ["XX.","X.X","XX.","X.X","XX."],
 "A": [".X.","X.X","XXX","X.X","X.X"], "N": ["X..X","XX.X","X.XX","X..X","X..X"],
 "W": ["X...X","X...X","X.X.X","XX.XX","X...X"], "L": ["X..","X..","X..","X..","XXX"],
 "D": ["XX.","X.X","X.X","X.X","XX."], " ": ["",""," "," "," "],
}


def text_rows(word, font, h):
    rows = [""] * h
    for i, ch in enumerate(word):
        g = font[ch]
        w = max(len(r) for r in g)
        for y in range(h):
            rows[y] += (g[y] if y < len(g) else "").ljust(w, ".") + ("." if i < len(word) - 1 else "")
    w = max(map(len, rows))
    assert w <= 40, (word, w)
    left = (40 - w) // 2
    return [("." * left + r).ljust(40, ".") for r in rows]


def pf_bytes(row):
    """40 blocks -> PF0 PF1 PF2 for the left half, then the right half"""
    bit = lambda i: 1 if row[i] == "X" else 0
    out = []
    for half in (0, 20):
        r = lambda i: bit(half + i)
        out.append(sum(r(i) << (4 + i) for i in range(4)))           # PF0: bits 4-7, left to right
        out.append(sum(r(4 + i) << (7 - i) for i in range(8)))       # PF1: bits 7-0
        out.append(sum(r(12 + i) << i for i in range(8)))            # PF2: bits 0-7
    return out


def main():
    sets = dict(P.load_sets(os.path.join(ROOT, "levels")))
    levels = []          # (set index, original number, bytes)
    for si, name in enumerate(SETS):
        for i, m in enumerate(sets[name]):
            b, w, h = P.pack(m)
            if w <= MAXW and h <= MAXH:
                levels.append((si, i + 1, b))
    n = len(levels)
    # bank 0: the index (bank, address low, high, set, number), then levels; then banks 1..
    banks = [[] for _ in range(LEVEL_BANKS)]
    used = [5 * n] + [0] * (LEVEL_BANKS - 1)
    place = []
    bk = 0
    for si, num, b in levels:
        while used[bk] + len(b) > 2048 - 64:      # room to read 64 bytes past any level
            bk += 1
            assert bk < LEVEL_BANKS, "levels don't fit"
        place.append((bk, used[bk]))
        banks[bk].append(b)
        used[bk] += len(b)
    with open(os.path.join(OUT, "levels.inc"), "w") as f:
        f.write("; made by tools/atari_build.py\n")
        f.write(f"NUM_LEVELS = {n}\n")
        f.write(f"FIRST_WILD = {sum(1 for l in levels if l[0] == 0)}\n")
        for b in range(LEVEL_BANKS):
            f.write(f"\n    SEG BANK{b}\n    ORG ${b * 2048:04X}\n    RORG $1000\n")
            if b == 0:
                for label, col in (("LVBANK", 0), ("LVLO", 1), ("LVHI", 2), ("LVSET", 3), ("LVNUM", 4)):
                    vals = []
                    for (si, num, by), (pb, off) in zip(levels, place):
                        addr = 0x1000 + off
                        vals.append([pb, addr & 255, addr >> 8, si, num][col])
                    f.write(f"{label}\n")
                    for k in range(0, n, 16):
                        f.write("    .byte " + ",".join(str(v) for v in vals[k:k + 16]) + "\n")
            for by in banks[b]:
                f.write("    .byte " + ",".join(f"${x:02X}" for x in by) + "\n")
    with open(os.path.join(OUT, "sprites.inc"), "w") as f:
        f.write("; made by tools/atari_build.py: the animals, 12 lines each, top line first\n")
        f.write("ANIMAL_FRAMES\n")
        for a in ORDER:
            for k, art in enumerate(ANIMALS[a]):
                f.write(f"    .byte " + ",".join(f"${v:02X}" for v in sprite_bytes(art)) + f"   ; {a} {k}\n")
        # digits, 3 x 5: for the left of PF1 (bits 7-5), the right of PF1 (bits 3-1) and PF2 (bits 1-3, mirrored)
        for label, fn in (("FONT_HI", lambda p: int(p, 2) << 5), ("FONT_LO", lambda p: int(p, 2) << 1),
                          ("FONT_PF2", lambda p: int(p[::-1], 2) << 1)):
            f.write(label + "\n")
            for d in DIGITS:
                f.write("    .byte " + ",".join(f"${fn(d[r * 3:r * 3 + 3]):02X}" for r in range(5)) + "\n")
    rows = text_rows("STUMPED", BIG, 7) + text_rows("MICROBAN", SMALL, 5) + text_rows("WILD WOOD", SMALL, 5)
    cols = list(zip(*[pf_bytes(r) for r in rows]))
    with open(os.path.join(OUT, "title.inc"), "w") as f:
        f.write("; made by tools/atari_build.py: the title screen's words as playfield bytes, a row each\n")
        f.write("; rows 0-6 the logo, 7-11 Microban, 12-16 Wild Wood\n")
        for k, c in enumerate(cols):
            f.write(f"TT{k}  .byte " + ",".join(f"${v:02X}" for v in c) + "\n")
        f.write("TANIM\n")
        for a in ORDER:
            f.write("    .byte " + ",".join(f"${v:02X}" for v in sprite_bytes(ANIMALS[a][0])) + f"   ; {a}\n")
    print(f"{n} levels; bank use: {used}")


if __name__ == "__main__":
    main()
