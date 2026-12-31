#!/bin/bash
# Draws docs/look: every preset's sheet, the three contact sheets, the
# circuits' maps, a clip a preset (needs ffmpeg) and index.html.
#   tools/look.sh [seconds of clip, 0 for none] [presets, comma separated]
set -e
cd "$(dirname "$0")/../server"
out=../docs/look
secs=${1:-9}
only=${2:+-m $2}
mkdir -p ../build
go build -o ../build/refview ./cmd/refview
../build/refview -out $out -maps $only >/dev/null
../build/refview -out $out -contact 1 -as all-day
../build/refview -out $out -track 1 -contact 3 -as all-desert
../build/refview -out $out -track 2 -contact 2 -as all-dusk
if [ "$secs" != 0 ]; then
	for name in $(../build/refview -out $out -names $only); do
		rate=$(../build/refview -out $out -rate $name)
		../build/refview -out $out -m $name -clips $((secs * rate)) >/dev/null
		ffmpeg -loglevel error -y -framerate $rate -i $out/clip-$name/%04d.png \
			-vf "scale=trunc(iw/2)*2:trunc(ih/2)*2:flags=neighbor" -c:v libx264 -pix_fmt yuv420p -crf 20 $out/$name.mp4
		rm -r $out/clip-$name
	done
fi
../build/refview -out $out -index
