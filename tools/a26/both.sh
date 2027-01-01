#!/usr/bin/env bash
# both.sh -- the rigs' image (no link) and the live one, side by side
cd "$(dirname "$0")/../.."
( LINKED= tools/a26/spike.sh > build/a26-b1.log 2>&1 ) & ( LINKED=1 OUT=build/a26-live tools/a26/spike.sh > build/a26-b2.log 2>&1 ) & wait
grep -h 'error\|past' build/a26-b1.log build/a26-b2.log && exit 1
grep -h 'bytes$' build/a26-b1.log build/a26-b2.log
