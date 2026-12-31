# build.mk -- FujiNet F1 Racer for the Atari 5200 (cc65, in the defoogi
# container: the top-level Makefile's `make atari5200` runs it). The
# Atari's client (src/atari) with the 5200's own start, input and link
# (src/atari5200), as a 128K Super Cart (src/atari5200/f1-a52.cfg): the
# core in every bank; the strips and a frame's work in bank 3's own part
# (S), the rows' code in bank 2's (W), the strips again and the race's C in
# bank 1's (X), the lobby's screens in bank 0's (L). What is called across
# them goes through the wrappers tools/atari5200/far.txt lists.
#
#   ... TEST=1    the test build: no server, a circuit built in, the rigs'
#                 hooks (src/test.c, tools/atarisim)

B      := build/a52
R      := r2r/atari5200
GEN    := gen/atari5200
CFG    := src/atari5200/f1-a52.cfg
FAR    := tools/atari5200/far.txt

CFLAGS := -t atari5200 -Os -Cl -O --cpu 6502 \
	-I src -I src/platform-specific -I src/atari -I gen
AFLAGS := -t atari5200 --asm-include-dir src/atari --asm-include-dir $(GEN) --bin-include-dir $(GEN)

# the core: every bank's
CORE_C := src/atari/plat.c src/atari5200/input.c
CORE_S := src/atari5200/crt0.s src/atari5200/bank.s src/atari/dsp.s src/atari/text.s src/atari/snd.s \
	$(GEN)/tables.s
# bank 3 (S): the strips, a frame's work, the players
S_S := src/atari/run.s src/atari/car.s src/atari/others.s src/atari/sprites.s $(GEN)/spr.s
S_C := src/atari/rigauto.c
# bank 2 (W): the rows
W_S := src/atari/road.s
# bank 1 (X): the strips again, the race's C
X_C := src/atari/race.c
# bank 0 (L): the lobby's and the rooms' screens
L_C := src/atari/scr.c
# (its segments are its own)
B_S := src/atari5200/blobs.s

ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += --asm-define TEST_NO_NET
  CORE_C += src/test.c
  CORE_S += $(GEN)/testtrack.s src/atari/calib.s
  B := $(B)-test
  R := $(R)-test
  FARFLAGS := --no-net
else
  CORE_C += src/main.c src/net.c
  CORE_S += src/atari5200/nsbox.s
  X_C += src/drive.c
  L_C += src/ui.c src/menus.c src/appkey.c src/room.c src/atari5200/nsbox.c
endif
CFLAGS += $(XFLAGS)
AFLAGS += $(patsubst -D%,--asm-define %,$(filter -D%,$(XFLAGS)))

X_DEFS := $(shell python3 tools/atari5200/mkfar.py $(FAR) --defs 1 $(FARFLAGS))
L_DEFS := $(shell python3 tools/atari5200/mkfar.py $(FAR) --defs 0 $(FARFLAGS))

HDR := $(wildcard src/*.h src/platform-specific/*.h src/atari/*.h src/atari/*.inc $(GEN)/*.inc) gen/server.h
CORE_O := $(patsubst %,$(B)/%.o,$(CORE_C) $(CORE_S)) $(B)/far.s.o
S_O := $(patsubst %,$(B)/%.o,$(S_S) $(S_C))
W_O := $(patsubst %,$(B)/%.o,$(W_S))
X_O := $(patsubst %,$(B)/%.o,$(X_C))
L_O := $(patsubst %,$(B)/%.o,$(L_C))
B_O := $(patsubst %,$(B)/%.o,$(B_S))

all: $(R)/f1.a52

# flags in a stamp, rewritten when they change (TEST=1 and back)
$(B)/flags.stamp: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(AFLAGS) $(X_DEFS) $(L_DEFS)' > $(B)/flags.new
	@cmp -s $(B)/flags.new $@ || cp $(B)/flags.new $@
FORCE:

$(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -c -o $@ $<
$(B)/%.s.o: %.s $(HDR) $(wildcard $(GEN)/*.bin) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(AFLAGS) -c -o $@ $<
# a bank's own C: its segments, and its far functions named ovl_*
$(patsubst %,$(B)/%.o,$(S_C)): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name SCODE --rodata-name SRODATA -c -o $@ $<
$(X_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name XCODE --rodata-name XRODATA $(X_DEFS) -c -o $@ $<
ifneq ($(L_C),)
$(L_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name LCODE --rodata-name LRODATA $(L_DEFS) -c -o $@ $<
endif

# (the wrappers: the test build's have no `net` entries, so they are each build's own)
$(B)/far.s: $(FAR) tools/atari5200/mkfar.py $(B)/flags.stamp
	@mkdir -p $(B)
	python3 tools/atari5200/mkfar.py $(FAR) $@ $(FARFLAGS)
$(B)/far.s.o: $(B)/far.s
	cl65 $(AFLAGS) -c -o $@ $<

$(B)/f1.bin: $(CORE_O) $(S_O) $(W_O) $(X_O) $(L_O) $(B_O) $(CFG) tools/atari5200/farcheck.py
	python3 tools/atari5200/farcheck.py S $(S_O) -- W $(W_O) -- X $(X_O) -- L $(L_O) $(B_O) -- core $(CORE_O)
	cl65 -t atari5200 -C $(CFG) -vm -m $(B)/f1.map -o $@ $(CORE_O) $(S_O) $(W_O) $(X_O) $(L_O) $(B_O)

$(R)/f1.a52: $(B)/f1.bin tools/atari5200/mkrom.py
	@mkdir -p $(R)
	python3 tools/atari5200/mkrom.py $(B)/f1.map $(B)/f1.bin $@

.PHONY: all FORCE
