;
; art.s -- the pictures, as cmd/nesgen made them (gen/nes), in three of the
; banks at $8000: crt0.s copies them to CHR-RAM and the name tables at
; start-up.
;
.segment "ART1"
        .incbin "road.chr"      ; the road's 64 tiles, six times
        .incbin "nta.bin"       ; name table A with its attributes,
        .incbin "ntb.bin"       ; and B
.segment "ART2"
        .incbin "top.chr"       ; tiles 64 to 255
        .incbin "spr.chr"       ; the sprites' 4K
.segment "ART3"
        .incbin "text.chr"      ; the screens of words: the letters in four forms
