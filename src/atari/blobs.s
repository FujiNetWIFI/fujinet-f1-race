;
; blobs.s -- what the picture is made of, at the addresses the display list
; points to (f1.cfg): the road's rows as strips, the clouds and the far
; hills. Both are made by cmd/atarigen.
;
        .segment "ROWS"
        .incbin "rows.bin"

        .segment "BACK"
        .incbin "back.bin"
