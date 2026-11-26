#!/usr/bin/env python3
"""Packs level sets for the small versions (Game Boy, NES, C64, Atari 2600).

Reads levels/*.txt the way the game does and writes each level in the packed form that
src/core/core.c reads (core_load_packed):

  6 bits width - 1, 6 bits height - 1, then the squares row by row: a space 0 and a hedge 10, each
  followed by 3 bits of run length - 1 (up to 8); an acorn 110, a spot 1110, an acorn on a spot 11110,
  the animal 111110, the animal on a spot 111111. Padded to a whole byte.

Each set also gets its fingerprint (for progress codes, matching the full game's) and level count.

  python3 tools/pack_levels.py --c out.h [--max-w W --max-h H] [--sets "Microban,Wild Wood"]
  python3 tools/pack_levels.py --asm out.asm ...     (dasm .byte lines, for the 2600)
  python3 tools/pack_levels.py --stats
"""
import argparse, glob, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def is_map_line(s):
    return bool(s) and all(c in " #@$.*+-_" for c in s) and "#" in s


def load_sets(level_dir):
    sets = []
    for path in sorted(glob.glob(os.path.join(level_dir, "*.txt"))):
        base = os.path.basename(path)
        nm = base.split("-", 1)[1] if "-" in base else base
        name = nm[:-4]
        maps, buf, first = [], [], True
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().split("\n")
        for raw in lines + [None]:
            line = None if raw is None else raw.rstrip("\r").rstrip(" ")
            if line is not None and first and line.startswith(";"):
                p = line[1:].lstrip(" ")
                if p and not p[0].isdigit():
                    name = p
                first = False
                continue
            if line is not None and is_map_line(line):
                buf.append(line)
                continue
            if buf:
                maps.append("".join(r + "\n" for r in buf))
                buf = []
            if line is None:
                break
        if maps:
            sets.append((name, maps))
    return sets


def fingerprint(maps):
    h = 2166136261
    for m in maps:
        for ch in m.encode("latin-1", errors="replace"):
            h ^= ch
            h = (h * 16777619) & 0xFFFFFFFF
        h ^= 0xFF
        h = (h * 16777619) & 0xFFFFFFFF
    return (h ^ (h >> 20)) & 0xFFFFF


def grid(m):
    """the level as the game reads it: (w, h, rows padded to w)"""
    rows = m.split("\n")
    if rows and rows[-1] == "":
        rows.pop()
    rows = [r[:64] for r in rows[:64]]
    firsts = [len(r) - len(r.lstrip(" ")) for r in rows if r.strip(" ")]
    minx = min(firsts) if firsts else 0
    w = max((len(r) - minx for r in rows), default=0)
    rows = [r[minx:].ljust(w) for r in rows]
    rows = ["".join(c if c in "#$.*@+" else " " for c in r) for r in rows]
    return w, len(rows), rows


def pack(m):
    w, h, rows = grid(m)
    bits = []
    put = lambda v, n: bits.extend((v >> b) & 1 for b in range(n - 1, -1, -1))
    put(w - 1, 6); put(h - 1, 6)
    cells = "".join(rows)
    i = 0
    while i < len(cells):
        c = cells[i]
        if c in " #":
            r = 1
            while i + r < len(cells) and r < 8 and cells[i + r] == c:
                r += 1
            if c == " ": put(0, 1)
            else: put(2, 2)
            put(r - 1, 3)
            i += r
            continue
        put({"$": (6, 3), ".": (14, 4), "*": (30, 5), "@": (62, 6), "+": (63, 6)}[c][0],
            {"$": 3, ".": 4, "*": 5, "@": 6, "+": 6}[c])
        i += 1
    while len(bits) % 8:
        bits.append(0)
    return bytes(int("".join(map(str, bits[k:k + 8])), 2) for k in range(0, len(bits), 8)), w, h


def ident(name):
    return re.sub(r"\W+", "_", name).strip("_").upper()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--levels", default=os.path.join(ROOT, "levels"))
    ap.add_argument("--sets", help="comma-separated set names (default: all)")
    ap.add_argument("--max-w", type=int, default=64)
    ap.add_argument("--max-h", type=int, default=64)
    ap.add_argument("--c")
    ap.add_argument("--asm")
    ap.add_argument("--stats", action="store_true")
    ap.add_argument("--solutions", help="also write the proven solutions (data/fewest.txt) for these sets, "
                    "for tools/core_sim.c")
    a = ap.parse_args()
    sets = load_sets(a.levels)
    if a.sets:
        want = [s.strip() for s in a.sets.split(",")]
        sets = [s for s in sets if s[0] in want]
    out = []
    total = 0
    for name, maps in sets:
        fp = fingerprint(maps)
        packed = [pack(m) for m in maps]
        fits = [p for p in packed if p[1] <= a.max_w and p[2] <= a.max_h]
        out.append((name, fp, len(maps), packed, fits))
        total += sum(len(p[0]) for p in fits)
        if a.stats:
            print(f"{name:20s} {len(maps):4d} levels  {sum(len(p[0]) for p in packed):6d} bytes"
                  f"  fit {a.max_w}x{a.max_h}: {len(fits)}")
    if a.stats:
        print(f"total {total} bytes")
    if a.c:
        with open(a.c, "w") as f:
            f.write("/* made by tools/pack_levels.py; packed levels for src/core (core_load_packed) */\n")
            for name, fp, n, packed, fits in out:
                if len(fits) != n:
                    f.write(f"/* {name}: {n - len(fits)} levels larger than {a.max_w} x {a.max_h} left out;"
                            " progress codes are for the whole set, so this one has none */\n")
                k = ident(name)
                f.write(f"static const unsigned char LV_{k}[] = {{\n")
                for b, w, h in fits:
                    f.write("  " + ",".join(str(x) for x in b) + ",\n")
                f.write("};\n")
            f.write("static const struct { const char *name; unsigned long fp; unsigned short n; "
                    "const unsigned char *data; } PACKED_SETS[] = {\n")
            for name, fp, n, packed, fits in out:
                f.write(f'  {{ "{name}", {fp if len(fits) == n else 0}UL, {len(fits)}, LV_{ident(name)} }},\n')
            f.write("};\n")
            f.write(f"#define NUM_PACKED_SETS {len(out)}\n")
    if a.asm:
        with open(a.asm, "w") as f:
            f.write("; made by tools/pack_levels.py: packed levels (see src/core/core.c)\n")
            for name, fp, n, packed, fits in out:
                f.write(f"LV_{ident(name)}  ; {name}, {len(fits)} levels\n")
                for b, w, h in fits:
                    f.write("    .byte " + ",".join(f"${x:02X}" for x in b) + "\n")
    if a.solutions:
        idx = {name: k for k, (name, *_rest) in enumerate(out)}
        rows = []
        with open(os.path.join(ROOT, "data", "fewest.txt")) as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                s, lv, m, p, sol = line.strip().split("|")
                if s in idx:
                    rows.append((idx[s], int(lv) - 1, int(m), int(p), sol))
        with open(a.solutions, "w") as f:
            f.write("/* made by tools/pack_levels.py: proven fewest-move solutions */\n")
            f.write("static const struct { unsigned char set; unsigned char lv; unsigned short moves, pushes; "
                    "const char *sol; } SOLS[] = {\n")
            for r in rows:
                f.write('  { %d, %d, %d, %d, "%s" },\n' % r)
            f.write("};\n#define NSOLS %d\n" % len(rows))


if __name__ == "__main__":
    main()
