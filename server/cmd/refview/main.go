// refview draws what each machine's client would show: a sheet of four
// moments of a race for every preset, the circuits' maps, and short clips.
//
//	refview -out ../docs/look [-m vga,atari] [-track N] [-clips]
package main

import (
	"flag"
	"fmt"
	"image"
	"image/color"
	"image/draw"
	"image/png"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func main() {
	out := flag.String("out", "../docs/look", "where the pictures go")
	only := flag.String("m", "", "presets, comma separated (all if empty)")
	which := flag.Int("track", 0, "the circuit the sheets are of")
	maps := flag.Bool("maps", false, "the circuits' maps and their runs too")
	clips := flag.Int("clips", 0, "frames of clip a preset (0: none), written as PNGs for ffmpeg")
	contact := flag.Int("contact", -1, "one sheet of every preset at this moment (0 to 3) instead")
	as := flag.String("as", "", "the contact sheet's file name (all-N if empty)")
	index := flag.Bool("index", false, "write index.html for what is in -out instead")
	list := flag.Bool("names", false, "print the presets' names instead")
	rate := flag.String("rate", "", "print how many frames a second this preset's clip is instead")
	flag.Parse()
	if *rate != "" {
		fmt.Println(60 / (60 / look.ByName(*rate).FPS))
		return
	}
	all, err := tracks.All()
	check(err)
	check(os.MkdirAll(*out, 0o755))
	if *maps {
		for _, t := range all {
			name := strings.ToLower(strings.ReplaceAll(t.Name, " ", "-"))
			save(filepath.Join(*out, "map-"+name+".png"), mapOf(t))
			fmt.Printf("%s: %d m, %d slices, %d runs, %d things\n", t.Name, t.Metres(), t.Slices, len(t.Segs), len(t.Things))
			for _, s := range t.Segs {
				fmt.Printf(" %dx%+d/%+d", s.Len, s.Curve, s.Hill)
			}
			fmt.Println()
		}
	}
	t := all[*which]
	names := look.Names()
	if *only != "" {
		names = strings.Split(*only, ",")
	}
	if *list {
		fmt.Println(strings.Join(names, " "))
		return
	}
	if *index {
		check(os.WriteFile(filepath.Join(*out, "index.html"), []byte(page(names, all, *out)), 0o644))
		return
	}
	if *contact >= 0 {
		name := *as
		if name == "" {
			name = fmt.Sprintf("all-%d", *contact)
		}
		save(filepath.Join(*out, name+".png"), all4(names, t, *contact))
		return
	}
	for _, name := range names {
		m := look.ByName(name)
		if m == nil {
			check(fmt.Errorf("no preset %q", name))
		}
		save(filepath.Join(*out, name+".png"), sheet(m, t))
		if *clips > 0 {
			dir := filepath.Join(*out, "clip-"+name)
			check(os.MkdirAll(dir, 0o755))
			for n, st := range drive(t, *clips, m.FPS) {
				save(filepath.Join(dir, fmt.Sprintf("%04d.png", n)), scale(m.Draw(st), m.Aspect, 644, 484))
			}
			continue
		}
		fmt.Println(name)
	}
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "refview:", err)
		os.Exit(1)
	}
}

func save(name string, img image.Image) {
	f, err := os.Create(name)
	check(err)
	check(png.Encode(f, img))
	check(f.Close())
}

// scale is img as a tube shows it: each pixel about `aspect` times as wide
// as it is tall, both a whole number of the picture's, as large as fits a
// box of wide by tall.
func scale(img *image.RGBA, aspect float64, wide, tall int) *image.RGBA {
	b := img.Bounds()
	kx, ky := 0, 0
	for y := 1; y <= 16; y++ {
		x := max(1, int(aspect*float64(y)+0.5))
		if b.Dx()*x <= wide && b.Dy()*y <= tall {
			kx, ky = x, y
		}
	}
	if kx == 0 { // too large for the box at any whole number: made smaller
		f := min(float64(wide)/(float64(b.Dx())*aspect), float64(tall)/float64(b.Dy()))
		w, h := int(float64(b.Dx())*aspect*f), int(float64(b.Dy())*f)
		out := image.NewRGBA(image.Rect(0, 0, w, h))
		for y := 0; y < h; y++ {
			for x := 0; x < w; x++ {
				out.SetRGBA(x, y, img.RGBAAt(b.Min.X+x*b.Dx()/w, b.Min.Y+y*b.Dy()/h))
			}
		}
		return out
	}
	out := image.NewRGBA(image.Rect(0, 0, b.Dx()*kx, b.Dy()*ky))
	for y := 0; y < b.Dy()*ky; y++ {
		for x := 0; x < b.Dx()*kx; x++ {
			out.SetRGBA(x, y, img.RGBAAt(b.Min.X+x/kx, b.Min.Y+y/ky))
		}
	}
	return out
}

