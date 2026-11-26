; Stumped for the Atari 2600
; A demake of Stumped (see docs/ATARI2600.md): Microban and Wild Wood, the four main animals.
; 16 KB E7 cartridge (M-Network, 1983): 2 KB of extra RAM holds the screen and the undo history.
; Build: python3 tools/atari_build.py && dasm atari2600/stumped.asm -f3 -oatari2600/stumped.e7
;
; The screen is 20 x 15 squares, each 8 pixels wide (two playfield blocks) and 12 lines tall.
; Four playfield layers live in RAM, each 6 columns (left PF0 PF1 PF2, right PF0 PF1 PF2) x 16 rows:
;   W   hedges                         lines 0-1 and 10-11 of a square
;   M1  hedges + acorns                lines 2-4
;   M3  hedges + half of each acorn    lines 7-9 (an acorn narrows at the bottom)
;   M2  hedges + acorns off spots + the dash of an empty spot     lines 5-6
; so a hedge is a solid block, an acorn a block with a gap above and below, a spot a short dash in the
; middle, and an acorn on a spot a block with a gap through its middle.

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

W_OFF   = $000
M1_OFF  = $060
SPR_OFF = $100          ; the animal, one byte per screen line (180)
M2_OFF  = $200
M3_OFF  = $300
HIST_OFF = $380         ; undo history, 128 moves
; (an indexed store that crosses a page first reads the wrong page, and a read of the write port
; writes to it: so nothing written with an index may cross a page)
COL_OFF = $40           ; in the 256-byte RAM: the colour of each screen line (180)

ROWS    = 15
STATE_PLAY = 0
STATE_LOAD = 1
STATE_WON  = 2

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
DTYPE   ds 1
DVOL    ds 1
ACTION  ds 1
FRAMEBUF ds 12
SB0     ds 5                ; the status line: PF0 left, PF1 left, PF1 right, PF2 right per font row
SB1     ds 5
SB2     ds 5
SB3     ds 5
DG1     ds 1
DG2     ds 1
DG3     ds 1
RCNT    ds 1
MASKN   ds 1
STATCOL ds 1

; ---- the levels: banks 0-5 ----
    include "levels.inc"

    SEG BANK4
    ORG $2000
    RORG $1000
    .byte 0
    SEG BANK5
    ORG $2800
    RORG $1000
    .byte 0
    SEG BANK6
    ORG $3000
    RORG $1000

; what the player asked for this frame -> ACTION: 1-4 walk (left, right, up, down + 1), 5 undo,
; 6 (re)start the level (Select has already changed LEVEL)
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
    and SWPREV
    beq .nosw
    lsr
    bcs .restart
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
; Sound, every frame. Channel 0: the bass, joined by quick arpeggios once half the acorns are home.
; Channel 1: the drums, which come in with the first acorn home, and the sound effects.
; The left difficulty switch at A turns the music off.
Sound
    dec STEPT
    bpl .frame
    lda #7                  ; a step every 8 frames
    sta STEPT
    inc STEP
    lda STEP
    and #15
    tax
    lda BASSF,x
    bmi .rest
    sta BNOTE
    lda #9
    sta BVOL
.rest
    lda DRUMS,x
    sta DTYPE
    beq .frame
    lda #8
    sta DVOL
.frame
    lda FRAME
    and #1
    bne .nodecay
    lda BVOL
    cmp #3
    bcc .nodecay
    dec BVOL
.nodecay
    lda DVOL
    beq .d0
    dec DVOL
.d0
    ; channel 0
    lda SWCHB
    and #$40
    bne .quiet0
    lda STATE
    cmp #STATE_PLAY
    bne .quiet0
    lda LOOSE
    asl
    cmp TOTAL               ; half home (2 x loose <= total): arpeggios on the odd frames
    beq .arp
    bcs .bass
.arp
    lda FRAME
    lsr
    bcc .bass
    lsr
    and #3
    tax
    lda ARPF,x
    sta AUDF0
    lda #4
    sta AUDC0
    lda #3
    sta AUDV0
    bne .ch1
