// Package library is the circuits a room can race on: those that come
// with the game, numbered from 1, then those people have published.
package library

import (
	"sync"

	"fujif1/internal/proto"
	"fujif1/internal/track"
	"fujif1/tracks"
)

// Entry is a circuit and the bytes a client is sent for it.
type Entry struct {
	Track *track.Track
	Blob  []byte
	Sum   int // the bytes' Fletcher sum, two bytes
}

// Library is the circuits, by number.
type Library struct {
	mu   sync.RWMutex
	list []*Entry
}

// New is a library of the circuits that come with the game.
func New() (*Library, error) {
	all, err := tracks.All()
	if err != nil {
		return nil, err
	}
	l := new(Library)
	for _, t := range all {
		l.Add(t)
	}
	return l, nil
}

// Add gives a circuit the next number.
func (l *Library) Add(t *track.Track) int {
	blob := t.Blob()
	s1, s2 := proto.Fletcher16(blob)
	l.mu.Lock()
	defer l.mu.Unlock()
	l.list = append(l.list, &Entry{t, blob, int(s1) | int(s2)<<8})
	return len(l.list)
}

// Count is how many there are; Get is number n (from 1), or nil.
func (l *Library) Count() int {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return len(l.list)
}

func (l *Library) Get(n int) *Entry {
	l.mu.RLock()
	defer l.mu.RUnlock()
	if n < 1 || n > len(l.list) {
		return nil
	}
	return l.list[n-1]
}
