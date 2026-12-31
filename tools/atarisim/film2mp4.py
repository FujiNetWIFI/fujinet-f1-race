#!/usr/bin/env python3
"""film2mp4.py FILM OUT.mp4 [WAV] [FPS] -- asim's `film` (a frame after
another, 384x240 colour indices; palette.bin beside it) as a video, twice
the size, with the `wav` recorded over the same frames if one is given.
FPS: 60 (59.92), or 50 for a PAL machine's."""
import os
import subprocess
import sys

film, out = sys.argv[1], sys.argv[2]
wav = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else None
fps = sys.argv[4] if len(sys.argv) > 4 else "59.92"
pal = open(os.path.join(os.path.dirname(os.path.abspath(film)), "palette.bin"), "rb").read()
lut = [pal[c * 3:c * 3 + 3] for c in range(256)]
cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "336x224", "-r", fps, "-i", "-"]
if wav:
    cmd += ["-i", wav]
cmd += ["-vf", "scale=672:448:flags=neighbor", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18"]
if wav:
    cmd += ["-c:a", "aac", "-b:a", "128k", "-shortest"]
cmd.append(out)
p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
with open(film, "rb") as f:
    while True:
        d = f.read(384 * 240)
        if len(d) < 384 * 240:
            break
        p.stdin.write(b"".join(b"".join(lut[c] for c in d[y * 384 + 24:y * 384 + 360]) for y in range(8, 232)))
p.stdin.close()
sys.exit(p.wait())