.bass
    lda #12
    sta AUDC0
    lda BNOTE
    sta AUDF0
    lda BVOL
    sta AUDV0
    jmp .ch1
.quiet0
    lda #0
    sta AUDV0
.ch1
    ; channel 1: a sound effect, or the drums
    lda SND
    beq .drums
    dec SND
    beq .drums
    lda STATE
    cmp #STATE_WON
    bne .v
    lda SND                 ; the clear: a rising run
    lsr
    lsr
    eor #$0F
    sta AUDF1
.v
    lda #6
    sta AUDV1
    rts
.drums
    lda SWCHB
    and #$40
    bne .quiet1
    lda LOOSE
    cmp TOTAL
    bcs .quiet1             ; none home yet
    ldx DTYPE
    beq .quiet1
    lda DRUMC,x
    sta AUDC1
    lda DRUMF,x
    sta AUDF1
    lda DVOL
    lsr
    sta AUDV1
    rts
.quiet1
    lda #0
    sta AUDV1
    rts

; the bass, A minor (AUDC 12): A3 23, C4 19, D4 17, E3 31, G3 26; $FF = hold
BASSF   .byte 23,$FF,23,$FF, 19,$FF,17,$FF, 31,$FF,26,$FF, 23,$FF,$FF,$FF
; 1 kick, 2 snare, 3 hat
DRUMS   .byte 1,3,2,3, 1,3,2,3, 1,3,2,3, 1,1,2,3
DRUMC   .byte 0, 15, 8, 8
DRUMF   .byte 0, 30, 8, 0
; arpeggio (AUDC 4): A5 17, C6 14, E6 11, C6 14
ARPF    .byte 17,14,11,14

    SUBROUTINE
FramePrep
    ; the animal: where, which way, what colour
    lda PCOL
    asl
    asl
    asl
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
ROWSHADE .byte $C4,$C6,$C8,$CA,$CA,$CC,$CC,$CA,$CA,$C8,$C6,$C4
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
    sta SB0,x
    ldy DG2
    lda FONT_HI,y
    ldy DG3
    ora FONT_LO,y
    sta SB1,x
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
    sta SB2,x
    ldy DG3
    lda FONT_PF2,y
    sta SB3,x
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
    bit HOT256
    bit HOTRAM
    bit HOT0+6
    jsr InitColours
    bit HOTRAM
    lda #0
    sta LEVEL
    jsr StartLoad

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
    cmp #STATE_LOAD
    bne .notload
    jmp LoadFrame
.notload
    lda #43
    sta TIM64T
    jsr GameLogic
    bit HOT0+6
    jsr FramePrep
    jsr BuildStatus
    bit HOTRAM
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta VBLANK

; ---- the picture: 15 rows of 12 lines, then 12 lines of status ----
    ldx #179
    ldy #ROWS-1
    lda #2
    sta CNT
    SUBROUTINE
RowLoop
    SUBROUTINE
SegA
    sta WSYNC
    LINE W_OFF
    dec CNT
    bne SegA
    lda #3
    sta CNT
    SUBROUTINE
SegB
    sta WSYNC
    LINE M1_OFF
    dec CNT
    bne SegB
    lda #2
    sta CNT
    SUBROUTINE
SegC
    sta WSYNC
    LINE M2_OFF
    dec CNT
    bne SegC
    lda #3
    sta CNT
    SUBROUTINE
SegD
    sta WSYNC
    LINE M3_OFF
    dec CNT
    bne SegD
    lda #1
    sta CNT
    SUBROUTINE
