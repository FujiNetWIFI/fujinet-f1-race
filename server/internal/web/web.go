// Package web is the circuit editor and viewer: the pages, and the
// library over HTTP. The pages draw and drive with the reference renderer
// itself, built for the browser (static/f1.wasm, made by `make web`).
//
// It is meant to sit behind a proxy under a path of its own, so every
// address the pages use is relative.
package web

import (
	"embed"
	"encoding/json"
	"errors"
	"io"
	"io/fs"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"fujif1/internal/library"
)

//go:embed static
var static embed.FS

// MaxBody is the most bytes a circuit's file may be.
const MaxBody = 64 << 10

// limiter lets each caller do a thing so many times a minute.
type limiter struct {
	mu    sync.Mutex
	most  int
	calls map[string][]time.Time
}

func (l *limiter) allow(who string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	keep := l.calls[who][:0]
	for _, at := range l.calls[who] {
		if now.Sub(at) < time.Minute {
			keep = append(keep, at)
		}
	}
	if len(keep) >= l.most {
		l.calls[who] = keep
		return false
	}
	l.calls[who] = append(keep, now)
	return true
}

// who is the caller: the proxy's word for it when there is a proxy on
// this machine, else the connection's other end.
func who(r *http.Request) string {
	host, _, _ := net.SplitHostPort(r.RemoteAddr)
	if ip := net.ParseIP(host); ip != nil && ip.IsLoopback() {
		if f := r.Header.Get("X-Forwarded-For"); f != "" {
			parts := strings.Split(f, ",")
			return strings.TrimSpace(parts[len(parts)-1])
		}
	}
	return host
}

// Handler serves the pages and the library. roms is a folder that may hold
// h19.bin and osi.bin, the two character ROMs, for the presets that need
// them ("": none).
func Handler(lib *library.Library, roms string) http.Handler {
	mux := http.NewServeMux()
	pages, _ := fs.Sub(static, "static")
	files := http.FileServer(http.FS(pages))
	mux.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
		if strings.HasSuffix(r.URL.Path, ".wasm") {
			w.Header().Set("Content-Type", "application/wasm")
		}
		w.Header().Set("Cache-Control", "no-cache")
		files.ServeHTTP(w, r)
	})
	answer := func(w http.ResponseWriter, code int, v any) {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		w.WriteHeader(code)
		json.NewEncoder(w).Encode(v)
	}
	fail := func(w http.ResponseWriter, code int, err error) {
		answer(w, code, map[string]string{"error": err.Error()})
	}
	writes := &limiter{most: 12, calls: map[string][]time.Time{}}
	body := func(w http.ResponseWriter, r *http.Request) ([]byte, bool) {
		if !writes.allow(who(r)) {
			fail(w, http.StatusTooManyRequests, errors.New("too many changes in a minute: wait a little"))
			return nil, false
		}
		data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, MaxBody))
		if err != nil {
			fail(w, http.StatusRequestEntityTooLarge, errors.New("a circuit's file is 64K at most"))
			return nil, false
		}
		return data, true
	}
	mux.HandleFunc("GET /api/tracks", func(w http.ResponseWriter, r *http.Request) {
		type row struct {
			Num     int    `json:"num"`
			Name    string `json:"name"`
			Metres  int    `json:"metres"`
			Theme   string `json:"theme"`
			BuiltIn bool   `json:"builtin"`
		}
		list := []row{}
		for _, n := range lib.Nums() {
			if e := lib.Get(n); e != nil {
				list = append(list, row{n, e.Track.Name, e.Track.Metres(), e.Track.Theme, e.BuiltIn})
			}
		}
		answer(w, http.StatusOK, list)
	})
	mux.HandleFunc("GET /api/tracks/{num}", func(w http.ResponseWriter, r *http.Request) {
		num, _ := strconv.Atoi(r.PathValue("num"))
		e := lib.Get(num)
		if e == nil {
			fail(w, http.StatusNotFound, library.ErrNone)
			return
		}
		answer(w, http.StatusOK, e.Track)
	})
	mux.HandleFunc("POST /api/tracks", func(w http.ResponseWriter, r *http.Request) {
		data, ok := body(w, r)
		if !ok {
			return
		}
		num, key, err := lib.Publish(data)
		if err != nil {
			fail(w, http.StatusUnprocessableEntity, err)
			return
		}
		answer(w, http.StatusCreated, map[string]any{"num": num, "key": key})
	})
	mux.HandleFunc("PUT /api/tracks/{num}", func(w http.ResponseWriter, r *http.Request) {
		data, ok := body(w, r)
		if !ok {
			return
		}
		num, _ := strconv.Atoi(r.PathValue("num"))
		switch err := lib.Change(num, r.Header.Get("X-F1-Key"), data); err {
		case nil:
			answer(w, http.StatusOK, map[string]any{"num": num})
		case library.ErrNone:
			fail(w, http.StatusNotFound, err)
		case library.ErrKey, library.ErrFixed:
			fail(w, http.StatusForbidden, err)
		default:
			fail(w, http.StatusUnprocessableEntity, err)
		}
	})
	mux.HandleFunc("GET /rom/{name}", func(w http.ResponseWriter, r *http.Request) {
		name := r.PathValue("name")
		if roms == "" || name != "h19" && name != "osi" {
			http.NotFound(w, r)
			return
		}
		data, err := os.ReadFile(filepath.Join(roms, name+".bin"))
		if err != nil {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Write(data)
	})
	return mux
}

// Listen serves the pages on addr until the program ends.
func Listen(addr string, lib *library.Library, roms string) (net.Addr, error) {
	l, err := net.Listen("tcp", addr)
	if err != nil {
		return nil, err
	}
	srv := &http.Server{Handler: Handler(lib, roms), ReadHeaderTimeout: 10 * time.Second, ReadTimeout: 30 * time.Second,
		WriteTimeout: 60 * time.Second, IdleTimeout: 2 * time.Minute, MaxHeaderBytes: 16 << 10}
	go srv.Serve(l)
	return l.Addr(), nil
}
