package look

import (
	"image"
	"sort"
)

// Machine is one machine's screen and how its client fills it.
type Machine struct {
	Name   string  // the preset's name
	Title  string  // the machines it is
	Note   string  // what the picture is made of, and what it cannot do
	W, H   int     // the screen, its own pixels
	Aspect float64 // a pixel's width over its height on the tube
	FPS    int     // how often a second the road is drawn again
	Draw   func(st *State) *image.RGBA
}

var machines = map[string]*Machine{}

func add(m *Machine) { machines[m.Name] = m }

// ByName is the machine of that preset, or nil.
func ByName(name string) *Machine { return machines[name] }

// Names is every preset, in the order the sheets go.
func Names() []string {
	var out []string
	for name := range machines {
		out = append(out, name)
	}
	sort.Slice(out, func(a, b int) bool { return order(out[a]) < order(out[b]) })
	return out
}

var sheetOrder = []string{"atari", "vcs", "a78", "sms", "nes", "a2gs", "vga", "pcjr", "cga", "a2dhgr", "a2hgr",
	"coco3", "coco2", "zx", "tms", "astro", "chf", "studio2", "arcadia", "intv", "osi", "osi48", "h19", "o2"}

func order(name string) int {
	for n, have := range sheetOrder {
		if have == name {
			return n
		}
	}
	return len(sheetOrder)
}

// tint is rgb's colours put through quant: a theme as a machine with a
// palette of its own to choose from shows it.
func tint(th *Theme, quant func(uint32) uint32) *[NClasses]uint32 {
	out := th.RGB
	for n := range out {
		out[n] = quant(out[n])
	}
	return &out
}

// shade paints the sky's lines in `steps` shades through the theme's four,
// top to horizon, in place of the four classes.
func shade(img *image.RGBA, c *Canvas, th *Theme, top, flat, steps int, quant func(uint32) uint32) {
	for y := top; y < c.H; y++ {
		step := min(steps-1, max(0, (y-top)*steps/max(1, flat)))
		at := step * 3 * 256 / max(1, steps-1) // 0 to 768 through the four
		k := min(2, at/256)
		a, b, f := th.RGB[CSky0+uint8(k)], th.RGB[CSky0+uint8(k)+1], at-k*256
		mix := func(shift uint) uint32 {
			p, q := int(a>>shift&255), int(b>>shift&255)
			return uint32(p+(q-p)*f/256) << shift
		}
		v := quant(mix(16) | mix(8) | mix(0))
		for x := 0; x < c.W; x++ {
			if cl := c.Pix[y*c.W+x]; cl >= CSky0 && cl <= CSky3 {
				n := (y*c.W + x) * 4
				img.Pix[n], img.Pix[n+1], img.Pix[n+2] = uint8(v>>16), uint8(v>>8), uint8(v)
			}
		}
	}
}
