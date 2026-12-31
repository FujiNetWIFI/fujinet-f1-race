package look

import (
	"image"
	"image/draw"

	"fujif1/internal/pal"
	"fujif1/internal/road"
)

// The machines whose picture chip is told, line by line, where the road
// is: the road moves a whole frame at a time, sixty times a second.

// over is img with top laid over its first lines.
func over(img, top *image.RGBA) *image.RGBA {
	draw.Draw(img, top.Bounds(), top, image.Point{}, draw.Src)
	return img
}

// near is the function that gives the colour of set nearest another.
func near(set []uint32) func(uint32) uint32 {
	return func(rgb uint32) uint32 { return set[pal.Nearest(set, rgb)] }
}

func init() {
	// The Atari computers and the 5200: ANTIC and GTIA.
	gtia := pal.TIANTSC[:]
	av := road.NewView(160, 96, 72, 1.15, true)
	add(&Machine{
		Name: "atari", Title: "Atari 400/800/XL/XE and Atari 5200", W: 320, H: 192, Aspect: 109.0 / 128, FPS: 60,
		Note: "ANTIC mode E, a display list entry a line: each line of road is a ready-made row, picked and slid sideways for the bend. " +
			"Four colours a line (ground, road, kerb, white), the ground's and the road's changed by interrupts three lines apart or more. " +
			"Cars and signs are players and missiles, a car in three colours: the player's own, one more beside it, two on the lines above; a third on a line flickers. " +
			"A player is 32 clocks wide at most, so there is no gantry and no grandstand: the lamps are in the words.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(160, 192)
			sc := Build(av, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 4, Hills: 15, Layers: 2, Clouds: true, Flat: 80, Step: 1})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Dash: 0.04, Hold: 3, Chequer: true})
			draws := sc.Draws(SpriteOpts{Aspect: 109.0 / 64, Things: true, XStep: 2, Keep: 3, KeepT: 2, MaxW: 32,
				Only: func(kind uint8) bool { return kind <= 2 || kind == 4 }})
			lineLimit(draws, 192, 4, func(d *Draw) int { return 2 })
			for _, d := range draws {
				c.Put(d.Sp, d.X, d.Y)
			}
			img := c.Image(tint(th, near(gtia)))
			shade(img, c, th, 16, 80, 8, near(gtia))
			hud := NewCanvas(320, 16)
			hudWide(hud, st, Font8, 0, false, 8)
			return over(double(img), hud.Image(tint(Themes["day"], near(gtia))))
		},
	})

	// The Atari 7800: MARIA.
	maria := pal.MariaNTSC[:]
	add(&Machine{
		Name: "a78", Title: "Atari 7800", W: 320, H: 192, Aspect: 109.0 / 128, FPS: 60,
		Note: "MARIA, 160A: a display list a line holds the road, its kerbs and its dashes as objects, so every line has its own shades. " +
			"Cars and signs are objects in three colours each, in size sets; the words are 320A.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(160, 192)
			sc := Build(av, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 4, Hills: 15, Layers: 2, Clouds: true, Flat: 80})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Line: 0.03, Dash: 0.04, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 109.0 / 64, Things: true, Keep: 3, KeepT: 3, Shadow: false}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			img := c.Image(tint(th, near(maria)))
			shade(img, c, th, 16, 80, 10, near(maria))
			hud := NewCanvas(320, 16)
			hudWide(hud, st, Font8, 0, false, 8)
			return over(double(img), hud.Image(tint(Themes["day"], near(maria))))
		},
	})

	// The Master System.
	six := pal.Six2[:]
	sv := road.NewView(256, 96, 115, 1.15, false)
	add(&Machine{
		Name: "sms", Title: "Sega Master System", W: 256, H: 192, Aspect: 8.0 / 7, FPS: 60,
		Note: "A straight road in the tile map, slid sideways line by line by the line interrupt; the shades of a band are colour writes in the border. " +
			"Cars and signs are sprites in sixteen colours, eight to a line: a fifth car's row of them is not shown. No hills: the map's rows are where they are.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(256, 192)
			sc := Build(sv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 3, Hills: 22, Layers: 2, Clouds: true, Flat: 80, Step: 1})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Line: 0.03, Dash: 0.04, Chequer: true})
			draws := sc.Draws(SpriteOpts{Aspect: 8.0 / 7, Things: true})
			lineLimit(draws, 192, 8, func(d *Draw) int { return (d.Sp.W + 7) / 8 })
			for _, d := range draws {
				c.Put(d.Sp, d.X, d.Y)
			}
			c.Rect(0, 0, 256, 16, CHudBg)
			hudWide(c, st, Font8, 0, false, 8)
			return c.Image(tint(th, near(six)))
		},
	})

	// The NES.
	nes := append([]uint32(nil), pal.NES[:]...)
	for _, n := range []int{0x0D, 0x0E, 0x1D, 0x1E, 0x2E, 0x3E, 0x1F, 0x2F, 0x3F} {
		nes[n] = nes[0x0F] // the blacks: one will do
	}
	nv := road.NewView(256, 112, 115, 1.15, true)
	add(&Machine{
		Name: "nes", Title: "Nintendo Entertainment System", W: 256, H: 224, Aspect: 8.0 / 7, FPS: 60,
		Note: "A straight road in the name table, two rows of it for each line of the far road; a timed loop under the words picks the row and the slide for every line. " +
			"The road's grey is the one colour all four palettes share, so it has one shade; the ground and the kerbs have two. " +
			"Cars are sprites, eight to a line, in a livery and black (the player's own has white too).",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			if th.Name == "day" { // the nearest of its blues are violets
				day := *th
				day.RGB[CSky1], day.RGB[CSky3], day.RGB[CFar2] = 0x64B0FF, 0xC0DFFF, 0x007C8D
				th = &day
			}
			c := NewCanvas(256, 224)
			sc := Build(nv, st, 223, 0)
			sc.Backdrop(c, BackOpts{Top: 24, Bands: 1, Hills: 22, Layers: 1, Clouds: true, Flat: 88, Step: 1})
			for n, cl := range c.Pix { // the sky's two palettes meet on a line of blocks
				if cl == CSky1 {
					c.Pix[n] = CSky3
					if n/256 < 64 {
						c.Pix[n] = CSky1
					}
				} else if cl == CFar {
					c.Pix[n] = CFar2
				}
			}
			sc.Road(c, RoadOpts{Bands: 2, Kerb: 0.11, Dash: 0.04, Chequer: true})
			draws := sc.Draws(SpriteOpts{Aspect: 8.0 / 7, Things: true, Keep: 2, KeepMe: 3, KeepT: 2})
			lineLimit(draws, 224, 8, func(d *Draw) int { return (d.Sp.W + 7) / 8 })
			for _, d := range draws {
				c.Put(d.Sp, d.X, d.Y)
			}
			c.Rect(0, 0, 256, 24, CSky1)
			hudWide(c, st, Font8, 4, false, 9)
			return c.Image(tint(th, near(nes)))
		},
	})

	// The Apple IIgs.
	gv := road.NewView(320, 100, 144, 1.15, true)
	add(&Machine{
		Name: "a2gs", Title: "Apple IIgs", W: 320, H: 200, Aspect: 5.0 / 6, FPS: 30,
		Note: "Super Hi-Res in fill mode: a line of road is five dots, and the chip fills between them. A palette a line gives each band its shades. " +
			"Cars and signs are drawn by the program in sixteen colours.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(320, 200)
			sc := Build(gv, st, 199, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 4, Hills: 30, Layers: 2, Clouds: true, Sun: th.Name == "dusk", Flat: 100})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Line: 0.035, Dash: 0.035, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 5.0 / 6, Shadow: true, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font8, 1, true, 9)
			img := c.Image(tint(th, pal.Four4))
			shade(img, c, th, 0, 100, 12, pal.Four4)
			return img
		},
	})
}
