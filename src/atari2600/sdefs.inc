; sdefs.inc -- the road kernel's spike: what its banks agree on.
; EQUATES ONLY: included before the ORG, next to vcs.inc and fujinet.inc.
BKBOOT  EQU     0               ; cold start; the frame
BKROAD0 EQU     1               ; the road's rows, six a bank, the farthest first:
BKROAD1 EQU     2               ;   banks 1 to 4
BKROAD2 EQU     3
BKROAD3 EQU     4
NBANKS  EQU     15

MGOTO   EQU     FNTAIL          ; the trampoline, first thing in the tail
ENCOLD  EQU     0
ENFRAME EQU     1               ; the boot bank: the road is drawn, the overscan

ZPC     SET     $80
VAR     MACRO   name,size
name    EQU     ZPC
ZPC     SET     ZPC+size
        ENDM

        VAR     MTMP,1          ; scratch
        VAR     MENT,1          ; EN*: what the bank entered should do
        VAR     MFRAME,1
        VAR     SHAPE,1         ; the spike's road: which of its shapes
        VAR     ROWX,24         ; a row's left edge, in steps, and RBIAS
        VAR     ROWH,24         ; its kerbs' motion a line (the high nibble)
        VAR     M0X,1           ; where the kerbs are set down, clocks
        VAR     M1X,1
        VAR     K0,1            ; (the blank's: a kerb's place as the rows are gone down)
        VAR     K1,1
        VAR     KEND,1
        VAR     BAND,3          ; the rows' bands, a bit each, the farthest first (the kernel shifts them out)
        VAR     BSRC,3          ; (the spike's: what BAND is each frame)

GNDA    EQU     $C6             ; the ground's two greens,
GNDB    EQU     GNDA+2
TAR     EQU     $06             ; the road's grey
SKY     EQU     $9A
