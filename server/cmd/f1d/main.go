// f1d is FujiNet F1 Racer's server.
//
//	f1d -stream :9918 [-web 127.0.0.1:9919 -data DIR -roms DIR] [-lobby qa|prod|URL -url tcp://host:9918/ -region us]
//
// A platform's game image for the lobby is the environment's
// F1_CLIENT_<PLATFORM>=tnfs://host/path (F1_CLIENT_ATARI, ...).
package main

import (
	"flag"
	"log"
	"net"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"fujif1/internal/library"
	"fujif1/internal/lobby"
	"fujif1/internal/server"
	"fujif1/internal/web"
)

func main() {
	stream := flag.String("stream", ":9918", "where clients connect")
	where := flag.String("lobby", "", "the lobby to be listed in: qa, prod or a URL (none if empty)")
	url := flag.String("url", "tcp://localhost:9918/", "this server as the lobby gives it to clients")
	region := flag.String("region", "us", "the lobby's region")
	pages := flag.String("web", "", "where the editor and the viewer are served (nowhere if empty)")
	data := flag.String("data", "", "the folder published circuits are kept in (not kept if empty)")
	roms := flag.String("roms", "", "a folder with h19.bin and osi.bin, for the editor's looks that need them")
	flag.Parse()
	lib, err := library.Open(*data)
	if err != nil {
		log.Fatal(err)
	}
	if *pages != "" {
		at, err := web.Listen(*pages, lib, *roms)
		if err != nil {
			log.Fatal(err)
		}
		log.Printf("f1d: the editor on http://%s/", at)
	}
	s := server.New(lib)
	stop := make(chan struct{})
	done := make(chan struct{})
	if *where != "" {
		cfg := lobby.Config{Endpoint: *where, Game: "FujiNet F1 Racer", AppKey: 0x16, Region: *region, ServerURL: *url}
		switch *where {
		case "qa":
			cfg.Endpoint = lobby.QA
		case "prod":
			cfg.Endpoint = lobby.Prod
		}
		for _, kv := range os.Environ() {
			if name, value, ok := strings.Cut(kv, "="); ok && strings.HasPrefix(name, "F1_CLIENT_") && value != "" {
				cfg.Clients = append(cfg.Clients, lobby.Client{Platform: strings.ToLower(strings.TrimPrefix(name, "F1_CLIENT_")), URL: value})
			}
		}
		pub := lobby.New(cfg)
		s.OnChange = func(info server.RoomInfo) {
			pub.Notify(lobby.Table{ID: info.ID, Name: info.Name, Players: info.Humans})
		}
		var tables []lobby.Table
		for _, info := range s.Rooms(false) {
			tables = append(tables, lobby.Table{ID: info.ID, Name: info.Name})
		}
		go func() {
			pub.Run(tables, stop)
			close(done)
		}()
		log.Printf("lobby: %v, %d client images", cfg, len(cfg.Clients))
	} else {
		close(done)
	}
	l, err := net.Listen("tcp", *stream)
	if err != nil {
		log.Fatal(err)
	}
	log.Printf("f1d: %d circuits, clients on %s", lib.Count(), l.Addr())
	go s.Run(stop)
	go func() { log.Print(s.Serve(l)) }()
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
	<-sig
	close(stop)
	select {
	case <-done:
	case <-time.After(5 * time.Second):
	}
}
