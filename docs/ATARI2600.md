# Stumped for the Atari 2600

**Status:** a playable first version in [`atari2600/`](../atari2600): all of Microban that fits the
screen and all of Wild Wood, the four main animals, undo, restart, level select, the level number and
move count, drums, bass and arpeggios. Tested in the Stella emulator; not yet on a real console, and
the music not yet heard (it was written, but the tests run without sound).

![Microban 1 and Wild Wood 100 on the 2600](atari2600.png)

A "demake": the puzzles and the feel of the game in the 2600's blocky style. No level maker, no
Listen mode, no Endless Wild, no saving.

## How it's built

Classic all-assembly, on a 16 KB **E7 cartridge** (the M-Network board from 1983, used by BurgerTime).
The 2600 itself has 128 bytes of RAM; the E7 board adds 2 KB, which holds the screen and the undo
history. E7 runs in Stella and on flash cartridges such as the Harmony.

```sh
make atari                   # python3 tools/atari_build.py, then dasm -> atari2600/stumped.e7
stella -bs E7 atari2600/stumped.e7
```

`tools/atari_build.py` packs the levels (the same packed form as the shared core,
`tools/pack_levels.py`), splits them across the cartridge's 2 KB banks with an index, and draws the
animals and the digits.

## Levels

- **Microban:** the 152 of 155 levels that fit 20 x 15 squares (99, 154 and 155 are too big).
- **Wild Wood:** all 100.
- The level number on screen is the level's real number in its set, in yellow for Microban and green
  for Wild Wood.

## Screen

- **20 x 15 squares**, each 8 pixels wide (two playfield blocks) and 12 lines tall, then a status line:
  the level number on the left and the moves on the right.
- Everything but the animal is playfield, one colour per line, so the squares are told apart by shape:
  - **hedge:** a solid block
  - **acorn:** a block with a gap above and below that narrows at the bottom
  - **spot:** a short dash
  - **acorn on a spot:** the acorn with a gap through its middle
- The green shades from light to dark down each row of squares.
- Four layers of playfield bytes live in the cartridge RAM (hedges; hedges and acorns; the middle
  lines; the narrow bottoms), one for each band of lines in a square, so drawing a line is six loads
  and six stores.

## Animals

The **owl, frog, fox and raccoon**, redrawn at 8 x 12 with a walking frame, taking turns level by
level (owl on level 1, frog on 2, and so on). They face the way they walk.

## Controls

| | |
|---|---|
| Joystick | Walk and push (hold to keep walking) |
| Button | Undo (hold to keep undoing; the last 127 moves) |
| Game Reset | Restart the level |
| Game Select | Next level; with the button held, the previous one |
| Left difficulty A | Music off |

Finishing a level flashes the screen, plays a rising run and goes on to the next.

## Sound

- **Channel 0:** a bass line in A minor; once half the acorns are home, quick arpeggios (A, C, E)
  share the channel with it.
- **Channel 1:** kick, snare and hi-hat, which come in with the first acorn home, and the sound
  effects (step, push, the clear).

## Still to do

- Listen to the music and the effects and tune them.
- Try it on a real 2600 (or a 7800) with a flash cartridge, and check the colours on a real TV.
- A title screen.
- PAL colours, if wanted.
