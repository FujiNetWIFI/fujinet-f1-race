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
