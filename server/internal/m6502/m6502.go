// Package m6502 is a 6502 to hold an assembly routine to its model with:
// the documented instructions, a cycle count, and the memory somebody
// else's (Read and Write), so that a machine's banks can be had.
package m6502

import "fmt"

// CPU is the processor.
type CPU struct {
	A, X, Y, S, P uint8
	PC            uint16
	Cycles        uint64
	Read          func(a uint16) uint8
	Write         func(a uint16, v uint8)
	Trace         func(pc uint16, cycles uint64) // (if it is set: every instruction of a Call)
}

const (
	fC = 1 << iota
	fZ
	fI
	fD
	fB
	fU
	fV
	fN
)

func (c *CPU) flag(f uint8, on bool) {
	if on {
		c.P |= f
	} else {
		c.P &^= f
	}
}

func (c *CPU) nz(v uint8) uint8 {
	c.flag(fZ, v == 0)
	c.flag(fN, v&0x80 != 0)
	return v
}

func (c *CPU) push(v uint8) { c.Write(0x100|uint16(c.S), v); c.S-- }
func (c *CPU) pop() uint8   { c.S++; return c.Read(0x100 | uint16(c.S)) }

func (c *CPU) next() uint8 { v := c.Read(c.PC); c.PC++; return v }
func (c *CPU) word() uint16 {
	lo := uint16(c.next())
	return lo | uint16(c.next())<<8
}

// Call runs the routine at a until it returns, or for most cycles.
func (c *CPU) Call(a uint16, most uint64) error {
	s := c.S
	c.push(0xFF)
	c.push(0xFE)
	c.PC = a
	end := c.Cycles + most
	for c.PC != 0xFFFF {
		if c.Cycles > end {
			return fmt.Errorf("at $%04X after %d cycles", c.PC, most)
		}
		pc, was := c.PC, c.Cycles
		if err := c.Step(); err != nil {
			return err
		}
		if c.Trace != nil {
			c.Trace(pc, c.Cycles-was)
		}
	}
	if c.S != s {
		return fmt.Errorf("the stack is $%02X, not $%02X", c.S, s)
	}
	return nil
}

func (c *CPU) branch(on bool) {
	d := c.next()
	if on {
		to := c.PC + uint16(int8(d))
		c.Cycles++
		if to>>8 != c.PC>>8 {
			c.Cycles++
		}
		c.PC = to
	}
}

func (c *CPU) adc(v uint8) {
	s := uint16(c.A) + uint16(v) + uint16(c.P&fC)
	c.flag(fV, (c.A^uint8(s))&(v^uint8(s))&0x80 != 0)
	c.flag(fC, s > 255)
	c.A = c.nz(uint8(s))
}

func (c *CPU) cmp(r, v uint8) {
	c.flag(fC, r >= v)
	c.nz(r - v)
}

