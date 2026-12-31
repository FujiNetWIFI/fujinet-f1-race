// Package tracks is the circuits that come with the game.
package tracks

import (
	"embed"
	"sort"

	"fujif1/internal/track"
)

//go:embed *.json
var files embed.FS

// All is the built-in circuits, by file name.
func All() ([]*track.Track, error) {
	list, err := files.ReadDir(".")
	if err != nil {
		return nil, err
	}
	sort.Slice(list, func(a, b int) bool { return list[a].Name() < list[b].Name() })
	var out []*track.Track
	for _, f := range list {
		data, err := files.ReadFile(f.Name())
		if err != nil {
			return nil, err
		}
		t, err := track.Parse(data)
		if err != nil {
			return nil, err
		}
		out = append(out, t)
	}
	return out, nil
}
