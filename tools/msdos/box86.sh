#!/usr/bin/env bash
# box86.sh DIR VM SETTINGS PROGRAM FILES... -- a program run by itself in
# 86Box, which keeps a real PC's time (MAME's 8088 runs too fast to time
# anything), headless: DOS's floppy with the program and its files on it,
# ended when A:\DONE.TXT is there or after SECS (240). SUM.BIN is copied
# back to DIR. VM is the 86Box machine whose settings are taken; SETTINGS
# are over them: "Section|key = value" parted by ';' (an empty value drops
# the key). (From FujiNet Golf's tools/dosrig/86box.sh.)
set -euo pipefail
W=$1 VM=$2 SET=$3 EXE=$4; shift 4
BOOT=${BOOT:-$HOME/Vintage/IBM 5160 PCXT/fn-dos21.img}
P=$(basename "${EXE%.exe}" | tr a-z A-Z)
cp "$BOOT" "$W/boot.img"
for f in CONFIG.SYS DONE.TXT SUM.BIN; do mdel -i "$W/boot.img" ::$f 2> /dev/null || true; done
printf '@ECHO OFF\r\n%s\r\n' "$P" > "$W/autoexec.bat"
mcopy -o -i "$W/boot.img" "$W/autoexec.bat" ::AUTOEXEC.BAT
mcopy -o -i "$W/boot.img" "$EXE" "::$P.EXE"
for f in "$@"; do mcopy -o -i "$W/boot.img" "$f" "::$(basename "$f")"; done
rm -rf "$W/vm"; mkdir -p "$W/vm"
if [ -d "$VM/nvr" ]; then cp -a "$VM/nvr" "$W/vm/"; fi
CFG=$VM/86box.cfg; [ -f "$CFG" ] || CFG=$VM/86Box.cfg
python3 - "$CFG" "$W/vm/86box.cfg" "$(realpath "$W/boot.img")" "$SET" <<'PY'
import re, sys
sets = {}
for item in sys.argv[4].split(";"):
    if "|" in item:
        s, kv = item.split("|", 1)
        k, _, v = kv.partition("=")
        sets.setdefault(s.strip(), {})[k.strip()] = v.strip()
secs, cur = [], None
for line in open(sys.argv[1]).read().splitlines():
    m = re.match(r"\[(.*)\]", line)
    if m:
        cur = (m.group(1), {})
        secs.append(cur)
    elif cur and "=" in line:
        k, _, v = line.partition("=")
        k = k.strip()
        # no disks but ours, no window, no FujiNet
        if re.match(r"fdd_0\d_fn|vid_renderer|hdd_|hdc|serial\d_(device|passthrough)", k):
            continue
        cur[1][k] = v.strip()
names = [s for s, _ in secs]
for s in list(sets) + ["General", "Floppy and CD-ROM drives"]:
    if s not in names:
        secs.append((s, {}))
        names.append(s)
for s, kv in secs:
    kv.update(sets.get(s, {}))
    if s == "General":
        kv["vid_renderer"] = "qt_software"
    if s == "Floppy and CD-ROM drives":
        kv["fdd_01_fn"] = sys.argv[3]
open(sys.argv[2], "w").write("".join("[%s]\n%s\n" % (s, "".join("%s = %s\n" % i for i in kv.items() if i[1])) for s, kv in secs))
PY
( unset WAYLAND_DISPLAY DISPLAY; QT_QPA_PLATFORM=offscreen exec 86Box -N -P "$W/vm" > "$W/86box.log" 2>&1 ) &
pid=$!
trap 'kill -KILL $pid 2> /dev/null || true' EXIT
for ((n = 0; n < ${SECS:-240}; n += 3)); do
    sleep 3
    kill -0 $pid 2> /dev/null || break
    if mdir -i "$W/boot.img" ::DONE.TXT > /dev/null 2>&1; then break; fi
done
sleep 1
mcopy -o -n -i "$W/boot.img" ::SUM.BIN "$W/SUM.BIN"