// Step is one instruction.
func (c *CPU) Step() error {
	at := c.PC
	op := c.next()
	// the irregular ones
	switch op {
	case 0x20:
		lo := c.next()
		c.push(uint8(c.PC >> 8))
		c.push(uint8(c.PC))
		c.PC = uint16(lo) | uint16(c.Read(c.PC))<<8
		c.Cycles += 6
		return nil
	case 0x60:
		lo := c.pop()
		c.PC = (uint16(lo) | uint16(c.pop())<<8) + 1
		c.Cycles += 6
		return nil
	case 0x4C:
		c.PC = c.word()
		c.Cycles += 3
		return nil
	case 0x6C:
		a := c.word()
		c.PC = uint16(c.Read(a)) | uint16(c.Read(a&0xFF00|(a+1)&0xFF))<<8
		c.Cycles += 5
		return nil
	case 0x10, 0x30, 0x50, 0x70, 0x90, 0xB0, 0xD0, 0xF0:
		f := [4]uint8{fN, fV, fC, fZ}[op>>6]
		c.Cycles += 2
		c.branch((c.P&f != 0) == (op&0x20 != 0))
		return nil
	case 0x08:
		c.push(c.P | fB | fU)
		c.Cycles += 3
		return nil
	case 0x28:
		c.P = c.pop()
		c.Cycles += 4
		return nil
	case 0x48:
		c.push(c.A)
		c.Cycles += 3
		return nil
	case 0x68:
		c.A = c.nz(c.pop())
		c.Cycles += 4
		return nil
	case 0x18, 0x38, 0x58, 0x78, 0xB8, 0xD8, 0xF8, 0xAA, 0x8A, 0xA8, 0x98, 0xBA, 0x9A, 0xCA, 0xE8, 0x88, 0xC8, 0xEA:
		c.Cycles += 2
		switch op {
		case 0x18:
			c.P &^= fC
		case 0x38:
			c.P |= fC
		case 0x58:
			c.P &^= fI
		case 0x78:
			c.P |= fI
		case 0xB8:
			c.P &^= fV
		case 0xD8:
			c.P &^= fD
		case 0xF8:
			return fmt.Errorf("SED at $%04X", at)
		case 0xAA:
			c.X = c.nz(c.A)
		case 0x8A:
			c.A = c.nz(c.X)
		case 0xA8:
			c.Y = c.nz(c.A)
		case 0x98:
			c.A = c.nz(c.Y)
		case 0xBA:
			c.X = c.nz(c.S)
		case 0x9A:
			c.S = c.X
		case 0xCA:
			c.X--
			c.nz(c.X)
		case 0xE8:
			c.X++
			c.nz(c.X)
		case 0x88:
			c.Y--
			c.nz(c.Y)
		case 0xC8:
			c.Y++
			c.nz(c.Y)
		}
		return nil
	}
	// the regular ones: an operation, and how its operand is had
	type mode int
	const (
		imm mode = iota
		zp
		zx
		zy
		ab
		ax
		ay
		ix
		iy
		acc
		bad
	)
	md := bad
	g, hi := op&3, op>>2&7
	switch g {
	case 1:
		md = [8]mode{ix, zp, imm, ab, iy, zx, ay, ax}[hi]
	case 2:
		md = [8]mode{imm, zp, acc, ab, bad, zx, bad, ax}[hi]
		if op>>5 == 4 || op>>5 == 5 { // STX, LDX
			if md == zx {
				md = zy
			} else if md == ax {
				md = ay
			}
		} else if md == imm {
			md = bad
		}
		if op == 0x82 || op == 0x9E {
			md = bad
		}
	case 0:
		md = [8]mode{imm, zp, bad, ab, bad, zx, bad, ax}[hi]
		switch op {
		case 0x24, 0x2C, 0x84, 0x8C, 0x94, 0xA0, 0xA4, 0xAC, 0xB4, 0xBC, 0xC0, 0xC4, 0xCC, 0xE0, 0xE4, 0xEC:
		default:
			md = bad
		}
	}
	if md == bad || op == 0x89 {
		return fmt.Errorf("no such instruction as $%02X, at $%04X", op, at)
	}
	o := op >> 5
	store := g == 1 && o == 4 || g == 2 && o == 4 || g == 0 && o == 4
	rmw := g == 2 && o != 4 && o != 5
	var a uint16
	cross := func(base uint16, i uint8) uint16 {
		to := base + uint16(i)
		if to>>8 != base>>8 && !store && !rmw {
			c.Cycles++
		}
		return to
	}
	cy := uint64(0)
	switch md {
	case imm:
		a, cy = c.PC, 2
		c.PC++
	case zp:
		a, cy = uint16(c.next()), 3
	case zx:
		a, cy = uint16(c.next()+c.X), 4
	case zy:
		a, cy = uint16(c.next()+c.Y), 4
	case ab:
		a, cy = c.word(), 4
	case ax, ay:
		i := c.X
		if md == ay {
			i = c.Y
		}
		a, cy = cross(c.word(), i), 4
		if store || rmw {
			cy = 5
		}
	case ix:
		z := c.next() + c.X
		a, cy = uint16(c.Read(uint16(z)))|uint16(c.Read(uint16(z+1)))<<8, 6
	case iy:
		z := c.next()
		a, cy = cross(uint16(c.Read(uint16(z)))|uint16(c.Read(uint16(z+1)))<<8, c.Y), 5
		if store {
			cy = 6
		}
	case acc:
		cy = 2
	}
	c.Cycles += cy
	switch g {
	case 1:
		if o == 4 {
			c.Write(a, c.A)
			return nil
		}
		v := c.Read(a)
		switch o {
		case 0:
			c.A = c.nz(c.A | v)
		case 1:
			c.A = c.nz(c.A & v)
		case 2:
			c.A = c.nz(c.A ^ v)
		case 3:
			c.adc(v)
		case 5:
			c.A = c.nz(v)
		case 6:
			c.cmp(c.A, v)
		case 7:
			c.adc(^v)
		}
	case 2:
		if o == 4 {
			c.Write(a, c.X)
			return nil
		}
		if o == 5 {
			c.X = c.nz(c.Read(a))
			return nil
		}
		v := c.A
		if md != acc {
			v = c.Read(a)
			c.Cycles += 2
		}
		old := c.P & fC
		switch o {
		case 0:
			c.flag(fC, v&0x80 != 0)
			v <<= 1
		case 1:
			c.flag(fC, v&0x80 != 0)
			v = v<<1 | old
		case 2:
			c.flag(fC, v&1 != 0)
			v >>= 1
		case 3:
			c.flag(fC, v&1 != 0)
			v = v>>1 | old<<7
		case 6:
			v--
		case 7:
			v++
		}
		c.nz(v)
		if md == acc {
			c.A = v
		} else {
			c.Write(a, v)
		}
	case 0:
		if o == 4 {
			c.Write(a, c.Y)
			return nil
		}
		v := c.Read(a)
		switch o {
		case 1: // BIT
			c.flag(fZ, c.A&v == 0)
			c.P = c.P&^(fN|fV) | v&(fN|fV)
		case 5:
			c.Y = c.nz(v)
		case 6:
			c.cmp(c.Y, v)
		case 7:
			c.cmp(c.X, v)
		}
	}
	return nil
}
