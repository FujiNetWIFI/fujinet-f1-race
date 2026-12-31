# FujiNet F1 Racer

.PHONY: test f1d look run vet

test:
	cd server && go vet ./... && go test ./...

vet:
	cd server && gofmt -l . && go vet ./...

f1d:
	mkdir -p build
	cd server && go build -o ../build/f1d ./cmd/f1d && go build -o ../build/f1bot ./cmd/f1bot && go build -o ../build/refview ./cmd/refview

# every machine's sheet, the contact sheets, the maps, the clips, the page
look:
	tools/look.sh 10

# a server of our own and three players that are not people
run: f1d
	build/f1d -stream 127.0.0.1:9918 & pid=$$!; sleep 1; \
	build/f1bot -addr 127.0.0.1:9918 -room dev1 -n 3 -laps 2; kill $$pid
