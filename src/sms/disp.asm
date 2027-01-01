;
; disp.asm -- the race's display on the Master System: the chip's memory
; as a race has it, the frame's interrupt, and the loop that slides the
; road a line at a time (server/internal/look/sms.go is the picture; the
; loop's own code is smsgen's, gen/sms/loop.asm).
;
; The chip reads the slide (register 8) once a line, 3 cycles before it
; asks for the line's interrupt, and 25 cycles after that the line's
; picture begins: 171 cycles of it, then 57 with the beam off the picture,
; 39 of them off the screen altogether. A colour written while the beam is
; on shows as a dot there. So from the line before the road's first to its
; last the processor is in a loop of exactly 228 cycles a line, in step
; with the beam: it writes each line's slide while the line before is
; drawn, and the three colours that change (every second line) in those 39
; cycles. In step means: an interrupt 44 lines down sets the line counter to
; every line; the one before line 89 saves the registers and sets the
; loop's up (two lines and a half of work), then sleeps (HALT) for the
; next, which finds the processor at rest, three cycles of doubt at most;
; it sleeps again until the chip says the line is 94, and goes.
;
; Between a line's writes the loop has cycles to spare: in them it does
; the sums of a frame to come (the row's slide on by the lean, the lean on
; by the row's bend), into a set of the rows' tables. The program
; (road.asm) gives a set its colours and the loop the rows' bends, says so
; (disp_go), and a frame later has where the road is on every row: it puts
; the sprites there and hands the set to the blank (disp_pub), which shows
; it from the next frame. So there are three sets (one on the screen, one
; handed over or being given its sprites, one being made) and a fourth
; that is no one's, for the loop's sums when the program has nothing
; ready.
;
; Whatever the program has in slot 2, the loop's code is there while it
; runs, and the program's is put back after.
;
        INCLUDE "race.inc"

        defc    VDP_DATA = $BE
        defc    VDP_CTRL = $BF
        defc    VDP_V = $7E
        defc    MP_CTL = $FFFC
        defc    MP_SLOT2 = $FFFF
        defc    LINE_FIRST = 44         ; the line counter's first interrupt: the next is 45 lines on (89), then every line
        defc    LINE_GO = 94            ; the loop's first part is this line's
        defc    BANK_LOOPA = 2
        defc    BANK_LOOPB = 3
        defc    BANK_RDATA = 4
        defc    BANK_CARS = 5
        defc    SAT_SIZE = 64 + 128 + 1 ; (sprites.asm)

        PUBLIC  _disp_init, _disp_race, _disp_on, _disp_off, _disp_go, _disp_first, _disp_busy, _disp_pub, _disp_reset
        PUBLIC  _set_made, _set_place, loop_out, irq_vec, _slot2_rom, _slot2_ram
        PUBLIC  _frame_count, _vbi_count, _nmi_pal, _sms_pal_probe, _shown_at, _shown_n
        EXTERN  _sets, loop0, loop1, loop2, loop3, _f_sl, _f_sh, _f_dx, _shift_new, _cut_buf, ztab
        EXTERN  bg_runs, bg_tiles, bg_mapa, bg_road, theme_cram, theme_zones, theme_livery, _track_theme, set_of
        EXTERN  spr_own, spr_things, _liv_tab, _race_livery, sat_bufs, _sat_made, car_cr
        EXTERN  job_state, job_area, job_cell, job_n, job_src
        EXTERN  _hud, _hud_new, hud_font, snd_frame
        PUBLIC  _disp_text
        PUBLIC  _set_sum

        SECTION bss_user
irq_vec:     defs 3             ; JP to the interrupt's code of the moment
irq_step:    defs 1             ; which of the frame's line interrupts is next
dm:          defs 1             ; 1: a race is on the screen
_set_made:   defs 1             ; the set being made,
_set_sum:    defs 1             ; the one given to the loop for its sums ($FF: none),
_set_place:  defs 1             ; the one whose sums are done: its sprites are next ($FF: none)
pub:         defs 1             ; ...and one handed over, for the blank to show ($FF: none),
pub_sat:     defs 1             ; with its table of sprites
cuts_due:    defs 1
mark_go:     defs 1             ; the chip's line count when the last set was given to the loop,
mark_pub:    defs 1             ; and when the last was handed to the blank
sat_pose:    defs 1             ; the player's car's first tile in the chip's table ($FF: none)
shown:       defs 1             ; the one on the screen
live:        defs 1             ; $FF: none has been yet
go:          defs 1             ; the program's part of the set being made is done: the loop's sums are wanted
golatch:     defs 1
shifts:      defs 4             ; each set's slide of the sky
shown_sky:   defs 1
_shown_at:   defs 2             ; the shown set's stream
loop_sp:     defs 2
slot2_ctl:   defs 1             ; what the program has in slot 2: the mapper's control,
slot2_bank:  defs 1             ; and the bank
cram_top:    defs 4             ; the four colours the road changes, as a frame begins
_frame_count: defs 2
_vbi_count:  defs 1
_shown_n:    defs 2             ; (the rigs': frames shown, in all)
_nmi_pal:    defs 1
hz50_n:      defs 1

        SECTION code_user

; ---- slot 2 --------------------------------------------------------------------
; void slot2_rom(uint8_t bank) (in L): a bank of the image in slot 2; and
; void slot2_ram(void): the cartridge's RAM again (the circuit). What is
; wanted is noted first: an interrupt that comes between puts that back.
_slot2_rom:
        ld      a,l
        ld      (slot2_bank),a
        xor     a
        ld      (slot2_ctl),a
        ld      hl,MP_CTL
        ld      (hl),a
        ld      a,(slot2_bank)
        ld      (MP_SLOT2),a
        ret
_slot2_ram:
        ld      a,$08
        ld      (slot2_ctl),a
        ld      hl,MP_CTL
        ld      (hl),a
        ret

; ---- the hand-over ---------------------------------------------------------------
; void disp_go(void): the program's part of the set being made is done
; (its colours, the rows' bends, the slide and lean at the eye): the loop
; that begins after this does its sums, and then disp_busy says no. The
; set given to the loop before has its sums: its sprites are next. The
; next set is the one to make.
_disp_go:
        in      a,(VDP_V)       ; (a rig reads where in the frame: mark_go, mark_pub)
        ld      (mark_go),a
        call    given
        ld      a,(_set_sum)
        ld      (_set_place),a
        ld      a,c
        ld      (_set_sum),a
        ld      a,1
        ld      (go),a
        ret

; void disp_first(void): with the display off, a race's first frame: the
; set being made has its sums too (road_sums): its sprites are next.
_disp_first:
        call    given
        ld      a,c
        ld      (_set_place),a
        ld      a,$FF
        ld      (_set_sum),a
        ret

; the set being made is given up (C), its slide of the sky with it; the
; next is the one to make
given:  ld      a,(_set_made)
        ld      c,a
        ld      e,a
        ld      d,0
        ld      hl,shifts
        add     hl,de
        ld      a,(_shift_new)
        neg
        ld      (hl),a
        ld      a,c
        inc     a
        cp      3
        jr      c,gv_set
        xor     a
gv_set: ld      (_set_made),a
        ret

; uint8_t disp_busy(void): the loop has not done the sums yet, or the set
; handed over before is not on the screen yet.
_disp_busy:
        ld      l,1
        ld      a,(go)
        or      a
        ret     nz
        ld      a,(pub)
        inc     a
        ret     nz
        ld      l,a
        ret

; void disp_pub(void): the sprites of set_place are made (and the tiles to
; cut: road_cuts): it is on the screen from the next blank.
_disp_pub:
        in      a,(VDP_V)
        ld      (mark_pub),a
        ld      a,(_sat_made)
        ld      (pub_sat),a
        xor     1
        ld      (_sat_made),a
        ld      a,(_set_place)
        ld      (pub),a
        ld      a,$FF
        ld      (_set_place),a
        ret

; void disp_reset(void): with the display off: nothing is made or waiting
_disp_reset:
        ld      a,$FF
        ld      (pub),a
        ld      (_set_sum),a
        ld      (_set_place),a
        ld      (live),a
        xor     a
        ld      (go),a
        ld      (golatch),a
        ld      (_set_made),a
        ld      a,2
        ld      (shown),a
        ld      hl,_sets + 2 * SET_SIZE + SET_ST
        ld      (_shown_at),hl
        ret

; ---- the chip ------------------------------------------------------------------
; B bytes from HL to the chip's registers, from register C up
regs:   ld      a,(hl)
        out     (VDP_CTRL),a
        ld      a,c
        or      $80
        out     (VDP_CTRL),a
        inc     hl
        inc     c
        djnz    regs
        ret
; a race's registers: mode 4, the left column hidden, the top two rows of
; tiles not slid, the line's interrupt; the display off, the frame's
; interrupt, sprites of 16 lines; map A; the sprites' table, their tiles
; the lower 256; the border the sprites' colour 1; no slide; the line
; counter
race_regs:
        defb    $76, $A2, $FF, $FF, $FF, $FF, $FB, $F1, $00, $00, LINE_FIRST

; the chip's address for writing: HL
vaddr:  ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ret

; void disp_off(void), void disp_on(void): the picture, with the frame's
; interrupt on either way
_disp_off:
        ld      a,$A2
        jr      d_r1
_disp_on:
        ld      a,$E2
d_r1:   di
        out     (VDP_CTRL),a
        ld      a,$81
        out     (VDP_CTRL),a
        ei
        ret

; void disp_race(void): with the display off, the chip's memory as a race
; has it: the background's tiles, the map, the colours of the
; circuit's theme; nothing cut, no sprites. The frame's interrupt does the
; race's work from here on.
_disp_race:
        push    ix              ; (the compiler's own: its functions' variables are found by it)
        di
        xor     a
        ld      (dm),a
        ld      hl,race_regs
        ld      bc,$0B00
        call    regs
        ld      l,BANK_RDATA
        call    _slot2_rom
        ; the tiles, in runs: where, how many bytes
        ld      ix,bg_runs
        ld      de,bg_tiles
dr_run: ld      l,(ix+0)
        ld      h,(ix+1)
        ld      c,(ix+2)
        ld      b,(ix+3)
        ld      a,b
        or      c
        jr      z,dr_maps
        call    vaddr
dr_byte:
        ld      a,(de)
        out     (VDP_DATA),a
        inc     de
        dec     bc
        ld      a,b
        or      c
        jr      nz,dr_byte
        ld      bc,4
        add     ix,bc
        jr      dr_run
dr_maps:
        ld      hl,VR_MAPA
        call    vaddr
        ld      hl,bg_mapa
        ld      bc,24 * 64
        call    vcopy
        ld      hl,T_OWN * 32           ; the player's car, the things
        call    vaddr
        ld      hl,spr_own
        ld      bc,(T_AREA - T_OWN) * 32
        call    vcopy
        ld      hl,T_THINGS * 32
        call    vaddr
        ld      hl,spr_things
        ld      bc,SPR_THINGS_LEN
        call    vcopy
        ld      a,$FF
        ld      (sat_pose),a
        ld      hl,VR_SAT               ; no sprites: the first's line says the table ends
        call    vaddr
        ld      a,$D0
        out     (VDP_DATA),a
        ; the theme's 32 colours, and its zones'
        ld      a,(_track_theme)
        cp      3
        jr      c,dr_th
        xor     a
dr_th:  ld      e,a
        ld      d,0
        ld      h,d
        ld      l,e
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl                   ; 32 a theme
        ld      bc,theme_cram
        add     hl,bc
        push    de
        push    hl
        xor     a
        out     (VDP_CTRL),a
        ld      a,$C0
        out     (VDP_CTRL),a
        pop     hl
        push    hl
        ld      bc,32
        call    vcopy
        pop     hl
        ld      de,INK_G
        add     hl,de
        ld      de,cram_top
        ld      bc,4
        ldir
        pop     de
        ld      h,d
        ld      l,e
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,de                   ; 72 a theme: 9 zones of 8
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      bc,theme_zones
        add     hl,bc
        ld      de,ztab
        ld      bc,72
        ldir
        ; its liveries: a seat's two colours; and the player's car's own
        ld      a,(_track_theme)
        cp      3
        jr      c,dr_lv
        xor     a
dr_lv:  add     a,a
        add     a,a
        add     a,a
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,theme_livery
        add     hl,de
        ld      de,_liv_tab
        ld      bc,16
        ldir
        ld      a,16 + 6
        out     (VDP_CTRL),a
        ld      a,$C0
        out     (VDP_CTRL),a
        ld      a,(_race_livery)
        and     7
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,_liv_tab
        add     hl,de
        ld      a,(hl)
        out     (VDP_DATA),a
        inc     hl
        ld      a,(hl)
        out     (VDP_DATA),a
        call    _slot2_ram
        call    _disp_reset
        ld      hl,irq_main
        ld      (irq_vec+1),hl
        ld      a,3
        ld      (irq_step),a
        ld      a,1
        ld      (dm),a
        ei
        pop     ix
        ret

; BC bytes from HL to the chip
vcopy:  ld      a,(hl)
        out     (VDP_DATA),a
        inc     hl
        dec     bc
        ld      a,b
        or      c
        jr      nz,vcopy
        ret

; Before the start-up code lets interrupts in (z88dk's crt0 runs this
; section's code first): where they go.
        SECTION code_crt_init
        ld      a,$C3
        ld      (irq_vec),a
        ld      hl,irq_main
        ld      (irq_vec+1),hl
        ld      a,$08
        ld      (slot2_ctl),a
        SECTION code_user

; void disp_init(void): once: the clock
_disp_init:
        di
        xor     a
        ld      (dm),a
        ld      (_nmi_pal),a
        ld      a,$08
        ld      (slot2_ctl),a
        ld      a,5
        ld      (hz50_n),a
        ei
        ret

; 1 (in L) on a 50 Hz console: a frame there is 71364 Z80 cycles, on a
; 60 Hz one 59736, so the passes of a 25-cycle loop between two frames
; are about 2850 or 2390.
_sms_pal_probe:
        ld      hl,_vbi_count
        ld      a,(hl)
probe_w:
        cp      (hl)
        jr      z,probe_w
        ld      a,(hl)
        ld      bc,0
probe_n:
        inc     bc
        cp      (hl)
        jr      z,probe_n
        ld      hl,2620
        or      a
        sbc     hl,bc
        ld      l,0
        ret     nc
        inc     l
        ret

; ---- the interrupt -------------------------------------------------------------
; (tools/sms/mkrom.py puts JP irq_vec at 0038h.)
irq_main:
        push    af
        in      a,(VDP_CTRL)
        rlca
        jp      c,irq_frame
        ld      a,(irq_step)
        or      a
        jr      z,irq_first
        dec     a
        jr      z,irq_arm
        pop     af
        ei
        ret
        ; the first: from the next one on, every line
irq_first:
        inc     a
        ld      (irq_step),a
        xor     a
        out     (VDP_CTRL),a
        ld      a,$8A
        out     (VDP_CTRL),a
        pop     af
        ei
        ret

        ; line 89: the loop's set-up, then asleep for the lines to 94
irq_arm:
        ld      a,2
        ld      (irq_step),a
        push    bc
        push    de
        push    hl
        push    ix
        exx
        push    bc
        push    de
        push    hl
        ld      (loop_sp),sp
        ; the set the sums are for: the one given, or the one that is no one's
        ld      a,(go)
        ld      (golatch),a
        or      a
        ld      a,3
        jr      z,arm_set
        ld      a,(_set_sum)
arm_set:
        ld      e,a
        add     a,a
        add     a,e
        ld      e,a
        ld      d,0
        ld      hl,loop_tab
        add     hl,de
        xor     a
        ld      (MP_CTL),a
        ld      a,(hl)
        ld      (MP_SLOT2),a
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        push    de
        ; the slide and the lean at the eye
        ld      ix,(_f_sl)
        ld      a,(_f_sh)
        ld      b,a
        ld      de,(_f_dx)
        ld      a,d
        rla
        sbc     a,a
        ld      c,a
        exx
        pop     hl              ; the loop's code
        ld      bc,$88BF        ; (the slide's register; the chip's control port)
        ld      de,sync_first
        ld      (irq_vec+1),de
        in      a,(VDP_CTRL)
        ei
        halt
        ; (an interrupt never comes back here)

; the first wake: perhaps not from sleep. Asleep for the next, unless it
; is too late already
sync_first:
        in      a,(VDP_CTRL)
        in      a,(VDP_V)
        cp      LINE_GO
        jr      nc,sync_late
        ld      de,sync
        ld      (irq_vec+1),de
        ei
        halt
; a wake from sleep: 100 cycles from the line's interrupt to the loop
sync:   in      a,(VDP_CTRL)
        in      a,(VDP_V)
        cp      LINE_GO
        jp      nz,sync_more
        nop                     ; (the colours' three writes in the middle of the time they have)
        ld      sp,(_shown_at)
        jp      (hl)
sync_more:
        jr      nc,sync_late
        ei
        halt
sync_late:                      ; (the frame goes without its road)

; the loop's way out: if it had a set to do the sums for, they are done
loop_out:
        ld      sp,(loop_sp)
        in      a,(VDP_CTRL)
        ld      hl,irq_main
        ld      (irq_vec+1),hl
        ld      a,3
        ld      (irq_step),a
        ld      a,(golatch)
        or      a
        jr      z,lo_no
        xor     a
        ld      (golatch),a
        ld      (go),a
lo_no:  ld      a,(slot2_bank)
        ld      (MP_SLOT2),a
        ld      a,(slot2_ctl)
        ld      hl,MP_CTL
        ld      (hl),a
        exx
        pop     hl
        pop     de
        pop     bc
        exx
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ei
        ret
; a set's loop: its bank, its code
loop_tab:
        defb    BANK_LOOPA
        defw    loop0
        defb    BANK_LOOPA
        defw    loop1
        defb    BANK_LOOPB
        defw    loop2
        defb    BANK_LOOPB
        defw    loop3

; the frame's: the blank
irq_frame:
        push    bc
        push    de
        push    hl
        ld      a,(dm)
        or      a
        jp      z,fr_clock
        ; the line counter, and map A, for the frame to come
        ld      a,LINE_FIRST
        out     (VDP_CTRL),a
        ld      a,$8A
        out     (VDP_CTRL),a
        ld      a,$FF
        out     (VDP_CTRL),a
        ld      a,$82
        out     (VDP_CTRL),a
        ; a set handed over: it is the one shown; its tiles, its sky
        ld      a,(pub)
        cp      $FF
        jr      z,fr_same
        ld      (shown),a
        ld      (live),a
        ld      e,a
        ld      d,0
        ld      hl,shifts
        add     hl,de
        ld      a,(hl)
        ld      (shown_sky),a
        ld      a,e
        call    set_of
        ld      de,SET_ST
        add     hl,de
        ld      (_shown_at),hl
        call    sat_up
        ld      a,1
        ld      (cuts_due),a
fr_same:
        ld      a,(live)                ; (until a set has been shown there is nothing for the loop to show)
        inc     a
        jr      z,fr_clock
        xor     a
        ld      (irq_step),a
        ld      a,(shown_sky)
        out     (VDP_CTRL),a
        ld      a,$88
        out     (VDP_CTRL),a
        ; the road's four colours as a frame begins
        ld      a,INK_G
        out     (VDP_CTRL),a
        ld      a,$C0
        out     (VDP_CTRL),a
        ld      hl,cram_top
        ld      bc,$0400 + VDP_DATA
        otir
        call    job_up
        call    hud_up
        ; then the set's tiles, which may be many: a byte every 26 cycles
        ld      a,(cuts_due)
        or      a
        jr      z,fr_clock
        xor     a
        ld      (cuts_due),a
        call    cuts_up
        ld      a,$FF
        ld      (pub),a
fr_clock:
        call    snd_frame
        ld      hl,(_shown_n)
        inc     hl
        ld      (_shown_n),hl
        ld      hl,_vbi_count
        inc     (hl)
        ld      hl,(_frame_count)
        inc     hl
        ld      a,(_nmi_pal)
        or      a
        jr      z,fr_count
        ld      a,(hz50_n)
        dec     a
        jr      nz,fr_five
        inc     hl              ; the fifth fiftieth: two sixtieths
        ld      a,5
fr_five:
        ld      (hz50_n),a
fr_count:
        ld      (_frame_count),hl
        pop     hl
        pop     de
        pop     bc
        pop     af
        ei
        ret

; the tiles to write for the set now shown (road.asm: cut_buf): where, how
; many, and from where (0: ground)
cuts_up:
        ld      hl,_cut_buf
cu_job: ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,d
        or      a
        jr      z,cu_done
        ld      a,e
        out     (VDP_CTRL),a
        ld      a,d
        out     (VDP_CTRL),a
        ld      b,(hl)
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,d
        or      e
        jr      nz,cu_back
        ; (a byte every 26 cycles or more: a great many of these, and the
        ; beam is back before they are done)
cu_gnd: ld      a,T_GROUND & 255
        out     (VDP_DATA),a
        inc     hl
        dec     hl
        ld      a,T_GROUND / 256
        out     (VDP_DATA),a
        djnz    cu_gnd
        jr      cu_job
cu_back:
        ld      a,(de)
        out     (VDP_DATA),a
        inc     de
        nop
        ld      a,(de)
        out     (VDP_DATA),a
        inc     de
        djnz    cu_back
        jr      cu_job
cu_done:
        ld      hl,0
        ld      (_cut_buf),hl
        ret

; the shown set's sprites: its table's lines (and the mark that ends
; them), the places and tiles; the four cars' colours
sat_up: ld      hl,sat_bufs
        ld      a,(pub_sat)
        or      a
        jr      z,su_1
        ld      hl,sat_bufs + SAT_SIZE
su_1:   push    hl
        ld      de,SAT_SIZE - 1
        add     hl,de
        ld      e,(hl)          ; how many
        ; The first eight are the player's car: the same as the chip has,
        ; unless its pose has changed (its first sprite's tile says which).
        pop     hl
        push    hl
        ld      bc,65
        add     hl,bc
        ld      a,(hl)
        ld      hl,sat_pose
        cp      (hl)
        ld      (hl),a
        ld      d,0
        jr      nz,su_all
        ld      a,e
        cp      9
        jr      c,su_all        ; (its own eight and no more: all of it, for the end's mark)
        ld      d,8
su_all: ld      a,d
        out     (VDP_CTRL),a
        ld      a,VR_SAT / 256 + $40
        out     (VDP_CTRL),a
        pop     hl
        push    hl
        ld      c,d
        ld      b,0
        add     hl,bc
        ld      a,e
        sub     d
        cp      64
        jr      nc,su_2
        inc     a               ; (and the mark that ends them)
su_2:   ld      b,a
        ld      c,VDP_DATA
        otir
        ld      a,d
        add     a,a
        add     a,$80
        out     (VDP_CTRL),a
        ld      a,VR_SAT / 256 + $40
        out     (VDP_CTRL),a
        pop     hl
        ld      bc,64
        add     hl,bc
        ld      c,d
        ld      b,0
        add     hl,bc
        add     hl,bc
        ld      a,e
        sub     d
        add     a,a
        jr      z,su_3
        ld      b,a
        ld      c,VDP_DATA
        otir
su_3:   ld      a,16 + 8
        out     (VDP_CTRL),a
        ld      a,$C0
        out     (VDP_CTRL),a
        ld      hl,car_cr
        ld      bc,$0800 + VDP_DATA
        otir
        ret

; a car's tiles, two sprites of them a blank (sprites.asm: the job), from
; the image's bank of them into the area that is no one's
job_up: ld      a,(job_state)
        dec     a
        ret     nz
        ld      hl,MP_CTL
        ld      (hl),a
        ld      a,BANK_CARS
        ld      (MP_SLOT2),a
        ld      a,(job_area)
        add     a,a
        add     a,a
        add     a,a
        ld      l,a
        ld      a,(job_cell)
        add     a,l
        add     a,T_AREA / 2
        ld      l,a
        ld      h,0
        add     hl,hl           ; the tile,
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl           ; and its place in the chip's memory
        call    vaddr
        ld      a,(job_cell)
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,(job_src)
        add     hl,de
        ld      a,(job_n)
        ld      e,a
        ld      a,(job_cell)
        inc     a
        ld      b,64
        cp      e
        jr      nc,ju_1
        inc     a
        ld      b,128
ju_1:   ld      (job_cell),a
        ld      c,VDP_DATA
        otir
        cp      e
        jr      c,ju_2
        ld      a,2
        ld      (job_state),a
ju_2:   ld      a,(slot2_bank)
        ld      (MP_SLOT2),a
        ld      a,(slot2_ctl)
        ld      hl,MP_CTL
        ld      (hl),a
        ret

; void disp_text(void): the race's screen is over: the blank has only the
; clock and the sound to see to
_disp_text:
        xor     a
        ld      (dm),a
        ret

; the words over the race that have changed (race.c, run.c: hud): all 64
; tiles of them, or the clock's digits, the speed's, the gear's
hud_up: ld      a,(_hud_new)
        or      a
        ret     z
        ld      c,a
        xor     a
        ld      (_hud_new),a
        bit     7,c
        jr      z,hu_some
        ld      de,VR_MAPA + $4000
        ld      hl,_hud
        ld      b,64
        jr      hud_run
hu_some:
        bit     0,c             ; the clock's sixtieths, as hundredths
        jr      z,hu_sec
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 22
        ld      hl,_hud + 22
        ld      b,2
        call    hud_run
        pop     bc
hu_sec: bit     3,c             ; its minute and its seconds
        jr      z,hu_sp
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 17
        ld      hl,_hud + 17
        ld      b,1
        call    hud_run
        ld      de,VR_MAPA + $4000 + 2 * 19
        ld      hl,_hud + 19
        ld      b,2
        call    hud_run
        pop     bc
hu_sp:  bit     1,c
        jr      z,hu_gr
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 33
        ld      hl,_hud + 33
        ld      b,3
        call    hud_run
        pop     bc
hu_gr:  bit     2,c
        jr      z,hu_pl
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 62
        ld      hl,_hud + 62
        ld      b,1
        call    hud_run
        pop     bc
hu_pl:  bit     4,c             ; the place
        jr      z,hu_lap
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 26
        ld      hl,_hud + 26
        ld      b,5
        call    hud_run
        pop     bc
hu_lap: bit     5,c             ; the lap
        jr      z,hu_mid
        push    bc
        ld      de,VR_MAPA + $4000 + 2 * 1
        ld      hl,_hud + 1
        ld      b,10
        call    hud_run
        pop     bc
hu_mid: bit     6,c             ; the lamps, or a word
        ret     z
        ld      de,VR_MAPA + $4000 + 2 * 42
        ld      hl,_hud + 42
        ld      b,14
; B letters from HL into the map at DE: a letter's tile from the font's
; table; 1 and 2 are a lamp lit and a lamp out
hud_run:
        ld      a,e
        out     (VDP_CTRL),a
        ld      a,d
        out     (VDP_CTRL),a
hr_1:   ld      a,(hl)
        inc     hl
        cp      32
        jr      c,hr_lamp
        push    hl
        sub     32
        and     63
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,hud_font
        add     hl,de
        ld      a,(hl)
        out     (VDP_DATA),a
        inc     hl
        ld      a,(hl)
        out     (VDP_DATA),a
        pop     hl
        djnz    hr_1
        ret
hr_lamp:
        cp      1
        ld      a,T_LAMP1 & 255
        jr      z,hr_2
        ld      a,T_LAMP0 & 255
hr_2:   out     (VDP_DATA),a
        ld      a,T_LAMP0 / 256
        nop
        out     (VDP_DATA),a
        djnz    hr_1
        ret

; void scr_letters(void): the screens' letters into the chip's memory, from
; its first tile: seven forms of the 64 (scr.c says what each is for). A
; form's ink and its paper are which of a tile's four planes get a letter's
; byte (D), which its other bits (E), which all (L) and which none (H).
; The screen is off while they load, and the cars' bank (the letters are in
; it) is in slot 2: scr.c.
MACRO   SLFORM form, p0, p1, p2, p3
form:   exx
        ld      a,(hl)
        inc     hl
        exx
        ld      d,a
        cpl
        ld      e,a
        out     (c),p0
        out     (c),p1
        out     (c),p2
        out     (c),p3
        djnz    form
        ret
ENDM
        PUBLIC  _scr_letters
        EXTERN  _txt_font
_scr_letters:
        di
        xor     a
        out     (VDP_CTRL),a
        ld      a,$40
        out     (VDP_CTRL),a
        ei
        ld      c,VDP_DATA
        ld      hl,$00FF
        call    sl_top
        call    sl_0
        call    sl_0
        call    sl_top
        call    sl_1
        call    sl_1
        call    sl_top
        call    sl_2
        call    sl_2
        call    sl_top
        call    sl_3
        call    sl_3
        call    sl_top
        call    sl_4
        call    sl_4
        call    sl_top
        call    sl_5
        call    sl_5
        call    sl_top
        call    sl_6
        jp      sl_6
sl_top: exx                     ; (the letters again; 256 bytes twice)
        ld      hl,_txt_font
        exx
        ld      b,0
        ret
        SLFORM  sl_0, d, d, d, d        ; white on the screen's colour
        SLFORM  sl_1, l, d, d, d        ; white on a bar of colour 1,
        SLFORM  sl_2, d, l, d, d        ; 2,
        SLFORM  sl_3, d, d, l, d        ; 4,
        SLFORM  sl_4, d, d, d, l        ; 8
        SLFORM  sl_5, d, d, d, h        ; dim (colour 7) on the screen's
        SLFORM  sl_6, e, e, e, e        ; the screen's colour on white
