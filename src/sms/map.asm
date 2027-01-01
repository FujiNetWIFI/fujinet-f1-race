;
; map.asm -- the Master System's memory, as FujiNet F1 Racer has it: a
; Sega-mapper image (tools/sms/mkrom.py) on the FujiNet SMS cartridge.
; (FujiNet Golf's src/sms/map.asm.)
;
;   0000h-7FFFh   banks 0 and 1: z88dk's crt0 and the program; the "FUJI"
;                 claim at 7FDCh and the SEGA header at 7FF0h
;   8000h-AFFFh   slot 2: the cartridge's RAM, half 0: the circuit, a byte
;                 a slice, from 8000h
;   B000h-BFFFh   the cartridge's mailbox, whatever is in slot 2
;   C000h-DFEFh   RAM: the variables; the stack, down from DFF0h. DFFCh to
;                 DFFFh mirror the mapper's registers (FFFCh-FFFFh), so
;                 reading those says what is in
;
; The cartridge tells a Sega mapper's image from others by counting LD
; (nn),A in the first 32K: only the ones to FFFFh may be there (mkrom.py
; looks). Slot 2's RAM is written through pointers.

;   banks 2-   slot 2's, when the program asks (disp.asm): the loop that
;              slides the road, four copies in two banks; the race's tiles
;              and colours; the other cars' tiles; the sprites' code and tables and the
;              tiles' cuts (run.c has that bank in while they run)
        SECTION LOOPA
        org     $8000
        SECTION LOOPB
        org     $8000
        SECTION RDATA
        org     $8000
        SECTION CARS
        org     $8000
        SECTION SPRB
        org     $8000

        SECTION code_user

        PUBLIC  sms_ram0, sms_ram1, _sms_ram0, _sms_map_init, _sms_ram_ok

        defc    MP_CTL = $FFFC          ; bit 3 RAM in slot 2, bit 2 its half
        defc    MP_SLOT2 = $FFFF

; slot 2: the cartridge's RAM, half 0 (A goes)
_sms_ram0:
sms_ram0:
        ld      a,$08
        ld      (MP_CTL),a
        ret

; half 1
sms_ram1:
        ld      a,$0C
        ld      (MP_CTL),a
        ret

; slots 0 to 2 as the program wants them, half 0 in
_sms_map_init:
        xor     a
        ld      ($FFFD),a
        inc     a
        ld      ($FFFE),a
        inc     a
        ld      (MP_SLOT2),a
        jr      sms_ram0

; 1 (in L) if the cartridge's 32K of RAM is there: each half keeps its own
; byte. Half 0 is left in
_sms_ram_ok:
        ld      hl,$8000
        call    sms_ram0
        ld      (hl),$5A
        call    sms_ram1
        ld      (hl),$A5
        call    sms_ram0
        ld      a,(hl)
        cp      $5A
        jr      nz,ro_no
        call    sms_ram1
        ld      a,(hl)
        cp      $A5
        jr      nz,ro_no
        call    sms_ram0
        ld      l,1
        ret
ro_no:  call    sms_ram0
        ld      l,0
        ret