SegE
    sta WSYNC
    LINE W_OFF
    dec CNT
    bne SegE
    sta WSYNC              ; the row's last line, then on to the next row
    LINE W_OFF
    lda #2
    sta CNT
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
    lda SB0,y               ;  4
    sta PF0                 ;  7
    lda SB1,y               ; 11
    sta PF1                 ; 14
    lda #0                  ; 16
    sta PF2                 ; 19
    nop
    nop
    nop
    nop                     ; 27
    sta PF0                 ; 30
    lda SB2,y               ; 34
    nop
    nop                     ; 38
    sta PF1                 ; 41
    lda SB3,y               ; 45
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
    lda #28                 ; 24 lines (the picture is 198 lines tall)
    sta TIM64T
    bit HOT0+6
    jsr Sound
    bit HOTRAM
.wait2
    lda INTIM
    bne .wait2
    jmp MainLoop

; a level is being read: the whole frame is blank, and as much of the level as time allows is drawn in
    SUBROUTINE
LoadFrame
    lda #18
    sta T1024T
.lf
    lda STATE
    cmp #STATE_LOAD
    bne .lfdone
    lda INTIM
    beq .lfend
    jsr DecodeStep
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
    ldy #0
.cp
    lda (PTR),y
    sta R256W,y
    iny
    cpy #64
    bne .cp
    bit HOTRAM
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
    bit HOT0+6
    jsr ReadHeader
    bit HOTRAM
    lda LEVEL
    and #3
    sta ANIMAL
    lda #STATE_LOAD
    sta STATE
    rts

; read one square of the level onto the screen
    SUBROUTINE
DecodeStep
    lda DRUN
    bne .have
    bit HOT0+6
    jsr ReadSquare
    bit HOTRAM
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
    sta TMP
    beq .next
    and #8
    beq .notp
    lda TCOL
    sta PCOL
    lda TROW
    sta PROW
.notp
    lda TMP
    and #16
    beq .notl
    inc LOOSE
.notl
    lda TMP
    and #32
    beq .nota
    inc TOTAL
.nota
    jsr GetIdx
    lda TMP
    and #64
    beq .nodash
    lda MASK
    and #$55
    ora RAMR+M2_OFF,x
    sta RAMW+M2_OFF,x
.nodash
    lda TMP
    and #32
    beq .nohalf
    lda MASK                ; an acorn: the bottom of it, narrower
    and #$55
    ora RAMR+M3_OFF,x
    sta RAMW+M3_OFF,x
.nohalf
    lsr TMP
    bcc .nw
    lda RAMR+W_OFF,x
    ora MASK
    sta RAMW+W_OFF,x
    lda RAMR+M3_OFF,x
    ora MASK
    sta RAMW+M3_OFF,x
.nw
    lsr TMP
    bcc .nm1
    lda RAMR+M1_OFF,x
    ora MASK
    sta RAMW+M1_OFF,x
.nm1
    lsr TMP
    bcc .next
    lda RAMR+M2_OFF,x
    ora MASK
    sta RAMW+M2_OFF,x
.next
    dec DRUN
    inc DCOL
    lda DCOL
    cmp DW
    bne .dsdone
    lda #0
    sta DCOL
    inc DROW
    lda DROW
    cmp DH
    bne .dsdone
    jsr DrawPlayer          ; all read
    lda #STATE_PLAY
    sta STATE
.dsdone
    rts

; X = index of square (TCOL, TROW) in a layer, MASK = its two bits
    SUBROUTINE
GetIdx
    ldx TCOL
    lda PFMASK,x
    sta MASK
    lda #ROWS-1
    sec
    sbc TROW
    clc
    adc PFOFF,x
    tax
    rts

; A = what's at (TCOL, TROW): 1 hedge (or off the board), 2 acorn, 4 spot
    SUBROUTINE
CellInfo
    lda TCOL
    cmp #20
    bcs .wall
    lda TROW
    cmp #ROWS
    bcs .wall
    jsr GetIdx
    lda RAMR+W_OFF,x
    and MASK
    bne .wall
    lda RAMR+M1_OFF,x
    and MASK
    sta TMP                 ; acorn?
    lda RAMR+M2_OFF,x
    and MASK
    ldy TMP
    beq .na
    cmp #1                  ; an acorn: on a spot if the middle is empty
    lda #2
    bcs .r
    lda #6
