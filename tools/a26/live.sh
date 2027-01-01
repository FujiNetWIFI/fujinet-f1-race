#!/usr/bin/env bash
# live.sh OUTDIR TOKEN... -- rig.sh, then what matters of the probe's words.
cd "$(dirname "$0")/../.."
tools/a26/rig.sh "$@"
grep -o 'LINES [0-9]*: [0-9]* frames\|MEM.*\|ODD [0-9]* lines, frame [0-9]*' "$1/probe.txt" | tail -n 60
