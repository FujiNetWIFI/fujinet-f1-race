// Package look draws the race the way each machine's client would: the
// same road (package road), painted within that machine's means. It is the
// reference the clients are held to, and what the editor previews with.
package look

// A picture is made first of classes: what each pixel is. A machine then
// gives every class the nearest thing it has.
const (
	CNone uint8 = iota // nothing (clear, in a sprite)
	CSky0              // the sky, top band
	CSky1
	CSky2
	CSky3 // the sky at the horizon
	CCloud
	CFar  // the far hills
	CFar2 // the nearer ones
	CSun
	CGrassA
	CGrassB
	CKerbA // red
	CKerbB // white
	CRoadA
	CRoadB
	CLine   // paint
	CTyre   // black
	CDark   // dark grey: a car's works, a sign's back
	CWing   // a car's second colour
	CHelmet // white
	CLight  // red
	CShadow
	CPost // grey
	CText // a sign's letters
	CLeaf
	CLeaf2
	CTrunk
	CBoardY // a sign's face: yellow, blue, white
	CBoardB
	CBoardW
	CHudBg
	CHudFg
	CHudHi
	CHudDim
	CBody    // the eight liveries: CBody + n
	NClasses = CBody + 8
)

// Theme is the colours a track is seen in, as one would want them.
type Theme struct {
	Name string
	RGB  [NClasses]uint32
}

// Liveries are the eight cars' colours, and each one's second.
var Liveries = [8]uint32{0xE02828, 0x2868E8, 0xF0D020, 0x28B048, 0xF08020, 0xF0F0F0, 0xA848D8, 0x20C0D0}
var Wings = [8]uint32{0xF0F0F0, 0xF0F0F0, 0x202020, 0xF0F0F0, 0x202020, 0xE02828, 0xF0F0F0, 0x202020}

func base() (rgb [NClasses]uint32) {
	rgb[CCloud], rgb[CLine], rgb[CTyre], rgb[CDark] = 0xF8F8F8, 0xF4F4F4, 0x101010, 0x404040
	rgb[CWing], rgb[CHelmet], rgb[CLight], rgb[CShadow] = 0xF0F0F0, 0xF8F8F8, 0xFF3030, 0x404448
	rgb[CPost], rgb[CText], rgb[CTrunk] = 0x989898, 0x101010, 0x6B4A20
	rgb[CBoardY], rgb[CBoardB], rgb[CBoardW] = 0xF0D020, 0x2858D8, 0xF0F0F0
	rgb[CHudBg], rgb[CHudFg], rgb[CHudHi], rgb[CHudDim] = 0x000000, 0xF8F8F8, 0xF0D020, 0x909090
	rgb[CKerbA], rgb[CKerbB] = 0xD82020, 0xF0F0F0
	for n, c := range Liveries {
		rgb[int(CBody)+n] = c
	}
	return
}

// Themes by name.
var Themes = map[string]*Theme{
	"day": func() *Theme {
		t := &Theme{Name: "day", RGB: base()}
		t.RGB[CSky0], t.RGB[CSky1], t.RGB[CSky2], t.RGB[CSky3] = 0x2868D8, 0x4888E8, 0x70A8F0, 0xA0C8F8
		t.RGB[CFar], t.RGB[CFar2], t.RGB[CSun] = 0x7898C8, 0x3C7850, 0xFFF080
		t.RGB[CGrassA], t.RGB[CGrassB] = 0x30A038, 0x268830
		t.RGB[CRoadA], t.RGB[CRoadB] = 0x787878, 0x6C6C6C
		t.RGB[CLeaf], t.RGB[CLeaf2] = 0x1F7A2E, 0x145A20
		return t
	}(),
	"dusk": func() *Theme {
		t := &Theme{Name: "dusk", RGB: base()}
		t.RGB[CSky0], t.RGB[CSky1], t.RGB[CSky2], t.RGB[CSky3] = 0x282868, 0x703878, 0xD05848, 0xF8A040
		t.RGB[CFar], t.RGB[CFar2], t.RGB[CSun] = 0x503060, 0x281838, 0xFFE070
		t.RGB[CGrassA], t.RGB[CGrassB] = 0x286830, 0x205828
		t.RGB[CRoadA], t.RGB[CRoadB] = 0x606068, 0x54545C
		t.RGB[CLeaf], t.RGB[CLeaf2] = 0x184828, 0x103018
		t.RGB[CCloud] = 0xF8B8A0
		return t
	}(),
	"desert": func() *Theme {
		t := &Theme{Name: "desert", RGB: base()}
		t.RGB[CSky0], t.RGB[CSky1], t.RGB[CSky2], t.RGB[CSky3] = 0x3080D0, 0x58A0E0, 0x88C0E8, 0xC0E0F0
		t.RGB[CFar], t.RGB[CFar2], t.RGB[CSun] = 0xC88858, 0xA05830, 0xFFF8C0
		t.RGB[CGrassA], t.RGB[CGrassB] = 0xD8B060, 0xC8A050
		t.RGB[CRoadA], t.RGB[CRoadB] = 0x686868, 0x5C5C5C
		t.RGB[CLeaf], t.RGB[CLeaf2] = 0x508030, 0x386020
		return t
	}(),
}

// ThemeOf is a track's theme, the day's if it names none we have.
func ThemeOf(name string) *Theme {
	if t, ok := Themes[name]; ok {
		return t
	}
	return Themes["day"]
}
