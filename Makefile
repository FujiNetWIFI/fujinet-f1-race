# FujiNet F1 Racer

.PHONY: test f1d web look run vet editor-test

test:
	cd server && go vet ./... && go test ./...

vet:
	cd server && gofmt -l . && go vet ./...

# the renderer for the browser: what the editor and the viewer drive with
web:
	cd server && GOOS=js GOARCH=wasm go build -ldflags="-s -w" -o internal/web/static/f1.wasm ./cmd/f1wasm
	cp "$$(cd server && go env GOROOT)/lib/wasm/wasm_exec.js" server/internal/web/static/

f1d: web
	mkdir -p build
	cd server && go build -o ../build/f1d ./cmd/f1d && go build -o ../build/f1bot ./cmd/f1bot && go build -o ../build/refview ./cmd/refview

# every machine's sheet, the contact sheets, the maps, the clips, the page
look:
	tools/look.sh 10

# a server of our own and three players that are not people
run: f1d
	build/f1d -stream 127.0.0.1:9918 & pid=$$!; sleep 1; \
	build/f1bot -addr 127.0.0.1:9918 -room dev1 -n 3 -laps 2; kill $$pid

# the editor and the viewer in a headless Firefox, against a server of our own
editor-test: f1d
	rm -rf build/webdata build/webshots
	build/f1d -stream 127.0.0.1:19918 -web 127.0.0.1:19919 -data build/webdata -roms build/roms & pid=$$!; sleep 1; \
	python3 tools/webrig.py http://127.0.0.1:19919/ tools/webtests/smoke.py build/webshots; code=$$?; kill $$pid; exit $$code