// words draws s on img at (x, y), each dot k pixels.
func words(img *image.RGBA, x, y, k int, s string, c color.RGBA) {
	cv := look.NewCanvas(len(s)*8, 8)
	cv.Text(look.Font8, 0, 0, s, look.CHudFg, look.CNone, 1, 1)
	for j := 0; j < 8; j++ {
		for i := 0; i < cv.W; i++ {
			if cv.At(i, j) != look.CNone {
				draw.Draw(img, image.Rect(x+i*k, y+j*k, x+(i+1)*k, y+(j+1)*k), image.NewUniform(c), image.Point{}, draw.Src)
			}
		}
	}
}

// sheet is four moments on machine m.
func sheet(m *look.Machine, t *track.Track) *image.RGBA {
	const cellW, cellH, pad, head = 644, 484, 12, 76
	img := image.NewRGBA(image.Rect(0, 0, 2*cellW+3*pad, head+2*cellH+3*pad))
	draw.Draw(img, img.Bounds(), image.NewUniform(color.RGBA{24, 24, 28, 255}), image.Point{}, draw.Src)
	words(img, pad, 10, 2, strings.ToUpper(m.Title), color.RGBA{255, 255, 255, 255})
	size := fmt.Sprintf("%dx%d  %d FPS", m.W, m.H, m.FPS)
	words(img, img.Bounds().Dx()-pad-len(size)*16, 10, 2, strings.ToUpper(size), color.RGBA{240, 208, 32, 255})
	line, row := "", 0
	flush := func() {
		words(img, pad, 34+row*10, 1, strings.ToUpper(line), color.RGBA{176, 176, 184, 255})
		line, row = "", row+1
	}
	for _, word := range strings.Fields(m.Note) {
		if len(line)+len(word)+1 > (img.Bounds().Dx()-2*pad)/8 {
			flush()
		}
		if line != "" {
			line += " "
		}
		line += word
	}
	flush()
	for n, st := range moments(t) {
		pic := scale(m.Draw(st), m.Aspect, cellW, cellH)
		x := pad + n%2*(cellW+pad) + (cellW-pic.Bounds().Dx())/2
		y := head + pad + n/2*(cellH+pad) + (cellH-pic.Bounds().Dy())/2
		draw.Draw(img, pic.Bounds().Add(image.Pt(x, y)), pic, image.Point{}, draw.Src)
	}
	return img
}

// mapOf is a circuit from above: the bends in warmer colours the sharper
// they are, the line a white bar.
func mapOf(t *track.Track) *image.RGBA {
	minX, minY, maxX, maxY := 1e9, 1e9, -1e9, -1e9
	for _, p := range t.Line {
		minX, minY, maxX, maxY = min(minX, p.X), min(minY, p.Y), max(maxX, p.X), max(maxY, p.Y)
	}
	const size, edge = 640, 40
	k := float64(size-2*edge) / max(maxX-minX, maxY-minY)
	img := image.NewRGBA(image.Rect(0, 0, size, size))
	draw.Draw(img, img.Bounds(), image.NewUniform(color.RGBA{40, 110, 48, 255}), image.Point{}, draw.Src)
	dot := func(x, y float64, r int, c color.RGBA) {
		cx, cy := int((x-minX)*k)+edge, int((y-minY)*k)+edge
		for j := -r; j <= r; j++ {
			for i := -r; i <= r; i++ {
				if i*i+j*j <= r*r {
					img.SetRGBA(cx+i, cy+j, c)
				}
			}
		}
	}
	for s, p := range t.Line {
		q := t.Line[(s+1)%t.Slices]
		bend := t.Curve(s)
		if bend < 0 {
			bend = -bend
		}
		c := color.RGBA{uint8(110 + 20*bend), uint8(110 - 8*bend), uint8(110 - 8*bend), 255}
		if h := t.Hill(s); h > 0 {
			c.B = 220
		} else if h < 0 {
			c.G = 200
		}
		for u := 0.0; u < 1; u += 0.1 {
			dot(p.X+(q.X-p.X)*u, p.Y+(q.Y-p.Y)*u, 4, c)
		}
	}
	dot(t.Line[0].X, t.Line[0].Y, 7, color.RGBA{255, 255, 255, 255})
	dot(t.Line[3].X, t.Line[3].Y, 4, color.RGBA{255, 220, 0, 255})
	words(img, 8, 8, 2, fmt.Sprintf("%s  %d M", t.Name, t.Metres()), color.RGBA{255, 255, 255, 255})
	return img
}

