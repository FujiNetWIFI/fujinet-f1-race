# build.mk -- FujiNet F1 Racer for the NES (cc65, in the defoogi container:
# the top-level Makefile's `make nes` runs it, after the host has written
# the server's tables into gen/nes). The image is MMC3 (mapper 4), 256K
# PRG, 32K CHR-RAM, 8K of RAM (src/nes/f1-nes.cfg; the header is
# src/nes/crt0.s's).
#
#   ... TEST=1    a rig's build, with no server

CFG := src/nes/f1-nes.cfg
GEN := gen/nes
ifeq ($(TEST),1)
  B := build/nes-test
  R := r2r/nes-test
else
  B := build/nes
  R := r2r/nes
endif

CFLAGS := -t nes -g -Os -Cl -O --cpu 6502 -I src -I src/platform-specific -I src/nes -I src/atari -I gen -I $(GEN)
AFLAGS := -t nes -g --asm-include-dir src/nes --asm-include-dir $(GEN) --bin-include-dir $(GEN)
ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += --asm-define TEST_NO_NET
endif
CFLAGS += $(XFLAGS)
AFLAGS += $(patsubst -D%,--asm-define %,$(filter -D%,$(XFLAGS)))

CORE_C := src/nes/race.c src/nes/plat.c
CORE_S := src/nes/crt0.s src/nes/loop.s src/nes/art.s src/nes/road.s src/nes/sprites.s src/nes/run.s src/nes/snd.s \
	src/atari/car.s src/atari/others.s $(GEN)/tables.s $(GEN)/sprtab.s
ifeq ($(TEST),1)
  CORE_C += src/test.c
  CORE_S += src/nes/calib.s $(GEN)/testtrack.s
endif
obj = $(patsubst %,$(B)/%.o,$(1))
OBJ := $(call obj,$(CORE_C) $(CORE_S))
HDR := $(wildcard src/*.h src/platform-specific/*.h src/nes/*.h src/nes/*.inc $(GEN)/*.inc)

all: $(R)/f1.nes

$(B)/flags.stamp: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(AFLAGS)' > $(B)/flags.new
	@md5sum tools/nes/build.mk >> $(B)/flags.new
	@cmp -s $(B)/flags.new $@ || cp $(B)/flags.new $@
FORCE:

$(B)/%.c.o: %.c $(HDR) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -c -o $@ $<
$(B)/%.s.o: %.s $(HDR) $(wildcard $(GEN)/*.bin $(GEN)/*.chr) $(B)/flags.stamp
	@mkdir -p $(dir $@)
	cl65 $(AFLAGS) -c -o $@ $<

$(R)/f1.nes: $(OBJ) $(CFG)
	@mkdir -p $(R)
	cl65 -t nes -C $(CFG) -vm -m $(B)/f1.map -Wl --dbgfile,$(B)/f1.dbg -o $@ $(OBJ) nes.lib
	@ls -l $@

.PHONY: all FORCE
