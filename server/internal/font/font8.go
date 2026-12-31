package font

import _ "embed"

// F8 is the letters eight dots by eight, ASCII 0x20 to 0x7F, eight bytes
// each, bit 7 the leftmost (FujiNet Golf's own).
//
//go:embed font8.bin
var F8 []byte
