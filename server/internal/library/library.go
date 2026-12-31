// Package library is the circuits a room can race on: those that come
// with the game, numbered from 1, and those people have published,
// numbered from 100. A published circuit is a file in the library's
// folder; whoever holds its key may change it.
package library

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"sync"

	"fujif1/internal/proto"
	"fujif1/internal/track"
	"fujif1/tracks"
)

const (
	First = 100 // the first published circuit's number
	Most  = 900 // how many may be published
)

// Entry is a circuit and the bytes a client is sent for it.
type Entry struct {
	Num     int
	Track   *track.Track
	Blob    []byte
	Sum     int // the bytes' Fletcher sum, two bytes
	BuiltIn bool
	keyHash string
}

// Library is the circuits, by number.
type Library struct {
	mu   sync.RWMutex
	dir  string // "": nothing is kept
	byN  map[int]*Entry
	nums []int
}

// stored is a published circuit's file.
type stored struct {
	KeyHash string          `json:"key"`
	Track   json.RawMessage `json:"track"`
}

func entry(num int, t *track.Track) *Entry {
	blob := t.Blob()
	s1, s2 := proto.Fletcher16(blob)
	return &Entry{Num: num, Track: t, Blob: blob, Sum: int(s1) | int(s2)<<8}
}

// New is a library of the circuits that come with the game and nothing
// kept.
func New() (*Library, error) { return Open("") }

// Open is the library kept in dir (made if it is not there).
func Open(dir string) (*Library, error) {
	all, err := tracks.All()
	if err != nil {
		return nil, err
	}
	l := &Library{dir: dir, byN: map[int]*Entry{}}
	for n, t := range all {
		e := entry(n+1, t)
		e.BuiltIn = true
		l.put(e)
	}
	if dir == "" {
		return l, nil
	}
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, err
	}
	files, _ := filepath.Glob(filepath.Join(dir, "track-*.json"))
	for _, name := range files {
		var num int
		if _, err := fmt.Sscanf(filepath.Base(name), "track-%d.json", &num); err != nil || num < First {
			continue
		}
		data, err := os.ReadFile(name)
		if err != nil {
			return nil, err
		}
		var s stored
		if err := json.Unmarshal(data, &s); err != nil {
			return nil, fmt.Errorf("%s: %v", name, err)
		}
		t, err := track.Parse(s.Track)
		if err != nil {
			return nil, fmt.Errorf("%s: %v", name, err)
		}
		e := entry(num, t)
		e.keyHash = s.KeyHash
		l.put(e)
	}
	return l, nil
}

func (l *Library) put(e *Entry) {
	if _, have := l.byN[e.Num]; !have {
		l.nums = append(l.nums, e.Num)
		sort.Ints(l.nums)
	}
	l.byN[e.Num] = e
}

// Count is how many there are; Nums their numbers in order; Get one of
// them, or nil.
func (l *Library) Count() int {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return len(l.nums)
}

func (l *Library) Nums() []int {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return append([]int(nil), l.nums...)
}

func (l *Library) Get(n int) *Entry {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return l.byN[n]
}

func hash(key string) string {
	sum := sha256.Sum256([]byte(key))
	return hex.EncodeToString(sum[:])
}

// The reasons a circuit is not taken.
var (
	ErrFull  = errors.New("library: no more circuits can be published")
	ErrKey   = errors.New("library: that is not this circuit's key")
	ErrNone  = errors.New("library: no such circuit")
	ErrFixed = errors.New("library: that circuit came with the game")
)

// Publish gives a circuit (its file's bytes) a number and a key to change
// it by.
func (l *Library) Publish(data []byte) (num int, key string, err error) {
	t, err := track.Parse(data)
	if err != nil {
		return 0, "", err
	}
	raw := make([]byte, 12)
	if _, err := rand.Read(raw); err != nil {
		return 0, "", err
	}
	key = hex.EncodeToString(raw)
	l.mu.Lock()
	defer l.mu.Unlock()
	num = First
	for l.byN[num] != nil {
		num++
	}
	if num >= First+Most {
		return 0, "", ErrFull
	}
	e := entry(num, t)
	e.keyHash = hash(key)
	if err := l.keep(e, data); err != nil {
		return 0, "", err
	}
	l.put(e)
	return num, key, nil
}

// Change puts new bytes in place of a published circuit's, for one who
// holds its key. Rooms that are racing on it go on with the old.
func (l *Library) Change(num int, key string, data []byte) error {
	t, err := track.Parse(data)
	if err != nil {
		return err
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	old := l.byN[num]
	switch {
	case old == nil:
		return ErrNone
	case old.BuiltIn:
		return ErrFixed
	case subtle.ConstantTimeCompare([]byte(hash(key)), []byte(old.keyHash)) != 1:
		return ErrKey
	}
	e := entry(num, t)
	e.keyHash = old.keyHash
	if err := l.keep(e, data); err != nil {
		return err
	}
	l.put(e)
	return nil
}

// keep writes a circuit's file: whole, or not at all.
func (l *Library) keep(e *Entry, data []byte) error {
	if l.dir == "" {
		return nil
	}
	body, err := json.Marshal(stored{KeyHash: e.keyHash, Track: json.RawMessage(data)})
	if err != nil {
		return err
	}
	name := filepath.Join(l.dir, fmt.Sprintf("track-%d.json", e.Num))
	if err := os.WriteFile(name+".new", body, 0o644); err != nil {
		return err
	}
	return os.Rename(name+".new", name)
}
