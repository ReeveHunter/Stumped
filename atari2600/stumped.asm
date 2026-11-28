; Stumped for the Atari 2600
; A demake of Stumped (see docs/ATARI2600.md): Microban and Wild Wood, the four main animals.
; 16 KB E7 cartridge (M-Network, 1983): 2 KB of extra RAM holds the screen, the level and the undo history.
; Build: python3 tools/atari_build.py && dasm atari2600/stumped.asm -f3 -oatari2600/stumped.e7
;
; The screen is 20 x 15 squares, each 8 pixels wide (two playfield blocks) and 12 lines tall. The
; even lines show the hedges (green); the odd lines between show the acorns (brown, a box of four lines),
; so each has its own colour. A spot is green lines through the middle of its square that blink
; slowly (three lines), so an acorn on its spot is a brown box with blinking green lines. The layers live in
; the cartridge RAM, each 6 columns (left PF0 PF1 PF2, right PF0 PF1 PF2) x 16 rows; the game itself
; works on bitmaps in the 256-byte RAM, and redraws the squares it changes.

    processor 6502

; ---- TIA and RIOT ----
VSYNC   = $00
VBLANK  = $01
WSYNC   = $02
NUSIZ0  = $04
COLUP0  = $06
COLUPF  = $08
COLUBK  = $09
CTRLPF  = $0A
REFP0   = $0B
PF0     = $0D
PF1     = $0E
PF2     = $0F
RESP0   = $10
AUDC0   = $15
AUDF0   = $17
AUDV0   = $19
AUDC1   = $16
AUDF1   = $18
AUDV1   = $1A
GRP0    = $1B
HMP0    = $20
HMOVE   = $2A
HMCLR   = $2B
INPT4   = $0C
SWCHA   = $280
SWCHB   = $282
INTIM   = $284
TIM64T  = $296
T1024T  = $297

; ---- E7 cartridge ----
RAMW    = $1000         ; the 1 KB RAM: write here...
RAMR    = $1400         ; ...read here
R256W   = $1800         ; the 256-byte RAM bank: write
R256R   = $1900         ;                         read
HOT0    = $1FE0         ; + n: ROM bank n at $1000-$17FF
HOTRAM  = $1FE7         ; the 1 KB RAM at $1000-$17FF
HOT256  = $1FE8         ; 256-byte RAM bank 0

