package look

import (
	"image"
	"image/draw"

	"fujif1/internal/pal"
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
