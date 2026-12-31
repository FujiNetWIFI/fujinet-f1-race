;
; blobs.s -- what the picture is made of, written by server/cmd/atarigen:
; the road's rows as strips, and the clouds and the far hills. On a 64K
; XL/XE the strips load at $4000 and go up under the OS ROM (start.s); on a
; 48K machine they are where they load, and there is no backdrop.
;
        .include "tables.inc"
.ifdef ATARI48                  ; (rows0.bin is a file of its own on the disk, RACE.OVL: ovl.s)
        .segment "ROWS1"
        .incbin "rows1.bin"
.else
        .segment "ROWS0"
        .incbin "rows0.bin"
        .segment "ROWS1"
        .incbin "rows1.bin"
        .res    $2420 - ROWS1_LEN       ; (OSSPR, at $FC20 under the ROM, loads right after it: f1.cfg)
        .assert ROWS1_AT = $D800 && ROWS1_LEN <= $2420, error, "the strips' second chunk is not where f1.cfg has the players' tables after it"
        .segment "BACK"
        .incbin "back.bin"
.endif
