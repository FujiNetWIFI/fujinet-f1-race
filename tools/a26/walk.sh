#!/usr/bin/env bash
# walk.sh OUTDIR TOKENS -- rig.sh, then every pair of pictures NAMEa NAMEb
# (two frames running) put together and the lot on a sheet, OUTDIR/sheet.png;
# and the frames that were not 262 lines.
cd "$(dirname "$0")/../.."
O=$1; rm -f "$O"/*.ppm "$O/sheet.png"
tools/a26/rig.sh "$@"
grep -ao 'LINES [0-9]*: [0-9]* frames\|MEM.*' "$O/probe.txt"
python3 - "$O" <<'PY'
import glob, sys
from PIL import Image, ImageChops
o = sys.argv[1]
ims = []
for a in sorted(glob.glob(o + "/*a.ppm")):
    x, y = Image.open(a).convert("RGB"), Image.open(a[:-5] + "b.ppm").convert("RGB")
    ims.append(ImageChops.lighter(x, y).resize((480, 342)))
w = 4
sheet = Image.new("RGB", (w * 486, ((len(ims) + w - 1) // w) * 348), (60, 60, 60))
for i, im in enumerate(ims):
    sheet.paste(im, (i % w * 486, i // w * 348))
sheet.save(o + "/sheet.png")
PY