W_OFF   = $000          ; hedges
A_OFF   = $060          ; acorns
SPR_OFF = $100          ; the animal, one byte per screen line (180)
WS_OFF  = $200          ; hedges + spots (the spots' line, blinking: the spots come and go)
; (an indexed store that crosses a page first reads the wrong page, and a read of the write port
; writes to it: so nothing written with an index may cross a page)
COL_OFF = $00           ; in the 256-byte RAM's bank 0: the colour of each screen line (180)
SB0     = $B4           ; and the status line: PF0 left, PF1 left, PF1 right, PF2 right per font row
SB1     = $B9
SB2     = $BE
SB3     = $C3

ROWS    = 15
STATE_PLAY = 0
STATE_LOAD = 1
STATE_WON  = 2
STATE_START = 3         ; a level is to start: done at the top of the next frame
STATE_TITLE = 4

; one line of a row: the layer's six playfield bytes for row Y, the line's colour and the animal (X)
    MAC LINE
    lda RAMR+{1}+0,y       ;  4
    sta PF0                ;  7
    lda RAMR+{1}+16,y      ; 11
    sta PF1                ; 14
    lda R256R+COL_OFF,x    ; 18
    sta COLUPF             ; 21
    lda RAMR+SPR_OFF,x     ; 25
    sta GRP0               ; 28
    lda RAMR+{1}+32,y      ; 32
    sta PF2                ; 35
    lda RAMR+{1}+48,y      ; 39
    sta PF0                ; 42
    lda RAMR+{1}+64,y      ; 46
    sta PF1                ; 49
    lda RAMR+{1}+80,y      ; 53
    sta PF2                ; 56
    dex                    ; 58
    ENDM

; ---- zero page ----
    SEG.U vars
    ORG $80
CNT     ds 1
; cleared when a level starts (keep together)
LOOSE   ds 1
TOTAL   ds 1
MOVES   ds 2
PUSHES  ds 2
FACE    ds 1
STEPF   ds 1
HHEAD   ds 1
HCOUNT  ds 1
DBYTE   ds 1
DRUN    ds 1
DCOL    ds 1
DROW    ds 1
LEVELVARS_END
FRAME   ds 1
STATE   ds 1
TIMER   ds 1
LEVEL   ds 1
CURSET  ds 1
CURNUM  ds 1
PROW    ds 1
PCOL    ds 1
ANIMAL  ds 1
JOYPREV ds 1
REPEAT  ds 1
FIREPREV ds 1
FIRET   ds 1
SWPREV  ds 1
DIR     ds 1
PUSHF   ds 1
TCOL    ds 1
TROW    ds 1
T1C     ds 1
T1R     ds 1
INFO1   ds 1
MASK    ds 1
TMP     ds 1
TMPV    ds 1
BCNT    ds 1
PTR     ds 2
DMASK   ds 1
DCH     ds 1
DW      ds 1
DH      ds 1
DOX     ds 1
DOY     ds 1
SND     ds 1
STEP    ds 1
STEPT   ds 1
BNOTE   ds 1
BVOL    ds 1
AVOL    ds 1                ; the arpeggio: volume, the note sounding, this one and the last
ANOTE   ds 1
CURN    ds 1
PRVN    ds 1
TF      ds 1                ; frames since the arpeggio's note
GR      ds 1                ; frames of grace note left
GNOTE   ds 1
TV      ds 1                ; frames of tick left
BAR     ds 1
ASTAGE  ds 1                ; 0 no arpeggio, 2 slow, 3 fast (changes at the start of a bar)
RND     ds 1
ACTION  ds 1
FRAMEBUF ds 12
DG1     ds 1
DG2     ds 1
DG3     ds 1
RCNT    ds 1
LMASK   ds 1
RMASK   ds 1
MASKN   ds 1
STATCOL ds 1
BMASK   ds 1
NDIRTY  ds 1
DIRC    ds 3
DIRR    ds 3
LPHASE  ds 1
OLDC    ds 1
OLDR    ds 1
OLDF    ds 1
INFO    ds 1
SEL     ds 1                ; the title screen's choice: 0 Microban, 1 Wild Wood
SETLV   ds 2                ; the level last played in each set
SELT    ds 1                ; how long Select has been held
LH      ds 1
TA      ds 1
SPOTON  ds 1
SPI     ds 1
NSPOTS  ds 1

; ---- the levels: banks 0-5 ----
    include "levels.inc"

    SEG BANK4
    ORG $2000
    RORG $1000

; ======================================================================
; The music, every frame. Each set has its own tune, in A minor:
;   Microban, in two parts: Am7 Fmaj7 Cmaj7 G | Am G Fmaj7 E
;   Wild Wood, the falling bass: Am G Fmaj7 E
; It fills in as acorns go home:
;   none home   the bass: the root on the beat, the fifth halfway, now and then a note leading on
;   one home    soft ticks on the off-beats, in the bass's quiet moments
;   half home   a slow arpeggio (a note every other step), from the next bar
;   3/4 home    a quicker arpeggio (a note every step), from the next bar
; The arpeggio has an echo (the note again, then the note before it), skips a note now and then and
; sometimes flicks in from a neighbouring note. Channel 0: the bass and the ticks. Channel 1: the
; arpeggio and the sound effects. The left difficulty switch at A turns the music off.
; A note is a byte: the pitch (AUDF) in bits 0-4; bit 7 set for the lower tone (AUDC 12), else AUDC 4.
; ======================================================================
    SUBROUTINE
Sound
    jsr Random
    dec STEPT
    bmi .step
    jmp .frame
.step
    lda #11                 ; a step every 12 frames, 8 steps a bar
    sta STEPT
    inc STEP
    lda STEP
    and #7
    sta STEP
    bne .notbar
    ; a new bar: the next chord, and the arpeggio's stage
    inc BAR
    ldx CURSET
    lda BAR
    cmp PLEN,x
    bcc .b
    lda #0
    sta BAR
.b
    lda LOOSE               ; home = TOTAL - LOOSE
    asl
    cmp TOTAL
    beq .half
    bcs .none               ; less than half home
.half
    lda LOOSE
    asl
    asl
    cmp TOTAL               ; 4 x loose <= total: three quarters home
    beq .fast
    bcc .fast
    lda #2
    .byte $2C
.fast
    lda #3
    .byte $2C
.none
    lda #0
    sta ASTAGE
.notbar
    jsr Chord               ; X = this bar's chord, Y = the next one's
    ; the bass
    lda STEP
    bne .b4
    lda ROOT,x
    sta BNOTE
    lda #6
    sta BVOL
    bne .ticks
.b4
    cmp #4
    bne .b7
    lda FIFTH,x
    sta BNOTE
    lda #4
    sta BVOL
    bne .ticks
.b7
    cmp #7
    bne .ticks
    lda RND
    cmp #90
    bcs .ticks
    lda FIFTH,y             ; a note leading to the next chord
    sta BNOTE
    lda #2
    sta BVOL
.ticks
    lda LOOSE
    cmp TOTAL
    bcs .arp                ; none home yet
    lda STEP
    and #3
    cmp #2
    bne .arp
    lda #3
    sta TV
.arp
    ; the arpeggio
    lda ASTAGE
    beq .frame
    cmp #3
    beq .quick
    lda STEP                ; slow: a note on the even steps
    lsr
    bcs .frame
    sta TMP
    txa
    asl
    asl
    adc TMP
    tay
    lda SLOW,y
    ldy #4
    bne .note
.quick
    txa
    asl
    asl
    asl
    adc STEP
    tay
    lda FAST,y
    ldy #3
.note
    sta TMP
    lda RND                 ; now and then a note is left out (the last one rings on)
    cmp #40
    bcc .frame
    lda CURN
    sta PRVN
    lda TMP
    sta CURN
    sta ANOTE
    sty AVOL
    lda #0
    sta TF
    lda RND
    cmp #75                 ; (40 to 75: a grace note first)
    bcs .frame
    lda CURN
    jsr Grace
    sta GNOTE
    lda #2
    sta GR

.frame
    lda FRAME
    and #3
    bne .nb
    lda BVOL
    beq .nb
    dec BVOL
.nb
    lda FRAME
    and #7
    bne .na
    lda AVOL
    beq .na
    dec AVOL
.na
    ; the echo
    inc TF
    lda ASTAGE
    cmp #2
    bne .e3
    lda TF
    cmp #8
    bne .e2
    lda CURN
    sta ANOTE
    lda #2
    sta AVOL
    bne .eend
.e2
    cmp #16
    bne .eend
    lda PRVN
    beq .eend
    sta ANOTE
    lda #1
    sta AVOL
    bne .eend
.e3
    lda TF
    cmp #6
    bne .eend
    lda PRVN
    beq .eend
    sta ANOTE
    lda #1
    sta AVOL
.eend
    ; channel 0: the bass, and a tick when it's quiet
    lda SWCHB
    and #$40
    bne .quiet0
    lda STATE
    bne .quiet0
    lda TV
    beq .bass
    dec TV
    lda BVOL
    bne .bass
    lda #8
    sta AUDC0
    lda #0
    sta AUDF0
    lda #1
    sta AUDV0
    bne .ch1
.bass
    lda #12
    sta AUDC0
    lda BNOTE
    and #31
    sta AUDF0
    lda BVOL
    sta AUDV0
    jmp .ch1
.quiet0
    lda #0
    sta AUDV0
.ch1
    lda SND                 ; channel 1: a sound effect...
    beq .music
    dec SND
    beq .music
    lda STATE
    cmp #STATE_WON
    bne .v
    lda SND                 ; the clear: a rising run
    lsr
    lsr
    eor #$0F
    sta AUDF1
.v
    lda #5
    sta AUDV1
    rts
.music
    lda SWCHB               ; ...or the arpeggio
    and #$40
    bne .quiet1
    lda STATE
    bne .quiet1
    lda ASTAGE
    beq .quiet1
    lda ANOTE
    ldx GR
    beq .play
    dec GR
    lda GNOTE
.play
    tay
    and #31
    sta AUDF1
    lda #4
    cpy #$80
    bcc .t
    lda #12
.t
    sta AUDC1
    lda AVOL
    sta AUDV1
    rts
.quiet1
    lda #0
    sta AUDV1
    rts

; X = this bar's chord, Y = the next bar's
    SUBROUTINE
Chord
    lda CURSET
    beq .m
    lda BAR                 ; Wild Wood
    and #3
    tax
    lda PROGW,x
    pha
    inx
    txa
    and #3
    tax
    lda PROGW,x
    tay
    pla
    tax
    rts
.m
    lda BAR                 ; Microban
    and #7
    tax
    lda PROGM,x
    pha
    inx
    txa
    and #7
    tax
    lda PROGM,x
    tay
    pla
    tax
    rts

; the note a grace note comes from (A = the note)
    SUBROUTINE
Grace
    ldy #GRACES-1
.g
    cmp GFROM,y
    beq .f
    dey
    bpl .g
    rts                     ; none: the note itself
.f
    lda GTO,y
    rts

; an 8-bit random number in RND
    SUBROUTINE
Random
    lda RND
    bne .r
    lda #$A5
.r
    lsr
    bcc .s
    eor #$B4
.s
    sta RND
    rts

; notes: AUDC 4 (as is) or AUDC 12 ($80 + pitch)
N_A3 = $80+23
N_B3 = $80+20
N_C4 = $80+19
N_D4 = $80+17
N_E3 = $80+31
N_F3 = $80+29
N_G3 = $80+26
N_E4 = $80+15
N_F4 = $80+14
N_A4 = $80+11
N_B4 = 31
N_C5 = 29
N_D5 = 26
N_E5 = 23
N_G5 = 19
N_GS5 = 18
N_A5 = 17
N_B5 = 15
N_C6 = 14
N_E6 = 11
N_G6 = 9

; the chords: 0 Am7, 1 Am, 2 Fmaj7, 3 Cmaj7, 4 G, 5 E
ROOT    .byte N_A3, N_A3, N_F3, N_C4, N_G3, N_E3
FIFTH   .byte N_E3, N_E3, N_C4, N_G3, N_D4, N_B3
FAST    .byte N_A5,N_C6,N_E6,N_G6,N_E6,N_C6,N_A5,N_E5
        .byte N_A5,N_C6,N_E6,N_C6,N_A5,N_C6,N_E6,N_A5
        .byte N_F4,N_A4,N_C5,N_E5,N_C5,N_A4,N_F4,N_C5
        .byte N_C5,N_E5,N_G5,N_B5,N_G5,N_E5,N_C5,N_G5
        .byte N_D5,N_G5,N_B5,N_D5,N_G5,N_B5,N_D5,N_B4
        .byte N_E5,N_GS5,N_B5,N_E6,N_B5,N_GS5,N_E5,N_B4
SLOW    .byte N_A5,N_E6,N_G6,N_C6
        .byte N_A5,N_E6,N_C6,N_E5
        .byte N_F4,N_C5,N_E5,N_A4
        .byte N_C5,N_G5,N_B5,N_E5
        .byte N_D5,N_B5,N_G5,N_D5
        .byte N_E5,N_B5,N_GS5,N_E6
; the tunes (chord numbers): Microban in two parts, Wild Wood the falling bass
PROGM   .byte 0, 2, 3, 4, 1, 4, 2, 5
PROGW   .byte 1, 4, 2, 5
PLEN    .byte 8, 4
; grace notes: from the note below (or near) in the chord's scale
GFROM   .byte N_A5,N_C6,N_E6,N_G6,N_E5,N_F4,N_A4,N_C5,N_B5,N_G5,N_D5,N_B4,N_GS5
GTO     .byte N_G5,N_B5,N_C6,N_E6,N_D5,N_E4,N_F4,N_B4,N_A5,N_E5,N_C5,N_A4,N_E5
GRACES  = 13
    SEG BANK5
    ORG $2800
    RORG $1000

; ---- the title screen: the logo, an animal, and the two sets to choose from (no cartridge RAM) ----
    SUBROUTINE
TitleFrame
    lda #43
    sta TIM64T
    lda #0
    sta AUDV0
    sta AUDV1
    sta CTRLPF
    sta NUSIZ0
    sta REFP0
    sta COLUBK
    jsr TitleInput
    lda FRAME               ; the animals take turns, a second each
    rol
    rol
    rol
    and #3
    tax
    lda TANCOL,x
    sta COLUP0
    txa
    asl
    sta TA
    asl
    adc TA                  ; x 6
    asl                     ; x 12
    sta TA
    lda #76+3
    jsr TPosP0
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta VBLANK
    ldx #50
    jsr Blank
    lda #$C8                ; the logo
    sta COLUPF
    ldy #0
    lda #7
    sta CNT
    lda #5
    sta LH
    jsr TextBand            ; 36 lines
    ldx #14
    jsr Blank
    ldy TA                  ; the animal: 13 lines
    ldx #12
.an
    sta WSYNC
    lda TANIM,y
    sta GRP0
    iny
    dex
    bne .an
    sta WSYNC
    lda #0
    sta GRP0
    ldx #18
    jsr Blank
    lda SEL                 ; Microban
    eor #1
    tax
    lda OPTCOL,x
    sta COLUPF
    ldy #7
    lda #5
    sta CNT
    lda #3
    sta LH
    jsr TextBand            ; 16 lines
    ldx #10
    jsr Blank
    ldx SEL                 ; Wild Wood
    lda OPTCOL,x
    sta COLUPF
    ldy #12
    lda #5
    sta CNT
    jsr TextBand
    ldx #25                 ; 198 lines in all
    jsr Blank
    lda #2
    sta VBLANK
    lda #30
    sta TIM64T
.wait2
    lda INTIM
    bne .wait2
    rts

; X blank lines
    SUBROUTINE
Blank
    sta WSYNC
    dex
    bne Blank
    rts

; CNT rows of words from row Y, LH lines each, then a line to clear the playfield
    SUBROUTINE
TextBand
.row
    ldx LH
.ln
    sta WSYNC
    lda TT0,y               ;  4
    sta PF0                 ;  7
    lda TT1,y               ; 11
    sta PF1                 ; 14
    lda TT2,y               ; 18
    sta PF2                 ; 21
    lda TT3,y               ; 25
    nop                     ; 27
    sta PF0                 ; 30
    lda TT4,y               ; 34
    nop
    nop                     ; 38
    sta PF1                 ; 41
    lda TT5,y               ; 45
    nop
    nop
    nop                     ; 51
    sta PF2                 ; 54
    dex                     ; 56
    bne .ln                 ; 59
    iny
    dec CNT
    bne .row
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2
    rts

; up and down (or Select) choose a set; the button (or Reset) starts it
    SUBROUTINE
TitleInput
    lda SWCHA
    lsr
    lsr
    lsr
    lsr
    eor #$0F
    and #3                  ; bit 0 up, bit 1 down
    cmp JOYPREV
    beq .sw
    sta JOYPREV
    lsr
    bcc .notup
    lda #0
    sta SEL
.notup
    lsr
    bcc .sw
    lda #1
    sta SEL
.sw
    lda SWCHB
    eor #3
    and #3
    tax
    eor SWPREV
    stx SWPREV
    and SWPREV              ; new presses
    lsr
    bcs .start              ; Reset
    lsr
    bcc .fire
    lda SEL                 ; Select
    eor #1
    sta SEL
.fire
    lda INPT4
    bmi .up
    lda FIREPREV
    bne .done
.start
    lda #1                  ; (so the game doesn't take the press as an undo)
    sta FIREPREV
    ldx SEL
    lda SETLV,x
    sta LEVEL
    lda #STATE_START
    sta STATE
    rts
.up
    lda #0
    sta FIREPREV
.done
    rts

    ALIGN 32
    SUBROUTINE
TPosP0
    sta WSYNC
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP0
    sta RESP0
    sta WSYNC
    sta HMOVE
    rts

;          not chosen, chosen
OPTCOL  .byte $F4, $1E
;          owl  frog  fox  raccoon
TANCOL  .byte $2C, $DC, $3A, $0C
    include "title.inc"
    SEG BANK6
    ORG $3000
    RORG $1000

; what the player asked for this frame -> ACTION: 1-4 walk (left, right, up, down + 1), 5 undo,
; 6 (re)start the level (Select has already changed LEVEL), 7 the title screen
    SUBROUTINE
ReadInput
    lda #0
    sta ACTION
    ; console switches: Reset restarts, Select goes on a level (back one with the button held)
    lda SWCHB
    eor #3
    and #3
    tax
    eor SWPREV
    stx SWPREV
    and SWPREV              ; new presses
    lsr
    bcs .restart            ; Reset
    txa                     ; Select: a tap goes on a level, holding it a second goes to the title
    and #2
    beq .selup
    inc SELT
    lda SELT
    cmp #60
    bne .nosw
    ldx #7
    bne .act
.selup
    lda SELT
    beq .nosw
    ldy #0
    sty SELT
    cmp #60
    bcs .nosw
    lda INPT4
    bmi .next
    jsr PrevLevel
    jmp .restart
.next
    jsr NextLevel
.restart
    ldx #6
.act
    stx ACTION
    rts
.nosw
    ; the button: undo, and keep undoing while it's held
    lda INPT4
    bmi .nofire
    lda FIREPREV
    bne .held
    lda #1
    sta FIREPREV
    lda #20
    sta FIRET
    ldx #5
    bne .act
.held
    dec FIRET
    bne .joy
    lda #6
    sta FIRET
    ldx #5
    bne .act
.nofire
    lda #0
    sta FIREPREV
.joy
    lda SWCHA
    lsr
    lsr
    lsr
    lsr
    eor #$0F                ; bit 0 up, 1 down, 2 left, 3 right
    bne .dir
    sta JOYPREV             ; direction + 1, 0 = none
    rts
.dir
    ldy #2                  ; right
    cmp #8
    bcs .go
    ldy #1                  ; left
    cmp #4
    bcs .go
    ldy #3                  ; up
    lsr
    bcs .go
    ldy #4                  ; down
.go
    cpy JOYPREV
    beq .rep
    sty JOYPREV
    lda #14
    sta REPEAT
    sty ACTION
    rts
.rep
    dec REPEAT
    bne .nomove
    lda #8
    sta REPEAT
    sty ACTION
.nomove
    rts

NextLevel
    inc LEVEL
    lda LEVEL
    cmp #NUM_LEVELS
    bcc .nl
    lda #0
    sta LEVEL
.nl
    rts
PrevLevel
    dec LEVEL
    lda LEVEL
    cmp #NUM_LEVELS
    bcc .pl
    lda #NUM_LEVELS-1
    sta LEVEL
.pl
    rts

; the animal's current frame -> FRAMEBUF
    SUBROUTINE
GetFrame
    lda ANIMAL
    asl
    ora STEPF
    sta TMP
    asl
    adc TMP
    asl
    asl
    tax
    ldy #0
.gf
    lda ANIMAL_FRAMES,x
    sta FRAMEBUF,y
    inx
    iny
    cpy #12
    bne .gf
    rts

    SUBROUTINE
FramePrep
    ; the animal: where, which way, what colour
    lda PCOL
    asl
    asl
    asl
    clc
    adc #3                  ; (PosP0 puts a sprite 3 pixels left of x)
    jsr PosP0
    lda FACE
    sta REFP0
    ldx ANIMAL
    lda ANIMCOL,x
    sta COLUP0
    lda #0
    sta COLUBK
    lda STATE
    cmp #STATE_WON
    bne .bk
    lda FRAME
    and #8
    beq .bk
    lda #$C2
    sta COLUBK
.bk
    lda #0
    sta CTRLPF
    sta NUSIZ0
    rts

    SUBROUTINE
InitColours
    ; the line colours: the same shading in every row of squares
    ldx #179
    ldy #0
.col
    lda ROWSHADE,y
    sta R256W+COL_OFF,x
    iny
    cpy #12
    bne .c1
    ldy #0
.c1
    dex
    cpx #255
    bne .col
    rts

; A = x position of player 0
    ALIGN 32                ; (the timing loop must not cross a page)
    SUBROUTINE
PosP0
    sta WSYNC
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP0
    sta RESP0
    sta WSYNC
    sta HMOVE
    rts

; the shading of a row of squares, top line first
; even lines: the hedges (green), and the spots on line 6; odd lines: the acorns (brown, four lines);
; lines 1 and 11 are black
ROWSHADE .byte $C4,$00,$C6,$F8,$C8,$F8,$CA,$F8,$C8,$F8,$C6,$00
;          owl  frog  fox  raccoon
ANIMCOL .byte $2C, $DC, $3A, $0C


    ; nothing may sit on the bank switching addresses
    IF . > $1FE0
    ECHO "the fixed bank is too full"
    ERR
    ENDIF
    SUBROUTINE
; the level's size, and where it sits on the screen
ReadHeader
    sta HOT256+1
    lda #0
    ldx #BMAPEND-WALLS
.cb
    dex
    sta R256W+WALLS,x
    bne .cb
    lda #$80
    sta DMASK
    lda #6
    jsr GetBits
    clc
    adc #1
    sta DW
    lda #6
    jsr GetBits
    clc
    adc #1
    sta DH
    lda #20                 ; centred
    sec
    sbc DW
    lsr
    sta DOX
    lda #15
    sec
    sbc DH
    lsr
    sta DOY
    rts

    SUBROUTINE
; the next square (or run of squares): DCH = kind, DRUN = how many
ReadSquare
    lda #1
    sta DRUN
    jsr GetBit
    bcs .s1
    lda #0                  ; grass, a run
    sta DCH
    beq .run
.s1
    jsr GetBit
    bcs .s2
    lda #1                  ; hedge, a run
    sta DCH
.run
    lda #3
    jsr GetBits
    clc
    adc #1
    sta DRUN
    rts
.s2
    ldx #2                  ; acorn 110, spot 1110, acorn on spot 11110, animal 11111x
.s3
    stx DCH
    cpx #5
    beq .s5
    jsr GetBit
    bcc .done
    ldx DCH
    inx
    bne .s3
.s5
    jsr GetBit
    bcc .done
    inc DCH                 ; 6: the animal on a spot
.done
    rts

    SUBROUTINE
GetBit                      ; -> carry
    ldx DBYTE
    lda R256R,x
    and DMASK
    tay
    lsr DMASK
    bne .gb
    lda #$80
    sta DMASK
    inc DBYTE
.gb
    cpy #1
    rts

GetBits                     ; A = how many -> A
    sta BCNT
    lda #0
    sta TMPV
.gbs
    jsr GetBit
    rol TMPV
    dec BCNT
    bne .gbs
    lda TMPV
    rts

    SUBROUTINE
; the status line: the level number on the left (coloured by set), the moves on the right
BuildStatus
    sta HOT256              ; (it goes in the 256-byte RAM's bank 0)
    ldx CURSET
    lda SETCOL,x
    sta STATCOL
    lda CURNUM
    ldx #0
    cmp #100
    bcc .h
    sbc #100
    ldx #$40                ; "1": a bar, a block clear of the tens
.h
    stx TMP
    jsr TwoDigits           ; DG2 tens, DG3 ones (x 5), blank tens below 10
    lda TMP
    bne .lv
    lda DG2
    bne .lv
    lda #50                 ; under 10: no tens
    sta DG2
.lv
    ldx #4
    lda #0
    sta RCNT
.l1
    lda TMP
    sta R256W+SB0,x
    ldy DG2
    lda FONT_HI,y
    ldy DG3
    ora FONT_LO,y
    sta R256W+SB1,x
    inc DG2
    inc DG3
    dex
    bpl .l1
    ; moves, up to 999
    lda MOVES+1
    sta TMPV
    lda MOVES
    ldy #0
.hund
    ldx TMPV
    bne .big
    cmp #100
    bcc .hd
.big
    cpy #9
    bcs .h9
    sec
    sbc #100
    bcs .nb
    dec TMPV
.nb
    iny
    bne .hund
.h9
    lda #99                 ; 999 at most
    ldy #9
.hd
    sty DG1
    jsr TwoDigits
    lda DG1                 ; leading blanks
    bne .m1
    lda #50
    sta DG1
    lda DG2
    bne .m2
    lda #50
    sta DG2
    bne .m2
.m1
    asl
    asl
    adc DG1
    sta DG1
.m2
    ldx #4
.l2
    ldy DG1
    lda FONT_HI,y
    ldy DG2
    ora FONT_LO,y
    sta R256W+SB2,x
    ldy DG3
    lda FONT_PF2,y
    sta R256W+SB3,x
    inc DG1
    inc DG2
    inc DG3
    dex
    bpl .l2
    rts

; A (0-99) -> DG2 = tens x 5, DG3 = ones x 5
TwoDigits
    ldy #0
.t
    cmp #10
    bcc .td
    sbc #10
    iny
    bne .t
.td
    sta DG3
    asl
    asl
    adc DG3
    sta DG3
    tya
    sta DG2
    asl
    asl
    adc DG2
    sta DG2
    rts

;          Microban  Wild Wood
SETCOL  .byte $1C, $DC


; ======================================================================
; The game's logic, on bitmaps in the 256-byte RAM's bank 1 (hedges, spots, acorns: 3 bytes a row).
; It notes the squares it changes (DIRTY) for the fixed bank to redraw on the screen.
; ======================================================================
PACKED  = $00           ; (256-byte RAM bank 1) the level being read
WALLS   = $40
GOALS   = $6D
ACORNS  = $9A
BMAPEND = $C7
SPOTS   = $C8           ; (col, row) of each spot, 28 at most

; one frame of play: ACTION 6 comes back to the fixed bank if a level should (re)start
    SUBROUTINE
Logic
    sta HOT256+1
    lda #0
    sta NDIRTY
    sta ACTION
    lda STATE
    cmp #STATE_WON
    bne .play
    dec TIMER               ; cleared: a moment to enjoy it, then the next level
    bne .none
    jsr NextLevel
    lda #6
    sta ACTION
    rts
.play
    jsr ReadInput
    lda ACTION
    beq .none
    cmp #5
    bcs .notmove
    sec
    sbc #1
    jmp TryMove
.notmove
    bne .none
    jmp Undo
.none
    rts

; X = byte of (TCOL, TROW) in a bitmap, BMASK = its bit
    SUBROUTINE
BitIdx
    lda TROW
    asl
    adc TROW
    sta TMP
    lda TCOL
    lsr
    lsr
    lsr
    clc
    adc TMP
    tax
    lda TCOL
    and #7
    tay
    lda BITS,y
    sta BMASK
    rts

; A = what's at (TCOL, TROW): 1 hedge (or off the board), 2 acorn, 4 spot
    SUBROUTINE
CellInfo
    sta HOT256+1
    lda TCOL
    cmp #20
    bcs .wall
    lda TROW
    cmp #ROWS
    bcs .wall
    jsr BitIdx
    lda R256R+WALLS,x
    and BMASK
    bne .wall
    lda R256R+ACORNS,x
    and BMASK
    beq .na
    lda #2
.na
    sta TMP
    lda R256R+GOALS,x
    and BMASK
    beq .ng
    lda #4
.ng
    ora TMP
    rts
.wall
    lda #1
    rts

; an acorn arrives at / leaves (TCOL, TROW), which then needs redrawing
    SUBROUTINE
PutAcorn
    jsr BitIdx
    lda R256R+ACORNS,x
    ora BMASK
    bne Dirty
TakeAcorn
    jsr BitIdx
    lda BMASK
    eor #$FF
    and R256R+ACORNS,x
Dirty
    sta R256W+ACORNS,x
    ldx NDIRTY
    lda TCOL
    sta DIRC,x
    lda TROW
    sta DIRR,x
    inc NDIRTY
    rts

; reading a level: one square (or a run) at a time, into the bitmaps. LPHASE becomes 1 when done.
    SUBROUTINE
DecodeStep
    sta HOT256+1
    lda DRUN
    bne .have
    jsr ReadSquare
.have
    lda DOX
    clc
    adc DCOL
    sta TCOL
    lda DOY
    clc
    adc DROW
    sta TROW
    ldx DCH
    lda SQFLAGS,x
    sta TMPV
    beq .next
    and #8
    beq .notp
    lda TCOL
    sta PCOL
    lda TROW
    sta PROW
.notp
    lda TMPV
    and #16
    beq .notl
    inc LOOSE
.notl
    jsr BitIdx
    lsr TMPV
    bcc .nw
    lda R256R+WALLS,x
    ora BMASK
    sta R256W+WALLS,x
.nw
    lsr TMPV
    bcc .na
    inc TOTAL
    lda R256R+ACORNS,x
    ora BMASK
    sta R256W+ACORNS,x
.na
    lsr TMPV
    bcc .next
    lda R256R+GOALS,x
    ora BMASK
    sta R256W+GOALS,x
    lda NSPOTS              ; and in the list of spots, for blinking
    cmp #28
    bcs .next
    asl
    tax
    lda TCOL
    sta R256W+SPOTS,x
    lda TROW
    sta R256W+SPOTS+1,x
    inc NSPOTS
.next
    dec DRUN
    inc DCOL
    lda DCOL
    cmp DW
    bne .done
    lda #0
    sta DCOL
    inc DROW
    lda DROW
    cmp DH
    bne .done
    lda #1                  ; all read
    sta LPHASE
    lda #0
    sta DCOL
    sta DROW
.done
    rts

    SUBROUTINE
TryMove
    sta DIR
    tay
    cpy #2                  ; left and right turn the animal; up and down don't
    bcs .f
    lda #8
    cpy #0
    beq .fl
    lda #0
.fl
    sta FACE
.f
    lda PCOL
    clc
    adc DXT,y
    sta TCOL
    sta T1C
    lda PROW
    clc
    adc DYT,y
    sta TROW
    sta T1R
    jsr CellInfo
    sta INFO1
    lsr
    bcc .free
    rts
.free
    lda #0
    sta PUSHF
    lda INFO1
    and #2
    beq .step
    ldy DIR                 ; an acorn: is the square beyond free?
    lda TCOL
    clc
    adc DXT,y
    sta TCOL
    lda TROW
    clc
    adc DYT,y
    sta TROW
    jsr CellInfo
    sta TMPV
    and #3
    beq .free2
    rts
.free2
    lda TMPV
    and #4
    bne .on
    inc LOOSE
.on
    lda INFO1
    and #4
    bne .off
    dec LOOSE
.off
    lda TMPV
    jsr PutAcorn
    lda T1C
    sta TCOL
    lda T1R
    sta TROW
    lda INFO1
    jsr TakeAcorn
    lda #4
    sta PUSHF
    inc PUSHES
    bne .step
    inc PUSHES+1
.step
    lda T1C
    sta PCOL
    lda T1R
    sta PROW
    lda STEPF
    eor #1
    sta STEPF
    inc MOVES
    bne .m
    inc MOVES+1
.m
    lda DIR                 ; remember it for undo
    ora PUSHF
    sta HOT256+2            ; the history is in the 256-byte RAM's bank 2
    ldx HHEAD
    sta R256W,x
    sta HOT256+1
    inc HHEAD
    inc HCOUNT
    bne .h
    dec HCOUNT              ; 255 at most
.h
    lda PUSHF
    beq .snd
    lda LOOSE
    bne .push
    lda #STATE_WON          ; all home
    sta STATE
    lda #100
    sta TIMER
    lda #$04
    sta AUDC1
    lda #50
    sta SND
    rts
.push
    lda #$0F
    sta AUDC1
    lda #$1A
    sta AUDF1
    lda #5
    sta SND
    rts
.snd
    lda #$08
    sta AUDC1
    lda #$02
    sta AUDF1
    lda #2
    sta SND
    rts
.blocked
    rts

    SUBROUTINE
Undo
    lda HCOUNT
    beq .u
    dec HCOUNT
    dec HHEAD
    ldx HHEAD
    sta HOT256+2
    lda R256R,x
    sta HOT256+1
    tay
    and #3
    sta DIR
    tya
    and #4
    sta PUSHF
    lda PUSHF
    beq .back
    ldy DIR                 ; the acorn in front comes back
    lda PCOL
    clc
    adc DXT,y
    sta TCOL
    lda PROW
    clc
    adc DYT,y
    sta TROW
    jsr CellInfo
    pha
    and #4
    bne .u1
    dec LOOSE
.u1
    pla
    jsr TakeAcorn
    lda PCOL
    sta TCOL
    lda PROW
    sta TROW
    jsr CellInfo
    pha
    and #4
    bne .u2
    inc LOOSE
.u2
    pla
    jsr PutAcorn
    lda PUSHES
    bne .u3
    dec PUSHES+1
.u3
    dec PUSHES
.back
    ldy DIR
    lda PCOL
    sec
    sbc DXT,y
    sta PCOL
    lda PROW
    sec
    sbc DYT,y
    sta PROW
    lda MOVES
    bne .u4
    dec MOVES+1
.u4
    dec MOVES
.u
    rts


DXT     .byte $FF, 1, 0, 0
DYT     .byte 0, 0, $FF, 1
BITS    .byte $80, $40, $20, $10, $08, $04, $02, $01
; for each kind of square (grass, hedge, acorn, spot, acorn on spot, animal, animal on spot):
; 1 hedge, 2 acorn, 4 spot, 8 the animal, 16 a loose acorn
SQFLAGS .byte 0, 1, 2+16, 4, 2+4, 8, 4+8
    include "sprites.inc"

; ---- bank 7: its last 1.5 KB is always at $1A00-$1FFF ----
    SEG BANK7
    ORG $3800
    RORG $1800
    ds $200, 0

    SUBROUTINE
Reset
    sei
    cld
    ldx #0
    txa
.clr
    sta 0,x
    dex
    bne .clr
    dex
    txs
    lda HOT0+5              ; (an LDA and STA of the hotspots let emulators tell this is an E7 cartridge)
    sta HOTRAM
    sta HOT256
    bit HOT0+6
    jsr InitColours
    sta HOTRAM
    lda #FIRST_WILD
    sta SETLV+1
    lda #STATE_TITLE        ; (SETLV and SEL are 0: Microban 1)
    sta STATE
    lda #1
    sta FIREPREV

    SUBROUTINE
MainLoop
    lda #2
    sta VBLANK
    sta VSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC
    inc FRAME
    lda STATE
    cmp #STATE_TITLE
    bne .nottitle
    bit HOT0+5
    jsr TitleFrame
    sta HOTRAM
    jmp MainLoop
.nottitle
    cmp #STATE_LOAD
    bcc .notload            ; STATE_LOAD or STATE_START
    cmp #STATE_WON
    beq .notload
    jmp LoadFrame
.notload
    lda #43
    sta TIM64T
    jsr GameLogic
    bit HOT0+6
    jsr FramePrep
    sta HOTRAM
    sta HOT256
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta VBLANK

; ---- the picture: 15 rows of 12 lines, every other line a different layer and colour ----
    ldx #179
    ldy #ROWS-1
RowLoop
    sta WSYNC
    LINE W_OFF              ; 0 hedges
    sta WSYNC
    LINE A_OFF              ; 1 (black)
    sta WSYNC
    LINE W_OFF              ; 2
    sta WSYNC
    LINE A_OFF              ; 3 acorns
    sta WSYNC
    LINE WS_OFF             ; 4 hedges and spots
    sta WSYNC
    LINE A_OFF              ; 5 acorns
    sta WSYNC
    LINE WS_OFF             ; 6 hedges and spots
    sta WSYNC
    LINE A_OFF              ; 7 acorns
    sta WSYNC
    LINE WS_OFF             ; 8 hedges and spots
    sta WSYNC
    LINE A_OFF              ; 9 acorns
    sta WSYNC
    LINE W_OFF              ; 10
    sta WSYNC
    LINE A_OFF              ; 11 (black)
    dey
    bmi .rowsdone
    jmp RowLoop
.rowsdone
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2
    sta GRP0
    lda STATCOL
    sta COLUPF
    ldy #4
    sta WSYNC
.srow
    lda #3
    sta CNT
.sline
    sta WSYNC
    lda R256R+SB0,y               ;  4
    sta PF0                 ;  7
    lda R256R+SB1,y               ; 11
    sta PF1                 ; 14
    lda #0                  ; 16
    sta PF2                 ; 19
    nop
    nop
    nop
    nop                     ; 27
    sta PF0                 ; 30
    lda R256R+SB2,y               ; 34
    nop
    nop                     ; 38
    sta PF1                 ; 41
    lda R256R+SB3,y               ; 45
    nop
    nop                     ; 49
    sta PF2                 ; 52
    dec CNT                 ; 57
    bne .sline              ; 60
    dey
    bpl .srow
    sta WSYNC
    lda #0
    sta PF0
    sta PF1
    sta PF2

; ---- overscan ----
    lda #2
    sta VBLANK
    lda #30                 ; 26 lines (the picture is 198 lines tall)
    sta TIM64T
    ; the squares the last move changed (a move takes most of VBLANK); if none, the spots' blinking
    lda NDIRTY
    beq .blink
.dirty
    ldx NDIRTY
    beq .nodirty
    dec NDIRTY
    lda DIRC-1,x
    sta TCOL
    lda DIRR-1,x
    sta TROW
    jsr Redraw
    jmp .dirty
.blink
    jsr BlinkSpots
.nodirty
    bit HOT0+6
    jsr BuildStatus
    bit HOT0+4
    jsr Sound
    sta HOTRAM
.wait2
    lda INTIM
    bne .wait2
    jmp MainLoop

; a level is being read: the whole frame is blank. First the bitmaps (bank 6), then the screen.
    SUBROUTINE
LoadFrame
    lda #18
    sta T1024T
    lda STATE
    cmp #STATE_START
    bne .lf
    jsr StartLoad
.lf
    lda STATE
    cmp #STATE_LOAD
    bne .lfdone
    lda INTIM
    beq .lfend
    lda LPHASE
    bne .draw
    bit HOT0+6
    jsr DecodeStep
    sta HOTRAM
    jmp .lf
.draw
    lda DOX
    clc
    adc DCOL
    sta TCOL
    lda DOY
    clc
    adc DROW
    sta TROW
    jsr Redraw
    inc DCOL
    lda DCOL
    cmp DW
    bne .lf
    lda #0
    sta DCOL
    inc DROW
    lda DROW
    cmp DH
    bne .lf
    lda PROW                ; all drawn
    jsr DrawPlayer
    lda #STATE_PLAY
    sta STATE
    jmp .lf
.lfdone
    lda INTIM
    bne .lfdone
.lfend
    ldx #16
.lfpad
    sta WSYNC
    dex
    bne .lfpad
    jmp MainLoop

; ---- starting a level: copy its packed bytes into the 256-byte RAM, clear the screen ----
    SUBROUTINE
StartLoad
    bit HOT0                ; bank 0 has the index
    ldx LEVEL
    lda LVLO,x
    sta PTR
    lda LVHI,x
    sta PTR+1
    lda LVSET,x
    sta CURSET
    lda LVNUM,x
    sta CURNUM
    lda LVBANK,x
    tax
    lda HOT0,x              ; that level's bank
    sta HOT256+1
    ldy #0
.cp
    lda (PTR),y
    sta R256W,y
    iny
    cpy #64
    bne .cp
    sta HOTRAM
    lda #0
    tax
.clr2
    sta RAMW,x
    sta RAMW+$100,x
    sta RAMW+$200,x
    sta RAMW+$300,x
    inx
    bne .clr2
    ldx #LEVELVARS_END-LOOSE-1
.z
    sta LOOSE,x
    dex
    bpl .z
    sta LPHASE
    sta ASTAGE
    sta NSPOTS
    sta SPI
    bit HOT0+6
    jsr ReadHeader
    sta HOTRAM
    lda LEVEL
    and #3
    sta ANIMAL
    ldx CURSET
    lda LEVEL
    sta SETLV,x
    lda #STATE_LOAD
    sta STATE
    rts

; ---- playing: the logic is in bank 6; here the animal is redrawn (the squares, in the overscan) ----
    SUBROUTINE
GameLogic
    lda PROW
    sta OLDR
    lda STEPF
    sta OLDF
    lda PCOL
    sta OLDC
    bit HOT0+6
    jsr Logic
    sta HOTRAM
    lda ACTION
    cmp #6
    bne .nr
    lda #STATE_START        ; (not now: there's no time left in this frame for it)
    sta STATE
    rts
.nr
    cmp #7                  ; Select held: back to the title screen
    bne .nt
    lda #STATE_TITLE
    sta STATE
    lda CURSET
    sta SEL
    rts
.nt
.sprite
    lda PROW
    cmp OLDR
    bne .moved
    lda PCOL
    cmp OLDC
    bne .moved
    lda STEPF
    cmp OLDF
    beq .done
.moved
    lda OLDR
    jsr ErasePlayer
    lda PROW
    jsr DrawPlayer
.done
    rts

; X = index of square (TCOL, TROW) in a layer, MASK = its two bits, LMASK = its left block
    SUBROUTINE
GetIdx
    ldx TCOL
    lda PFMASK,x
    sta MASK
    ldy #$55                ; the left block: the low bit of the pair in PF0 and PF2,
    txa                     ; the high bit in PF1 (squares 2-5 and 12-15)
    cmp #10
    bcc .h
    sbc #10
.h
    cmp #2
    bcc .lm
    cmp #6
    bcs .lm
    ldy #$AA
.lm
    tya
    and MASK
    sta LMASK
    lda MASK
    eor #$FF
    sta MASKN
    lda #ROWS-1
    sec
    sbc TROW
    clc
    adc PFOFF,x
    tax
    rts

; one square of the screen from the bitmaps: (TCOL, TROW)
    MAC PUTL                ; layer {1} gets the bits in A for this square
    sta TMP
    lda RAMR+{1},x
    and MASKN
    ora TMP
    sta RAMW+{1},x
    ENDM
    SUBROUTINE
Redraw
    bit HOT0+6
    jsr CellInfo            ; 1 hedge, 2 acorn, 4 spot
    sta HOTRAM
    sta INFO
    jsr GetIdx
    lda INFO
    and #1
    beq .w
    lda MASK
.w
    PUTL W_OFF
    lda INFO
    and #2
    beq .a
    lda MASK
.a
    PUTL A_OFF
    lda INFO                ; hedges and spots: a spot shows while the spots are lit
    lsr
    bcs .ws
    and #2
    beq .ws0
    lda SPOTON
    beq .ws0
.ws
    lda MASK
    .byte $2C
.ws0
    lda #0
    PUTL WS_OFF
    rts

; the spots blink: a few of them a frame are switched to the current state
    SUBROUTINE
BlinkSpots
    lda FRAME
    and #$20
    sta SPOTON
    sta HOT256+1
    lda #2
    sta CNT
.b
    lda SPI
    cmp NSPOTS
    bcc .ok
    lda #0
    sta SPI
    cmp NSPOTS
    beq .done               ; no spots
.ok
    asl
    tax
    lda R256R+SPOTS,x
    sta TCOL
    lda R256R+SPOTS+1,x
    sta TROW
    inc SPI
    jsr GetIdx
    lda #0
    ldy SPOTON
    beq .off
    lda MASK
.off
    PUTL WS_OFF
    dec CNT
    bne .b
.done
    rts

; the animal into its screen column at row A, or out of it
    SUBROUTINE
ErasePlayer
    ldx #0
    beq DrawP
DrawPlayer
    pha
    bit HOT0+6
    jsr GetFrame
    sta HOTRAM
    pla
    ldx #1
DrawP
    stx TMPV
    asl
    asl
    sta TMP
    asl
    adc TMP                 ; 12 x row
    sta TMP
    lda #179
    sec
    sbc TMP
    tax
    ldy #0
.dp
    lda TMPV
    beq .dz
    lda FRAMEBUF,y
.dz
    sta RAMW+SPR_OFF,x
    dex
    iny
    cpy #12
    bne .dp
    rts

; ---- tables ----
; which playfield byte (layer column x 16) and bits hold each of the 20 squares
PFOFF   .byte 0,0, 16,16,16,16, 32,32,32,32, 48,48, 64,64,64,64, 80,80,80,80
PFMASK  .byte $30,$C0, $C0,$30,$0C,$03, $03,$0C,$30,$C0, $30,$C0, $C0,$30,$0C,$03, $03,$0C,$30,$C0

    IF . > $1FE0
    ECHO "the fixed bank is too full by", . - $1FE0
    ERR
    ENDIF
    ORG $3FE0
    RORG $1FE0
    ds 12, 0
    ORG $3FFC
    RORG $1FFC
    .word Reset
    .word Reset
