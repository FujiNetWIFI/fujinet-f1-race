#!/usr/bin/env python3
"""checkpoint2.py DIR -- a page for looking at checkpoint 2's materials
(tools/atarisim/materials.sh, tools/a52sim/materials.sh put them in
DIR/atari, DIR/atari48, DIR/atari5200): every screen, the clips, the
sound. DIR/index.html; it is opened from the disk."""
import html
import os
import sys

root = sys.argv[1]
names = {"atari": "Atari 64K XL/XE", "atari48": "Atari 48K 400/800", "atari5200": "Atari 5200"}
out = ["<!DOCTYPE html>", "<html lang=en><head><meta charset=utf-8>",
       "<title>FujiNet F1 Racer: checkpoint 2</title>",
       '<meta name="claude:search" content="Screens, video clips and sound from FujiNet F1 Racer, a behind-the-car '
       'racing game for retro computers, running on the Atari 8-bit computers and the Atari 5200. A reader looks through '
       'the title, lobby, qualifying and race screens of each build, plays the clips, and reads the controls and the '
       'test results. A dark page of pixel-art screenshots in a grid, with two tables.">',
       '<meta name="viewport" content="width=device-width, initial-scale=1">',
       "<style>body{font:15px/1.4 system-ui,sans-serif;margin:2em;background:#16181c;color:#e6e6e6}"
       "h1,h2{font-weight:600}figure{display:inline-block;margin:0 12px 16px 0;vertical-align:top}"
       "figcaption{font-size:13px;color:#aab}img,video{display:block;image-rendering:pixelated;width:448px;border:1px solid #333}"
       "audio{width:448px}table{border-collapse:collapse;margin:0 0 1em}td,th{border:1px solid #444;padding:3px 9px;text-align:left}"
       "p,li{max-width:70ch}img,video,audio{max-width:100%}figure{max-width:100%}table{display:block;overflow-x:auto}</style></head><body>",
       "<h1>FujiNet F1 Racer: the Atari 800 and 5200 clients</h1>"]
notes = os.path.join(root, "notes.html")       # (what was run, the controls: written by hand)
if os.path.exists(notes):
    out.append(open(notes).read())
for d, title in names.items():
    p = os.path.join(root, d)
    if not os.path.isdir(p):
        continue
    out.append("<h2>%s</h2>" % html.escape(title))
    files = sorted(os.listdir(p))
    for f in files:
        if f.endswith(".mp4"):
            out.append('<figure><video controls src="%s/%s"></video><figcaption>%s</figcaption></figure>' % (d, f, html.escape(f[:-4])))
    for f in files:
        if f.endswith(".wav"):
            out.append('<figure><audio controls src="%s/%s"></audio><figcaption>%s (sound alone)</figcaption></figure>' % (d, f, html.escape(f[:-4])))
    out.append("<br>")
    for f in files:
        if f.endswith(".png"):
            out.append('<figure><img src="%s/%s"><figcaption>%s</figcaption></figure>' % (d, f, html.escape(f[:-4])))
out.append("</body></html>")
open(os.path.join(root, "index.html"), "w").write("\n".join(out) + "\n")
print(os.path.join(root, "index.html"))
