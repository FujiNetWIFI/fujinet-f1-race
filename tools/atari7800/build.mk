# build.mk -- FujiNet F1 Racer for the Atari 7800 (cc65, in the defoogi
# container: the top-level Makefile's `make atari7800` runs it). A 128K
# SuperGame with the cartridge's RAM (src/atari7800/f1-a78.cfg): the core
# in the fixed bank; the rows' code in bank 0's own part (R), a frame's
# work in bank 1's (S), the pictures in bank 2's (P), the race's C in bank
# 3's (X), the lobby's screens in 4's and 5's (L, M). What is called across
# them goes through the wrappers tools/atari7800/far.txt lists. The car,
# the other cars and the sound are the Atari's (src/atari).
#
#   ... TEST=1    the test build: no server, a circuit built in, the rigs'
#                 hooks (src/test.c, tools/a78sim)

B      := build/a78
R      := r2r/atari7800
GEN    := gen/atari7800
CFG    := src/atari7800/f1-a78.cfg
FAR    := tools/atari7800/far.txt

CFLAGS := -t atari7800 -Os -Cl -O --cpu 6502 \
	-I src -I src/platform-specific -I src/atari7800 -I src/atari -I gen
AFLAGS := -t atari7800 --asm-include-dir src/atari7800 --asm-include-dir src/atari --asm-include-dir $(GEN) --bin-include-dir $(GEN)

# the core: the fixed bank's
CORE_C := src/atari7800/plat.c src/atari7800/input.c src/atari7800/scr.c
CORE_S := src/atari7800/crt0.s src/atari7800/bank.s src/atari7800/dsp.s src/atari7800/text.s src/atari/snd.s \
	$(GEN)/tables.s
# bank 0 (R): the rows
R_S := src/atari7800/road.s $(GEN)/rowtab.s
# bank 1 (S): a frame's work, the cars
S_S := src/atari7800/run.s src/atari/car.s src/atari/others.s
S_C := src/atari/rigauto.c
# bank 2 (P): the pictures
P_S := src/atari7800/sprites.s $(GEN)/sprtab.s
# bank 3 (X): the race's C
X_C := src/atari7800/race.c
# banks 4 and 5 (L, M): the lobby's and the rooms' screens
L_C :=
M_C :=

ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += --asm-define TEST_NO_NET
  CORE_C += src/test.c
  CORE_S += $(GEN)/testtrack.s src/atari7800/calib.s
  B := $(B)-test
  R := $(R)-test
  FARFLAGS := --no-net
else
  CORE_C += src/main.c src/net.c
  CORE_S += src/atari7800/nsbox.s
  X_C += src/drive.c
  L_C += src/ui.c src/menus.c
  M_C += src/room.c src/appkey.c src/atari7800/nsbox.c
endif
CFLAGS += $(XFLAGS)
AFLAGS += $(patsubst -D%,--asm-define %,$(filter -D%,$(XFLAGS)))

defs = $(shell python3 tools/atari7800/mkfar.py $(FAR) --defs $(1) $(FARFLAGS))
S_DEFS := $(call defs,1)
X_DEFS := $(call defs,3)
L_DEFS := $(call defs,4)
M_DEFS := $(call defs,5)

HDR := $(wildcard src/*.h src/platform-specific/*.h src/atari7800/*.h src/atari7800/*.inc src/atari/*.inc $(GEN)/*.inc) gen/server.h
obj = $(patsubst %,$(B)/%.o,$(1))
CORE_O := $(call obj,$(CORE_C) $(CORE_S)) $(B)/far.s.o
R_O := $(call obj,$(R_S))
S_O := $(call obj,$(S_S) $(S_C))
P_O := $(call obj,$(P_S))
X_O := $(call obj,$(X_C))
L_O := $(call obj,$(L_C))
M_O := $(call obj,$(M_C))

all: $(R)/f1.a78

# flags in a stamp, rewritten when they change (TEST=1 and back)
$(B)/flags.stamp: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(AFLAGS) $(S_DEFS) $(X_DEFS) $(L_DEFS) $(M_DEFS)' > $(B)/flags.new
	@cmp -s $(B)/flags.new $@ || cp $(B)/flags.new $@
FORCE:

$(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -c -o $@ $<
$(B)/%.s.o: %.s $(HDR) $(wildcard $(GEN)/*.bin) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(AFLAGS) -c -o $@ $<
# a bank's own C: its segments, and its far functions named ovl_*
$(call obj,$(S_C)): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name SCODE --rodata-name SRODATA $(S_DEFS) -c -o $@ $<
$(X_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name XCODE --rodata-name XRODATA $(X_DEFS) -c -o $@ $<
ifneq ($(L_C),)
$(L_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name LCODE --rodata-name LRODATA $(L_DEFS) -c -o $@ $<
$(M_O): $(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp $(FAR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) --code-name MCODE --rodata-name MRODATA $(M_DEFS) -c -o $@ $<
endif

# (the wrappers: the test build's have no `net` entries, so they are each build's own)
$(B)/far.s: $(FAR) tools/atari7800/mkfar.py $(B)/flags.stamp
	@mkdir -p $(B)
	python3 tools/atari7800/mkfar.py $(FAR) $@ $(FARFLAGS)
$(B)/far.s.o: $(B)/far.s
	cl65 $(AFLAGS) -c -o $@ $<

$(B)/f1.bin: $(CORE_O) $(R_O) $(S_O) $(P_O) $(X_O) $(L_O) $(M_O) $(CFG) tools/atari7800/farcheck.py
	python3 tools/atari7800/farcheck.py R $(R_O) -- S $(S_O) -- P $(P_O) -- X $(X_O) $(if $(L_O),-- L $(L_O) -- M $(M_O)) -- core $(CORE_O)
	cl65 -t atari7800 -C $(CFG) -vm -m $(B)/f1.map -o $@ $(CORE_O) $(R_O) $(S_O) $(P_O) $(X_O) $(L_O) $(M_O) atari7800.lib

$(R)/f1.a78: $(B)/f1.bin tools/atari7800/mkrom.py
	@mkdir -p $(R)
	python3 tools/atari7800/mkrom.py $(B)/f1.map $(B)/f1.bin $@

.PHONY: all FORCE