// all4 is moment `which` on every preset, small, four to a row.
func all4(names []string, t *track.Track, which int) *image.RGBA {
	const cellW, cellH, pad = 372, 300, 8
	rowsN := (len(names) + 3) / 4
	img := image.NewRGBA(image.Rect(0, 0, 4*cellW+5*pad, rowsN*(cellH+pad)+pad))
	draw.Draw(img, img.Bounds(), image.NewUniform(color.RGBA{24, 24, 28, 255}), image.Point{}, draw.Src)
	for n, name := range names {
		m := look.ByName(name)
		if m == nil {
			check(fmt.Errorf("no preset %q", name))
		}
		pic := scale(m.Draw(moments(t)[which]), m.Aspect, cellW, cellH-20)
		x := pad + n%4*(cellW+pad)
		y := pad + n/4*(cellH+pad)
		words(img, x, y, 1, strings.ToUpper(name+": "+m.Title), color.RGBA{255, 255, 255, 255})
		draw.Draw(img, pic.Bounds().Add(image.Pt(x+(cellW-pic.Bounds().Dx())/2, y+14)), pic, image.Point{}, draw.Src)
	}
	return img
}

// page is a page of every preset's sheet and clip.
func page(names []string, all []*track.Track, dir string) string {
	var b strings.Builder
	b.WriteString(`<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>FujiNet F1 Racer: the look</title>
<meta name="claude:search" content="The look of FujiNet F1 Racer, machine by machine. Each section is a sheet of four moments of a race as one vintage computer or console would draw it, with a short clip under it; overview sheets and the circuits' maps come first and last. A dark page of pixel-art screenshots to scroll through: a review sheet for a retro racing game.">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>body{background:#18181c;color:#ddd;font:15px/1.5 system-ui,sans-serif;margin:24px auto;max-width:1340px;padding:0 16px}
h1,h2{color:#fff;font-weight:600}h2{margin-top:48px;border-top:1px solid #333;padding-top:20px}
img,video{max-width:100%;height:auto;image-rendering:pixelated;background:#000}
p.note{color:#aab;max-width:70em}nav a{color:#f0d020;margin-right:12px;white-space:nowrap}</style></head><body>
<h1>FujiNet F1 Racer: the look, machine by machine</h1>
<p class="note">Each sheet is four moments of a race as that machine's client would draw them: the grid, a straight, the sharpest bend, and a rise or the other bend.
Every picture is made by the reference renderer from the same road, within that machine's means; the clip under it is a start and half a lap at the rate that machine redraws its road.
These are the starting points: each port begins by settling its own sheet.</p><nav>`)
	for _, name := range names {
		fmt.Fprintf(&b, `<a href="#%s">%s</a>`, name, name)
	}
	b.WriteString(`</nav><h2>All of them, one moment</h2><p><img src="all-day.png" alt="every machine on a straight"></p>
<p><img src="all-desert.png" alt="every machine on the desert circuit"></p><p><img src="all-dusk.png" alt="every machine at dusk"></p>`)
	for _, name := range names {
		m := look.ByName(name)
		fmt.Fprintf(&b, `<h2 id="%s">%s</h2><p class="note">%s</p><p><img src="%s.png" alt="%s"></p>`, name, m.Title, m.Note, name, m.Title)
		if _, err := os.Stat(filepath.Join(dir, name+".mp4")); err == nil {
			fmt.Fprintf(&b, `<p><video src="%s.mp4" controls loop muted playsinline></video></p>`, name)
		}
	}
	b.WriteString(`<h2>The circuits</h2>`)
	for _, t := range all {
		name := strings.ToLower(strings.ReplaceAll(t.Name, " ", "-"))
		fmt.Fprintf(&b, `<p><img src="map-%s.png" alt="%s" width="480"></p>`, name, t.Name)
	}
	b.WriteString(`</body></html>`)
	return b.String()
}