.r
    rts
.na
    cmp #1                  ; no acorn: a spot if the middle has its dash
    lda #0
    bcc .r
    lda #4
    rts
.wall
    lda #1
    rts

; an acorn arrives at / leaves (TCOL, TROW); A = what CellInfo said about the square (4 = a spot)
PutAcorn
    and #4
    sta TMP
    jsr GetIdx
    lda RAMR+M1_OFF,x
    ora MASK
    sta RAMW+M1_OFF,x
    lda MASK
    and #$55
    ora RAMR+M3_OFF,x
    sta RAMW+M3_OFF,x
    lda MASK
    eor #$FF
    and RAMR+M2_OFF,x
    ldy TMP
    bne .g                  ; on a spot: the middle is empty
    ora MASK                ; off a spot: solid
.g
    sta RAMW+M2_OFF,x
    rts
TakeAcorn
    and #4
    sta TMP
    jsr GetIdx
    lda MASK
    eor #$FF
    sta MASKN
    and RAMR+M1_OFF,x
    sta RAMW+M1_OFF,x
    lda MASKN
    and RAMR+M3_OFF,x
    sta RAMW+M3_OFF,x
    lda MASKN
    and RAMR+M2_OFF,x
    ldy TMP
    beq .t
    sta TMP                 ; a spot again: its dash
    lda MASK
    and #$55
    ora TMP
.t
    sta RAMW+M2_OFF,x
    rts

; the animal into its screen column (A = 0 to erase)
    SUBROUTINE
ErasePlayer
    lda #0
    beq DrawP
    SUBROUTINE
DrawPlayer
    bit HOT0+6
    jsr GetFrame
    bit HOTRAM
    lda #1
    SUBROUTINE
DrawP
    sta TMPV
    lda PROW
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

; ---- playing ----
    SUBROUTINE
GameLogic
    lda STATE
    cmp #STATE_WON
    bne .play
    dec TIMER               ; cleared: a moment to enjoy it, then the next level
    bne .none
    bit HOT0+6
    jsr NextLevel
    bit HOTRAM
    jmp StartLoad
.play
    bit HOT0+6
    jsr ReadInput
    bit HOTRAM
    lda ACTION
    beq .none
    cmp #5
    bcs .notmove
    sec
    sbc #1
    jmp TryMove
.notmove
    bne .notundo
    jmp Undo
.notundo
    jmp StartLoad           ; 6: (re)start the level
.none
    rts

; walk or push in direction A (0 left, 1 right, 2 up, 3 down)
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
    jsr ErasePlayer
    lda T1C
    sta PCOL
    lda T1R
    sta PROW
    lda STEPF
    eor #1
    sta STEPF
    jsr DrawPlayer
    inc MOVES
    bne .m
    inc MOVES+1
.m
    lda DIR                 ; remember it for undo
    ora PUSHF
    pha
    lda HHEAD
    and #$7F
    tax
    pla
    sta RAMW+HIST_OFF,x
    inc HHEAD
    inc HCOUNT
    bpl .h
    dec HCOUNT              ; 127 at most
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
    lda HHEAD
    and #$7F
    tax
    lda RAMR+HIST_OFF,x
    sta TMPV
    and #3
    sta DIR
    jsr ErasePlayer
    lda TMPV
    and #4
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
    jsr DrawPlayer
.u
    rts

; ---- tables ----
DXT     .byte $FF, 1, 0, 0
DYT     .byte 0, 0, $FF, 1
; flags for each kind of square: 1 hedge (W), 2 M1, 4 M2, 8 the animal, 16 a loose acorn, 32 an acorn,
; 64 a spot's dash in M2 (one of the square's two blocks)
;          grass hedge acorn  spot  acorn+spot  animal  animal+spot
SQFLAGS .byte 0, 7, 2+4+16+32, 64, 2+32, 8, 64+8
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
