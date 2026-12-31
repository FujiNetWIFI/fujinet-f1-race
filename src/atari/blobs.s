;
; blobs.s -- what the picture is made of, written by server/cmd/atarigen:
; the road's rows as strips, which load at $4000 and go up under the OS ROM
; (start.s), and the clouds and the far hills.
;
        .segment "ROWS0"
        .incbin "rows0.bin"
        .include "tables.inc"
        .segment "ROWS1"
        .incbin "rows1.bin"
        .res    $2420 - ROWS1_LEN       ; (OSSPR, at $FC20 under the ROM, loads right after it: f1.cfg)
        .assert ROWS1_AT = $D800 && ROWS1_LEN <= $2420, error, "the strips' second chunk is not where f1.cfg has the players' tables after it"
        .segment "BACK"
        .incbin "back.bin"
