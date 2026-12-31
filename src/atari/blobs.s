;
; blobs.s -- what the picture is made of, written by server/cmd/atarigen:
; the road's rows as strips, which load at $4000 and go up under the OS ROM
; (start.s), and the clouds and the far hills.
;
        .segment "ROWS0"
        .incbin "rows0.bin"
        .segment "ROWS1"
        .incbin "rows1.bin"
        .segment "BACK"
        .incbin "back.bin"
