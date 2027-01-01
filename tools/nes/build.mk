# build.mk -- FujiNet F1 Racer for the NES (cc65, in the defoogi container:
# the top-level Makefile's `make nes` runs it, after the host has written
# the server's tables into gen/nes). The image is MMC3 (mapper 4), 256K
# PRG, 32K CHR-RAM, 8K of RAM (src/nes/f1-nes.cfg; the header is
# src/nes/crt0.s's).
#
# The fixed bank has the core; bank 0 (at $A000, never switched) a frame's
# work and the timed loop; the banks at $8000: the pictures (1, 2, 5), the
# sprites (3), the rows (4), the race's C (6: X), the lobby's and the
# rooms' screens (7: L). What is called across those goes through the
# wrappers tools/nes/far.txt lists. The car and the other cars are the
# Atari's (src/atari).
#
#   ... TEST=1    a rig's build, with no server

CFG := src/nes/f1-nes.cfg
GEN := gen/nes
FAR := tools/nes/far.txt
MKFAR := tools/atari7800/mkfar.py
ifeq ($(TEST),1)
  B := build/nes-test
  R := r2r/nes-test
else
  B := build/nes
  R := r2r/nes
endif

CFLAGS := -t nes -g -Os -Cl -O --cpu 6502 -I src -I src/platform-specific -I src/nes -I src/atari -I gen -I $(GEN)
AFLAGS := -t nes -g --asm-include-dir src/nes --asm-include-dir $(GEN) --bin-include-dir $(GEN)

# the core: the fixed bank's, and bank 0's (its files say which is which)
CORE_C := src/nes/plat.c src/atari/rigauto.c
CORE_S := src/nes/crt0.s src/nes/bank.s src/nes/loop.s src/nes/art.s src/nes/road.s src/nes/run.s src/nes/snd.s \
	src/atari/car.s src/atari/others.s $(GEN)/tables.s
# bank 3: the sprites (bank 4, the rows, is road.s's own part)
P_S := src/nes/sprites.s $(GEN)/sprtab.s
# bank 6 (X): the race's C
X_C := src/nes/race.c
# bank 7 (L): the lobby's and the rooms' screens
L_C :=

ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += --asm-define TEST_NO_NET
  CORE_C += src/test.c
  CORE_S += src/nes/calib.s $(GEN)/testtrack.s
  FARFLAGS := --no-net
else
  CORE_C += src/main.c src/net.c src/nes/scr.c src/nes/input.c
  CORE_S += src/nes/nsbox.s
  X_C += src/drive.c src/nes/nsbox.c
  L_C += src/ui.c src/menus.c src/room.c src/appkey.c
endif
CFLAGS += $(XFLAGS)
AFLAGS += $(patsubst -D%,--asm-define %,$(filter -D%,$(XFLAGS)))

defs = $(shell python3 $(MKFAR) $(FAR) --defs $(1) $(FARFLAGS))
X_DEFS := $(call defs,6)
L_DEFS := $(call defs,7)

obj = $(patsubst %,$(B)/%.o,$(1))
CORE_O := $(call obj,$(CORE_C) $(CORE_S)) $(B)/far.s.o
P_O := $(call obj,$(P_S))
X_O := $(call obj,$(X_C))
L_O := $(call obj,$(L_C))
OBJ := $(CORE_O) $(P_O) $(X_O) $(L_O)
HDR := $(wildcard src/*.h src/platform-specific/*.h src/nes/*.h src/nes/*.inc $(GEN)/*.inc) gen/server.h

all: $(R)/f1.nes

$(B)/flags.stamp: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(AFLAGS) $(X_DEFS) $(L_DEFS)' > $(B)/flags.new
	@md5sum tools/nes/build.mk $(FAR) >> $(B)/flags.new
	@cmp -s $(B)/flags.new $@ || cp $(B)/flags.new $@
FORCE:

$(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -c -o $@ $<
$(B)/%.s.o: %.s $(HDR) $(wildcard $(GEN)/*.bin $(GEN)/*.chr) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(AFLAGS) -c -o $@ $<
# a bank's own C: its segments, and its far functions named ovl_*
$(X_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name XCODE --rodata-name XRODATA $(X_DEFS) -c -o $@ $<
ifneq ($(L_C),)
$(L_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name LCODE --rodata-name LRODATA $(L_DEFS) -c -o $@ $<
endif

# (the wrappers: the test build's have no `net` entries, so they are each build's own)
$(B)/far.s: $(FAR) $(MKFAR) $(B)/flags.stamp
	@mkdir -p $(B)
	python3 $(MKFAR) $(FAR) $@ $(FARFLAGS)
$(B)/far.s.o: $(B)/far.s
	cl65 $(AFLAGS) -c -o $@ $<

$(R)/f1.nes: $(OBJ) $(CFG) tools/nes/farcheck.py
	@mkdir -p $(R)
	python3 tools/nes/farcheck.py P $(P_O) -- X $(X_O) $(if $(L_O),-- L $(L_O)) -- core $(CORE_O)
	cl65 -t nes -C $(CFG) -vm -m $(B)/f1.map -Wl --dbgfile,$(B)/f1.dbg -o $@ $(OBJ) nes.lib
	@ls -l $@

.PHONY: all FORCE
