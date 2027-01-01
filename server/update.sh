#!/bin/sh
# update.sh -- puts a newer FujiNet F1 Racer server, or a newer unit (another
# machine's client for the Lobby), on this host, and starts it again. Run as
# root, from the folder that has f1d, f1d.service and SHA256SUMS beside it:
#
#     ssh -t tschak@fujinet.online sudo sh fujinet-f1-race/update.sh
#
# The server is stopped and started: whoever is in a room is put out of it
# (their games come back to the room list). install.sh is for a host that
# has none yet.
set -e
here=$(cd "$(dirname "$0")" && pwd)
port=9918
if [ "$(id -u)" != 0 ]; then
    echo "run it with sudo: sudo sh $0" >&2
    exit 1
fi
( cd "$here" && sha256sum -c SHA256SUMS )
if ! cmp -s "$here/f1d" /srv/fujinet-f1-race/f1d; then
    install -m 755 "$here/f1d" /srv/fujinet-f1-race/f1d.new
    mv /srv/fujinet-f1-race/f1d.new /srv/fujinet-f1-race/f1d
    echo "f1d: the new one is in"
fi
install -m 644 "$here/f1d.service" /etc/systemd/system/f1d.service
systemctl daemon-reload
systemctl restart f1d
sleep 2
systemctl --no-pager --lines 6 status f1d || true
if ss -ltn | grep -q ":$port "; then
    echo "f1d is up on :$port"
else
    echo "f1d is NOT listening on :$port" >&2
    exit 1
fi
