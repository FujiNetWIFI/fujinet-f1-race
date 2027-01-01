#!/bin/sh
# install.sh -- puts the FujiNet F1 Racer server on this host. Run as root,
# from the folder that has f1d, f1d.service and SHA256SUMS beside it:
#
#     ssh -t tschak@fujinet.online sudo sh fujinet-f1-race/install.sh
#
# It installs f1d (built beforehand: CGO_ENABLED=0 go build -trimpath
# ./cmd/f1d) and its unit, opens TCP 9918 in ufw when ufw is on, and enables
# and starts the service, which lists the game in the Lobby. It never
# restarts one already running.
set -e
here=$(cd "$(dirname "$0")" && pwd)
port=9918
if [ "$(id -u)" != 0 ]; then
    echo "run it with sudo: sudo sh $0" >&2
    exit 1
fi
( cd "$here" && sha256sum -c SHA256SUMS )
mkdir -p /srv/fujinet-f1-race
install -m 755 "$here/f1d" /srv/fujinet-f1-race/f1d
install -m 644 "$here/f1d.service" /etc/systemd/system/f1d.service
if ufw status | grep -q "^Status: active"; then
    ufw allow "$port"/tcp comment "FujiNet F1 Racer"
fi
systemctl daemon-reload
systemctl enable --now f1d
sleep 2
systemctl --no-pager --lines 6 status f1d || true
if ss -ltn | grep -q ":$port "; then
    echo "f1d is up on :$port"
else
    echo "f1d is NOT listening on :$port" >&2
    exit 1
fi
