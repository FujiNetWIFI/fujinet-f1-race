//go:build js && wasm

// f1wasm is the reference renderer, the track compiler, the car and the
// bots for a browser: what the editor and the viewer test-drive a circuit
// with. The page calls it through the global `f1`.
package main

import (
	"encoding/json"
	"syscall/js"

	"fujif1/internal/bot"
	"fujif1/internal/car"
	"fujif1/internal/look"
	"fujif1/internal/track"
)

var (
	cur    *track.Track
	me     car.Car
	others [3]car.Car
	hands  [3]bot.Driver
	auto   = bot.Driver{Skill: bot.Hard}
	tick   int
	pixels js.Value
)

// result is a compiled circuit as the page wants it.
type result struct {
	Error  string       `json:"error,omitempty"`
	Name   string       `json:"name"`
	Theme  string       `json:"theme"`
	Metres int          `json:"metres"`
	Slices int          `json:"slices"`
	Runs   [][3]int     `json:"runs"`
	Line   [][3]float64 `json:"line"`
	Curve  []int        `json:"curve"`
	Hill   []int        `json:"hill"`
	Things []thing      `json:"things"`
}

type thing struct {
	Slice int    `json:"slice"`
	Side  int    `json:"side"`
	Kind  string `json:"kind"`
	Text  string `json:"text,omitempty"`
}

func compiled(src string) (*track.Track, result) {
	t, err := track.Parse([]byte(src))
	if err != nil {
		return nil, result{Error: err.Error()}
	}
	r := result{Name: t.Name, Theme: t.Theme, Metres: t.Metres(), Slices: t.Slices}
	for _, s := range t.Segs {
		r.Runs = append(r.Runs, [3]int{int(s.Len), int(s.Curve), int(s.Hill)})
	}
	for s, p := range t.Line {
		r.Line = append(r.Line, [3]float64{p.X, p.Y, p.H})
		r.Curve = append(r.Curve, t.Curve(s))
		r.Hill = append(r.Hill, t.Hill(s))
	}
	for _, th := range t.Things {
		r.Things = append(r.Things, thing{th.Slice, int(th.Side), track.Kinds[th.Kind], th.Text})
	}
	return t, r
}

func text(v any) js.Value {
	b, _ := json.Marshal(v)
	return js.ValueOf(string(b))
}

// place puts our car at a slice and the others ahead of it.
func place(slice int) {
	if cur == nil {
		return
	}
	me = car.Car{Slice: uint16((slice%cur.Slices + cur.Slices) % cur.Slices)}
	for n := range others {
		others[n] = car.Car{Slice: uint16((slice + 3 + 4*n) % cur.Slices), Lat: int16((n%2*2 - 1) * 20 << 8)}
		hands[n] = bot.Driver{Skill: n % bot.Skills, Lane: (n - 1) * 18}
	}
}

func main() {
	js.Global().Set("f1", js.ValueOf(map[string]any{
		// compile(json) is a circuit's runs, line and things, or its error
		"compile": js.FuncOf(func(_ js.Value, args []js.Value) any {
			_, r := compiled(args[0].String())
			return text(r)
		}),
		// machines() is the presets
		"machines": js.FuncOf(func(js.Value, []js.Value) any {
			var out []map[string]any
			for _, name := range look.Names() {
				m := look.ByName(name)
				out = append(out, map[string]any{"name": m.Name, "title": m.Title, "note": m.Note, "w": m.W, "h": m.H, "aspect": m.Aspect, "fps": m.FPS})
			}
			return text(out)
		}),
		// load(json) makes a circuit the one to drive; "" or its error
		"load": js.FuncOf(func(_ js.Value, args []js.Value) any {
			t, r := compiled(args[0].String())
			if t == nil {
				return r.Error
			}
			at := 0
			if cur != nil {
				at = int(me.Slice) * t.Slices / cur.Slices
			}
			cur = t
			place(at)
			return ""
		}),
		"place": js.FuncOf(func(_ js.Value, args []js.Value) any {
			place(args[0].Int())
			return nil
		}),
		// step(n, steer, gas, brake, up, down, auto) drives n steps
		"step": js.FuncOf(func(_ js.Value, args []js.Value) any {
			if cur == nil {
				return text(nil)
			}
			in := car.Input{Steer: int8(args[1].Int()), Gas: args[2].Bool(), Brake: args[3].Bool(), Up: args[4].Bool(), Down: args[5].Bool()}
			field := []*car.Car{&me, &others[0], &others[1], &others[2]}
			for n := 0; n < args[0].Int(); n++ {
				was := me.Slice
				if args[6].Bool() {
					auto.Step(cur, &me, field, true)
				} else {
					me.Step(in, cur.Curve(int(me.Slice)), cur.Slices)
					in.Up, in.Down = false, false
					for _, o := range field[1:] {
						me.Touch(o, cur.Slices)
					}
				}
				if me.Slice != was {
					for _, th := range cur.Things {
						if th.Slice == int(me.Slice) && th.Side != 0 {
							me.Hit(int(th.Side) * track.ThingLat(th.Kind))
						}
					}
				}
				for k := range others {
					hands[k].Step(cur, &others[k], field, true)
				}
				tick++
			}
			return text(map[string]any{"slice": me.Slice, "lat": me.Lat >> 8, "kmh": me.KMH(), "gear": me.Gear + 1, "laps": me.Laps, "wreck": me.Wreck > 0})
		}),
		// draw(machine) is the picture now: {w, h, aspect, data}
		"draw": js.FuncOf(func(_ js.Value, args []js.Value) any {
			m := look.ByName(args[0].String())
			if m == nil || cur == nil {
				return nil
			}
			pose := func(c *car.Car, livery int) look.Car {
				steer := 0
				if c.Wheel > 8 {
					steer = 1
				} else if c.Wheel < -8 {
					steer = -1
				}
				return look.Car{Slice: int(c.Slice), Frac: uint8(c.Frac >> 8), Lat: int(c.Lat >> 8), Livery: livery, Steer: steer}
			}
			st := &look.State{Track: cur, Me: pose(&me, 0), Speed: me.KMH(), Gear: int(me.Gear) + 1, Revs: me.Revs() * 100 / 255,
				Lap: int(me.Laps) + 1, Laps: 3, Place: 1, Of: 4, Time: tick * 100 / 60, Tick: tick}
			for n := range others {
				st.Cars = append(st.Cars, pose(&others[n], n+1))
				if me.Ahead(&others[n], cur.Slices) > 0 {
					st.Place++
				}
			}
			img := m.Draw(st)
			if pixels.IsUndefined() || pixels.Length() != len(img.Pix) {
				pixels = js.Global().Get("Uint8Array").New(len(img.Pix))
			}
			js.CopyBytesToJS(pixels, img.Pix)
			return map[string]any{"w": img.Rect.Dx(), "h": img.Rect.Dy(), "aspect": m.Aspect, "data": pixels}
		}),
		// rom(name, bytes) gives a character ROM: "h19" or "osi"
		"rom": js.FuncOf(func(_ js.Value, args []js.Value) any {
			data := make([]byte, args[1].Length())
			js.CopyBytesToGo(data, args[1])
			if args[0].String() == "h19" {
				return look.AddH19(data)
			}
			return look.AddOSI(data)
		}),
	}))
	select {}
}
