# tools/sms/build.mk -- FujiNet F1 Racer for the Sega Master System's FujiNet
# cartridge (z88dk: zcc +sms with zsdcc, z80asm). From the top: make sms,
# which runs this in the defoogi container unless z88dk is installed
# (tools/z80/z88dk).
#
#   make -f tools/sms/build.mk              r2r/sms/f1.sms
#   ... TEST=1                              r2r/sms-test: a rig's build, with no server
#   ... XFLAGS=-D...                        more flags
#
# One program in a Sega-mapper image (src/sms/map.asm has the memory,
# tools/sms/mkrom.py makes it). The car is the Z80 machines' (src/z80).
# -SO2, not -SO3: z88dk's -SO3 peephole rules miscompile.

ZCC := zcc
SFX := $(if $(filter 1,$(TEST)),-test)
B := build/sms$(SFX)
R := r2r/sms$(SFX)
G := gen/sms

TARGET := +sms
CFLAGS := $(TARGET) -compiler=sdcc -SO2 -D__SMS__ -D__fastcall__= \
	-Isrc -Isrc/platform-specific -Igen -I$(G) -Isrc/sms -Isrc/atari \
	$(if $(filter 1,$(TEST)),-DTEST_BUILD -DTEST_NO_NET) $(XFLAGS)
ASFLAGS := -Ca-I$(G) -Ca-Isrc/sms
LDFLAGS := $(TARGET) -compiler=sdcc -m -create-app \
	-pragma-define:CRT_INITIALIZE_BSS=1 -pragma-define:CRT_ENABLE_STDIO=0 \
	-pragma-define:CLIB_FOPEN_MAX=0 -pragma-redirect:fputc_cons=l_ret
.DEFAULT_GOAL := all
HDRS := $(wildcard src/*.h src/platform-specific/*.h src/sms/*.h) gen/server.h
INCS := $(G)/z80car.inc $(G)/race.inc $(G)/wfar.inc $(G)/efar.inc

SRC := src/sms/plat.c src/sms/race.c src/sms/run.c src/sms/scr.c src/sms/input.c src/atari/rigauto.c \
	$(if $(filter 1,$(TEST)),src/test.c $(G)/testtrack.asm,src/main.c src/net.c src/ui.c src/menus.c src/room.c src/drive.c src/appkey.c src/sms/nsbox.c src/sms/nslink.asm) \
	src/sms/map.asm src/sms/disp.asm src/sms/road.asm src/sms/sprites.asm src/sms/snd.asm src/sms/words.asm src/z80/car.asm src/z80/others.asm \
	$(G)/tables.asm $(G)/racedata.asm $(G)/loop.asm $(G)/sprites.asm $(G)/cuts.asm
OBJ := $(patsubst %,$(B)/%.o,$(basename $(SRC)))
SCAN := $(patsubst %,$(B)/%.scan,$(basename $(filter %.c,$(SRC))))

# the flags, kept: when they change (XFLAGS), everything builds again
$(B)/flags: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(ASFLAGS)' | cmp -s - $@ || echo '$(CFLAGS) $(ASFLAGS)' > $@

$(B)/%.o: %.c $(HDRS) $(B)/flags
	@mkdir -p $(dir $@)
	$(ZCC) $(CFLAGS) -c -o $@ $<
$(B)/%.o: %.asm $(INCS) $(B)/flags
	@mkdir -p $(dir $@)
	$(ZCC) $(CFLAGS) $(ASFLAGS) -c -o $@ $<

$(B)/f1.sms: $(OBJ) tools/sms/build.mk
	$(ZCC) $(LDFLAGS) -o $(B)/f1 $(OBJ)

all: $(R)/f1.sms $(SCAN)

# zsdcc's lost compare (`if (a != b) { b = a; ...` keeps a - b): every C
# file's assembly is looked through, and the build fails on one
$(B)/%.scan: %.c $(HDRS) $(B)/flags tools/z80/subscan.py
	@mkdir -p $(dir $@)
	@$(ZCC) $(CFLAGS) -a -o $(B)/$*.scan.asm $< 2> /dev/null
	@python3 tools/z80/subscan.py $(B)/$*.scan.asm > $@ || { cat $@; rm -f $@; exit 1; }

$(R)/f1.sms: $(B)/f1.sms tools/sms/mkrom.py
	@mkdir -p $(R)
	python3 tools/sms/mkrom.py $(B) $@ $(B)/f1_LOOPA.bin $(B)/f1_LOOPB.bin $(B)/f1_RDATA.bin $(B)/f1_CARS.bin $(B)/f1_SPRB.bin
	cp $(B)/f1.map $(R)/f1.map

.PHONY: all FORCE
FORCE:
