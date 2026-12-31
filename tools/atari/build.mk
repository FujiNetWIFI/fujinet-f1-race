# build.mk -- FujiNet F1 Racer for the Atari 400/800/XL/XE (cc65, in the
# defoogi container: the top-level Makefile's `make atari` runs it). One
# program, F1.COM, on a disk picoboot starts; fujinet-lib is there for the
# appkeys. The tables and the picture's strips are gen/atari's
# (server/cmd/atarigen).
#
#   ... TEST=1    the test build: no server, a circuit built in, the rigs'
#                 hooks (src/test.c, tools/atarisim)

B      := build/atari
R      := r2r/atari
GEN    := gen/atari
CFG    := src/atari/f1.cfg
FNLIB  := _cache/fujinet-lib/$(FUJINET_LIB)-atari
ifeq ($(K48),1)                 # the 48K 400/800's build (f148.cfg)
  B := build/atari48
  R := r2r/atari48
  GEN := gen/atari48
  CFG := src/atari/f148.cfg
  KFLAGS := -DATARI48
  OVL_S := src/atari/ovl.s
endif

CFLAGS := -t atari -Os -Cl -O --cpu 6502 -DUSING_FUJINET_LIB=1 \
	-I src -I src/platform-specific -I src/atari -I gen -I $(FNLIB)
AFLAGS := -t atari --asm-include-dir src/atari --asm-include-dir $(GEN) --bin-include-dir $(GEN)

SRC_C := src/atari/scr.c src/atari/plat.c src/atari/input.c src/atari/race.c src/atari/rigauto.c
SRC_S := src/atari/start.s src/atari/dsp.s src/atari/text.s src/atari/run.s src/atari/road.s src/atari/car.s src/atari/others.s src/atari/sprites.s src/atari/snd.s src/atari/blobs.s $(OVL_S) \
	$(GEN)/tables.s $(GEN)/spr.s
ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += --asm-define TEST_NO_NET
  SRC_C += src/test.c
  SRC_S += $(GEN)/testtrack.s src/atari/calib.s
  B := $(B)-test
  R := $(R)-test
  LIBS :=
else
  SRC_C += src/main.c src/ui.c src/menus.c src/net.c src/appkey.c src/room.c src/drive.c src/atari/nsatari.c
  SRC_S += src/atari/nstream.s
  LIBS :=
endif
CFLAGS += $(XFLAGS) $(KFLAGS)
AFLAGS += $(patsubst -D%,--asm-define %,$(filter -D%,$(XFLAGS) $(KFLAGS)))

HDR := $(wildcard src/*.h src/platform-specific/*.h src/atari/*.h src/atari/*.inc $(GEN)/*.inc) gen/server.h
OBJ := $(patsubst %,$(B)/%.o,$(SRC_C) $(SRC_S))

all: $(R)/f1.atr

$(B)/%.c.o: %.c $(HDR)
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) -c -o $@ $<

$(B)/%.s.o: %.s $(wildcard src/atari/*.inc $(GEN)/*.inc $(GEN)/*.bin)
	@mkdir -p $(dir $@)
	cl65 $(AFLAGS) -c -o $@ $<

$(B)/f1.com: $(OBJ) $(CFG)
	cl65 -t atari -C $(CFG) -vm -m $(B)/f1.map -o $@ $(OBJ) $(LIBS)
	@grep -A40 '^Segment list' $(B)/f1.map | grep -E 'CODE|RODATA|BSS|DATA|HIGH|PMGFREE|MIDBSS|ROWS|BACK' | awk '{printf "  %-10s %s-%s %s\n", $$1, $$2, $$3, $$4}'

# The disk: picoboot starts its first file, F1.COM. The 64K build's disk
# has the 48K build's program and its two overlays as well (make atari
# builds both): on a 400 or 800, F1.COM's first chunk loads F148.COM in its
# place (src/atari/start.s). The 48K build's own disk has just its three
# files, its program first.
K48B := build/atari48
$(R)/f1.atr: $(B)/f1.com _cache/atari/picoboot.bin $(if $(K48)$(TEST),,$(K48B)/f1.com)
	@mkdir -p $(R) $(B)/disk
	@rm -f $@ $(B)/disk/*
	cp $(B)/f1.com $(B)/disk/F1.COM
ifeq ($(K48),1)
	@[ -f $(K48B)/menu.ovl ] && cp $(K48B)/menu.ovl $(B)/disk/MENU.OVL || true
	cp $(GEN)/rows0.bin $(B)/disk/RACE.OVL
	dir2atr -S -B _cache/atari/picoboot.bin $@ $(B)/disk
else ifeq ($(TEST),1)
	dir2atr -S -B _cache/atari/picoboot.bin $@ $(B)/disk
else
	cp $(K48B)/f1.com $(B)/disk/F148.COM
	cp $(K48B)/menu.ovl $(B)/disk/MENU.OVL
	cp gen/atari48/rows0.bin $(B)/disk/RACE.OVL
	dir2atr -E -B _cache/atari/picoboot.bin $@ $(B)/disk
endif

.PHONY: all
