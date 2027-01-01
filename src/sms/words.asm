;
; words.asm -- the words over the race that a frame changes: the clock
; every frame (its seconds when they change), the speed every eighth, the gear when it changes (race.c has
; the rest; the blank writes what is marked: disp.asm). The engine's note
; is asked for here too, every fourth frame.
;
        PUBLIC  _words
        EXTERN  _hud, _hud_new, _clk_on, _clk_min, _clk_sec, _clk_60, _t10, _t1, _h10, _h1
        EXTERN  _car_speed, _car_gear, _hud_gear, _hud_sec, _snd_pitch

        SECTION bss_user
hudn:   defs 1

        SECTION code_user
_words: ld      a,(_clk_on)
        or      a
        jr      z,w_note
        ld      d,0
        ld      a,(_clk_60)
        ld      e,a
        ld      hl,_h10
        add     hl,de
        ld      a,(hl)
        ld      (_hud+22),a
        ld      hl,_h1
        add     hl,de
        ld      a,(hl)
        ld      (_hud+23),a
        ld      hl,_hud_new
        set     0,(hl)
        ld      a,(_clk_sec)    ; (the seconds and the minute: when the second is another)
        ld      hl,_hud_sec
        cp      (hl)
        jr      z,w_note
        ld      (hl),a
        ld      e,a
        ld      hl,_t10
        add     hl,de
        ld      a,(hl)
        ld      (_hud+19),a
        ld      hl,_t1
        add     hl,de
        ld      a,(hl)
        ld      (_hud+20),a
        ld      a,(_clk_min)
        cp      10
        jr      c,w_min
        ld      a,9
w_min:  add     a,'0'
        ld      (_hud+17),a
        ld      hl,_hud_new
        set     3,(hl)
w_note: ld      hl,hudn
        inc     (hl)
        ld      a,(hl)
        and     3
        call    z,_snd_pitch    ; (the engine's note, every fourth frame)
        ld      a,(hudn)
        and     7
        jr      nz,w_gear
        ; km/h: the speed's 27/1024ths (136.5 is a metre a second): its top
        ; eight bits (under 190), times 27, over 16
        ld      hl,(_car_speed)
        add     hl,hl
        add     hl,hl
        ld      l,h
        ld      h,0
        ld      d,h
        ld      e,l             ; n
        add     hl,hl           ; 2n
        add     hl,de           ; 3n
        add     hl,hl
        add     hl,hl
        add     hl,hl           ; 24n
        add     hl,de
        add     hl,de
        add     hl,de           ; 27n
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        ld      b,0             ; hundreds
        ld      de,-100
w_h:    add     hl,de
        jr      nc,w_h1
        inc     b
        jr      w_h
w_h1:   ld      a,l
        add     a,100
        ld      c,0             ; tens
w_t:    sub     10
        jr      c,w_t1
        inc     c
        jr      w_t
w_t1:   add     a,10 + '0'
        ld      (_hud+35),a
        ld      a,b
        or      c
        ld      a,' '
        jr      z,w_t2
        ld      a,c
        add     a,'0'
w_t2:   ld      (_hud+34),a
        ld      a,b
        or      a
        ld      a,' '
        jr      z,w_t3
        ld      a,b
        add     a,'0'
w_t3:   ld      (_hud+33),a
        ld      hl,_hud_new
        set     1,(hl)
w_gear: ld      a,(_car_gear)
        ld      hl,_hud_gear
        cp      (hl)
        ret     z
        ld      (hl),a
        add     a,'1'
        ld      (_hud+62),a
        ld      hl,_hud_new
        set     2,(hl)
        ret
