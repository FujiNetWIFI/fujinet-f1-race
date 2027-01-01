// f1ping asks an f1d for its rooms and says what came back: is a server
// there, and is it this game's.
//
//	f1ping [host:9918]
package main

import (
	"bufio"
	"fmt"
	"net"
	"os"
	"strings"
	"time"

	"fujif1/internal/proto"
)

func main() {
	addr := "localhost:9918"
	if len(os.Args) > 1 {
		addr = os.Args[1]
	}
	began := time.Now()
	nc, err := net.DialTimeout("tcp", addr, 5*time.Second)
	if err != nil {
		fmt.Fprintln(os.Stderr, "f1ping:", err)
		os.Exit(1)
	}
	defer nc.Close()
	if _, err := nc.Write(proto.Frame(proto.CRooms, nil)); err != nil {
		fmt.Fprintln(os.Stderr, "f1ping:", err)
		os.Exit(1)
	}
	rd := bufio.NewReader(nc)
	var first time.Duration
	seen, of := 0, -1
	for of < 0 || seen < of {
		nc.SetReadDeadline(time.Now().Add(5 * time.Second))
		raw, err := rd.ReadBytes(0)
		if err != nil {
			fmt.Fprintf(os.Stderr, "f1ping: %s: %d of its rooms, then: %v\n", addr, seen, err)
			os.Exit(1)
		}
		decoded, ok := proto.COBSDecode(raw[:len(raw)-1])
		if !ok {
			continue
		}
		typ, p, ok := proto.Unframe(decoded)
		if !ok || typ != proto.SRooms || len(p) < 2+proto.RoomLen+2 {
			continue
		}
		if seen == 0 {
			first = time.Since(began)
		}
		seen++
		of = int(p[1])
		rest := p[2:]
		id := strings.TrimRight(string(rest[:proto.RoomLen]), " \x00")
		name := strings.TrimRight(string(rest[proto.RoomLen:len(rest)-2]), " \x00")
		fmt.Printf("  %-10s %-14s %d in it, phase %d\n", id, name, rest[len(rest)-2], rest[len(rest)-1])
	}
	fmt.Printf("%s: %d rooms, %d ms to the first\n", addr, seen, first.Milliseconds())
}
