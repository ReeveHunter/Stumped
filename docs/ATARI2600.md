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
history. E7 runs in Stella (and emulators built on it, like OpenEmu) and on flash cartridges such as
the Harmony. `stumped.bin` and `stumped.e7` are the same file; emulators recognise the cartridge type
from its contents.

```sh
make atari                   # python3 tools/atari_build.py, then dasm -> atari2600/stumped.bin (and .e7)
stella atari2600/stumped.bin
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
- Everything but the animal is playfield, and the 2600 gives the playfield one colour per line. So
  the even lines show the hedges (green) and the odd lines between show the acorns (brown boxes of four
  lines), each in its own colour, at the price of a striped look.
- A spot is three green lines through the middle of its square, on the hedge lines, and blinks
  slowly. An acorn on its spot is a brown box with blinking green lines through it.
- The game works on bitmaps of the hedges, spots and acorns in the cartridge RAM, and redraws only the
  squares a move changes into the screen's playfield layers.

## Animals

The **owl, frog, fox and raccoon**, redrawn at 8 x 12 with a walking frame, taking turns level by
level (owl on level 1, frog on 2, and so on). They face the way they walk.

## Title screen

The logo, an animal (they take turns), and the two sets: up and down (or Game Select) choose
**Microban** or **Wild Wood**, and the button (or Game Reset) starts it. Each set carries on from the
level you were last on (until the console is switched off).

## Controls

| | |
|---|---|
| Joystick | Walk and push (hold to keep walking) |
| Button | Undo (hold to keep undoing; the last 127 moves) |
| Game Reset | Restart the level |
| Game Select | Next level; with the button held, the previous one; hold it a second for the title screen |
| Left difficulty A | Music off |

Finishing a level flashes the screen, plays a rising run and goes on to the next.

## Sound

Each set has its own tune, in A minor: Microban in two parts (Am7 Fmaj7 Cmaj7 G, then Am G Fmaj7 E),
Wild Wood the falling bass (Am G Fmaj7 E). It fills in as acorns go home:

| Acorns home | Music |
|---|---|
| None | The bass: the root on the beat, the fifth halfway, now and then a note leading on |
| One | Soft ticks on the off-beats, in the bass's quiet moments |
| Half | A slow arpeggio, from the next bar |
| Three quarters | A quicker arpeggio, from the next bar |

The arpeggio echoes (the note again, then the note before it), skips a note now and then, and
sometimes flicks in from a neighbouring note. The notes are the ones the 2600 can play in tune: its
pitches are a clock divided by whole numbers, so F, for one, comes from the lower tone type.
Channel 0 plays the bass and the ticks; channel 1 the arpeggio and the sound effects (step, push, the
clear). The left difficulty switch at A turns the music off.

## Still to do

- Listen to the music and the effects and tune them.
- Try it on a real 2600 (or a 7800) with a flash cartridge, and check the colours on a real TV.
- PAL colours, if wanted.
