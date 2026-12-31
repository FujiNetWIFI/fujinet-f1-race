// f1bot is players that are not people: it seats -n of them in a room,
// has the first start a race, and drives them to its end. For trying a
// server, and for loading one.
//
//	f1bot -addr localhost:9918 -room dev1 -n 4 -laps 2 [-bots 3] [-noqualify]
package main

import (
	"flag"
	"fmt"
	"log"
	"sync"
	"time"

	"fujif1/internal/bot"
	"fujif1/internal/client"
	"fujif1/internal/proto"
)

func main() {
	addr := flag.String("addr", "localhost:9918", "the server")
	room := flag.String("room", "dev1", "the room")
	n := flag.Int("n", 2, "how many players")
	laps := flag.Int("laps", 2, "the race's laps")
	bots := flag.Int("bots", 2, "the server's own bots")
	circuit := flag.Int("track", 1, "the circuit's number")
	noq := flag.Bool("noqualify", false, "no qualifying lap")
	flag.Parse()
	var wg sync.WaitGroup
	for k := 0; k < *n; k++ {
		c, err := client.Dial(*addr, proto.Hello{Room: *room, Name: fmt.Sprintf("BOT %d", k+1), Platform: proto.PlatTest, Cars: 7, Rate: 10})
		if err != nil {
			log.Fatal(err)
		}
		c.Driver = bot.Driver{Skill: k % bot.Skills, Lane: (k%3 - 1) * 16}
		host := k == 0
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer c.Close()
			started, began := false, time.Now()
			seen := -1
			for {
				if err := c.Drive(); err != nil {
					log.Printf("%d: %v", c.Seat, err)
					return
				}
				if host && !started && c.Room.Rev != 0 && time.Since(began) > time.Second {
					q := 1
					if *noq {
						q = 0
					}
					c.Act(proto.ActSet, proto.SetTrack, *circuit)
					c.Act(proto.ActSet, proto.SetLaps, *laps)
					c.Act(proto.ActSet, proto.SetBots, *bots)
					c.Act(proto.ActSet, proto.SetQualify, q)
					c.Act(proto.ActStart, 0, 0)
					started = true
				}
				if host && c.Snap.Phase != seen {
					seen = c.Snap.Phase
					log.Printf("phase %d", seen)
					if seen == proto.PhQDone || seen == proto.PhResults {
						for place, r := range c.Table.Rows {
							log.Printf("  %d: %-8s laps %d best %d.%02d total %d.%02d", place+1, c.Room.Seats[r.Seat].Name, r.Laps, r.Best/100, r.Best%100, r.Total/100, r.Total%100)
						}
					}
				}
				if c.Snap.Phase == proto.PhLobby && started && c.Frames[proto.SSnap] > 100 && seen >= proto.PhResults {
					return
				}
				if !host && c.Snap.Phase == proto.PhLobby && c.Frames[proto.SSnap] > 100 && seen >= 0 {
					seen = -2
				}
				if !host {
					if c.Snap.Phase == proto.PhResults {
						seen = proto.PhResults
					} else if seen == proto.PhResults && c.Snap.Phase == proto.PhLobby {
						return
					}
				}
			}
		}()
	}
	wg.Wait()
}
