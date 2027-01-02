package main

import "math"

// The sound: the waves the Ensoniq chip plays, and the cues (snd.s). With 32
// oscillators the chip makes 26320 samples a second: a wave of 256 bytes
// sounds at F / 131072 of that, and the noise (2K, made by snd.s) is read at
// F / 512 of it.
const ensoniq = 894886.25 / 34

const (
	wSine = iota
	wEngine
	wSqueal
	wBell
	wBass
	wNoise
)

func tone(hz float64) int { return int(math.Round(hz * 131072 / ensoniq)) }
func hiss(hz float64) int { return int(math.Round(hz * 512 / ensoniq)) }

// wave is 256 bytes of harmonics (how loud each is); never 0, which stops
// the chip.
func wave(parts ...float64) (out []int) {
	raw := make([]float64, 256)
	top := 0.0
	for i := range raw {
		for n, amp := range parts {
			// (the phases spread, so that the peaks do not all meet)
			raw[i] += amp * math.Sin(2*math.Pi*float64((n+1)*i)/256+float64(n*n)*.9)
		}
		top = max(top, math.Abs(raw[i]))
	}
	for _, v := range raw {
		out = append(out, max(1, min(255, 128+int(math.Round(127*v/top)))))
	}
	return
}

// A step of a cue: a wave, a volume and what it gains a sixtieth, a
// frequency and what that gains, and how many sixtieths.
type step struct{ wave, vol, dvol, freq, dfreq, n int }

func sounds(t, far *text) {
	var all []int
	all = append(all, wave(1)...)
	all = append(all, wave(.7, 1, .5, .85, .35, .6, .3, .4, .25, .3, .15, .25)...) // the engine: its even harmonics are the louder
	all = append(all, wave(.5, 0, 1, .2, .8, 0, .4)...)                            // rubber
	all = append(all, wave(1, 0, .35, 0, 0, .3, 0, 0, .12)...)
	all = append(all, wave(1, .7, .45, .3, .2, .12)...)
	t.p("        .export snd_waves : far")
	t.p(`        .segment "E0DATA"`)
	t.bytes("snd_waves", all)

	note := func(semis float64) int { return tone(440 * math.Pow(2, semis/12)) }
	type cue struct {
		name string
		a, b []step
	}
	cues := []cue{ // (sound.h's order)
		{"tick", []step{{wBell, 110, -14, note(12), 0, 8}}, nil},
		{"go", []step{{wBell, 150, -12, note(7), 0, 5}, {wBell, 170, -8, note(14), 0, 20}}, nil},
		{"no", []step{{wBass, 170, -8, note(-22), -4, 18}}, nil},
		{"lamp", []step{{wBell, 210, -7, note(3), 0, 28}}, []step{{wSine, 150, -6, note(-9), 0, 24}}},
		{"green", []step{{wBell, 240, -4, note(15), 0, 55}}, []step{{wBell, 170, -3, note(3), 0, 55}}},
		{"bump", []step{{wBass, 235, -20, tone(150), -tone(7), 11}}, []step{{wNoise, 190, -24, hiss(5200), -4, 8}}},
		{"crash", []step{{wNoise, 255, -6, hiss(15000), -6, 30}, {wNoise, 90, -2, hiss(4000), -1, 40}},
			[]step{{wBass, 250, -8, tone(120), -tone(2.4), 30}}},
		{"flag", []step{{wBell, 190, -12, note(3), 0, 9}, {wBell, 190, -12, note(7), 0, 9}, {wBell, 200, -12, note(10), 0, 9}, {wBell, 220, -5, note(15), 0, 42}},
			[]step{{wBass, 150, -4, note(-21), 0, 27}, {wBass, 170, -4, note(-9), 0, 42}}},
	}
	far.p("        .export cue_a, cue_b")
	far.p("cue_none: .byte 255")
	side := func(name string, steps []step) {
		if len(steps) == 0 {
			return
		}
		var b []int
		for _, s := range steps {
			b = append(b, s.wave, s.vol, s.dvol&255, s.freq&255, s.freq>>8, s.dfreq&255, s.dfreq>>8&255, s.n)
		}
		far.bytes("cue_"+name, append(b, 255))
	}
	for _, c := range cues {
		side(c.name+"_a", c.a)
		side(c.name+"_b", c.b)
	}
	far.p("cue_a:")
	for _, c := range cues {
		far.p("        .addr   cue_%s_a", c.name)
	}
	far.p("cue_b:")
	for _, c := range cues {
		if len(c.b) == 0 {
			far.p("        .addr   cue_none")
		} else {
			far.p("        .addr   cue_%s_b", c.name)
		}
	}
	far.p("SQUEAL_F = %d", tone(760))
	far.p("KERB_F   = %d", tone(52))
	far.p("GRASS_F  = %d", hiss(3600))
	far.p("ENG_LOW  = %d", tone(82))
	far.p("        .export SQUEAL_F : abs, KERB_F : abs, GRASS_F : abs, ENG_LOW : abs")
}
