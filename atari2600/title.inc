; made by tools/atari_build.py: the title screen's words as playfield bytes, a row each
; rows 0-6 the logo, 7-11 Microban, 12-16 Wild Wood
TT0  .byte $80,$80,$80,$80,$00,$00,$80,$00,$00,$00,$00,$00,$40,$40,$40,$C0,$40
TT1  .byte $EE,$04,$04,$E4,$24,$24,$E4,$8A,$DA,$AA,$8A,$8A,$2A,$2A,$AA,$6A,$2B
TT2  .byte $29,$69,$A9,$29,$29,$29,$2F,$37,$51,$31,$51,$57,$0C,$14,$14,$14,$0D
TT3  .byte $A0,$B0,$A0,$A0,$A0,$A0,$A0,$70,$50,$50,$50,$70,$10,$10,$50,$B0,$10
TT4  .byte $EF,$28,$28,$EE,$08,$08,$0F,$C4,$AA,$CE,$AA,$CA,$BB,$AA,$AA,$AA,$BB
TT5  .byte $0E,$12,$12,$12,$12,$12,$0E,$09,$0B,$0D,$09,$09,$0D,$15,$15,$15,$0D
TANIM
    .byte $81,$C3,$FF,$99,$99,$FF,$E7,$7E,$7E,$7E,$24,$24   ; Owl
    .byte $00,$00,$66,$99,$FF,$FF,$FC,$FF,$7E,$7E,$C3,$C3   ; Frog
    .byte $05,$07,$05,$0F,$8E,$DE,$FE,$FC,$7C,$3C,$24,$24   ; Fox
    .byte $0A,$0E,$15,$1F,$9E,$5E,$BE,$7E,$BE,$3C,$24,$24   ; Raccoon
