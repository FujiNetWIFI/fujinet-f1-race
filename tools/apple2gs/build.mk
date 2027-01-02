# build.mk -- FujiNet F1 Racer for the Apple IIgs (cc65, in the defoogi
# container: the top-level Makefile's `make apple2gs` runs it). A ProDOS 8
# disk of 140K: F1.SYSTEM (tools/a2loader), which ProDOS starts, and F1G, the
# game (src/apple2gs/f1.cfg). The car, the other cars and the screens'
# C are shared with the other machines.
#
#   ... TEST=1    the test build: no server, the circuits built in, the
#                 rigs' hooks (src/test.c, tools/gssim)

T      := $(if $(filter 1,$(TEST)),-test,)
B      := build/apple2gs$(T)
R      := r2r/apple2gs$(T)
GEN    := gen/apple2gs
FNLIB  := _cache/fujinet-lib/$(FUJINET_LIB)-apple2
PRODOS := _cache/apple2/PRODOS8-2.4.3.po
CFG    := src/apple2gs/f1.cfg

CFLAGS := -t apple2 -Os -Cl -O --cpu 6502 -DAPPLE2GS \
	-I src -I src/platform-specific -I src/apple2gs -I gen -I $(FNLIB)
AFLAGS := -t apple2 -D APPLE2GS -I src/apple2gs -I src/atari -I $(GEN)

C := src/apple2gs/race.c src/apple2gs/plat.c src/apple2gs/scr.c src/apple2gs/input.c src/atari/rigauto.c
S := src/apple2gs/engine.s src/apple2gs/low.s src/apple2gs/run.s src/apple2gs/snd.s src/apple2gs/bufs.s \
	src/atari/car.s src/atari/others.s $(GEN)/engtab.s $(GEN)/tables.s
ifeq ($(TEST),1)
  CFLAGS += -DTEST_BUILD -DTEST_NO_NET
  AFLAGS += -D TEST_NO_NET
  C += src/test.c
  S += $(GEN)/testtracks.s
else
  C += src/main.c src/net.c src/drive.c src/ui.c src/menus.c src/room.c src/appkey.c src/apple2gs/nslink.c
  S += src/apple2gs/link.s
endif
CFLAGS += $(XFLAGS)
AFLAGS += $(patsubst -D%,-D %,$(filter -D%,$(XFLAGS)))

# below the engine's pages, and in the language card: what has no call in a
# frame of the race
LOW_C := src/main.c src/appkey.c src/menus.c src/apple2gs/nslink.c src/apple2gs/plat.c
LC_C  := src/apple2gs/input.c src/apple2gs/scr.c src/ui.c
# (what these keep: in the engine's pages)
PAGE_C := src/room.c src/net.c

HDR := $(wildcard src/*.h src/platform-specific/*.h src/apple2gs/*.h src/apple2gs/*.inc src/atari/*.inc $(GEN)/*.inc) gen/server.h
OBJ := $(patsubst %,$(B)/%.o,$(C) $(S))

all: $(R)/f1.po

# the flags, kept: when they change (XFLAGS), everything builds again
$(B)/flags: FORCE
	@mkdir -p $(B)
	@echo '$(CFLAGS) $(AFLAGS)' | cmp -s - $@ || echo '$(CFLAGS) $(AFLAGS)' > $@

$(B)/%.c.o: %.c $(HDR) tools/apple2gs/build.mk $(B)/flags
	@mkdir -p $(dir $@)
	cl65 $(CFLAGS) $(if $(filter $<,$(LOW_C)),--code-name LOWCODE --rodata-name LOWDATA) $(if $(filter $<,$(LC_C)),--code-name LC) $(if $(filter $<,$(PAGE_C)),--bss-name BSSG) -c -o $@ $<

$(B)/%.s.o: %.s $(HDR) tools/apple2gs/build.mk $(B)/flags
	@mkdir -p $(dir $@)
	ca65 $(AFLAGS) -o $@ $<

$(B)/f1.bin: $(OBJ) $(CFG)
	cl65 -t apple2 -C $(CFG) -vm -m $(B)/f1.map -Ln $(B)/f1.lbl -o $@ $(OBJ) \
	  --lib-path $(FNLIB) fujinet-apple2-$(FUJINET_LIB).lib
	@grep -A40 '^Segment list' $(B)/f1.map | grep -E '^(B1CODE|B1DATA|B1BSS|LCDATA|E0DATA|BSSG|LOWCODE|LOWDATA|DATA|BSS2|CODE|RODATA|ONCE|LC|HIGH|BSS) ' | awk '{printf "  %-8s %s-%s %s\n", $$1, $$2, $$3, $$4}'

$(B)/loader.bin: tools/a2loader/loader.s tools/a2loader/loader.cfg
	@mkdir -p $(B)
	ca65 -o $(B)/loader.o tools/a2loader/loader.s
	ld65 -C tools/a2loader/loader.cfg -o $@ $(B)/loader.o

# ProDOS boots the first .SYSTEM file on the disk. (A program's address is
# only told: the loader knows it.)
$(R)/f1.po: $(B)/f1.bin $(B)/loader.bin $(PRODOS)
	@mkdir -p $(R)
	@rm -f $@
	acx create -d $@ --format $(PRODOS) --prodos --size=140kb --name=F1
	ac -d $@ BASIC.SYSTEM
	ac -p $@ F1.SYSTEM SYS 0x2000 < $(B)/loader.bin
	ac -p $@ F1G BIN 0x0803 < $(B)/f1.bin
	@ac -l $@ | tail -5
	@for f in $(B)/loader.bin:F1.SYSTEM $(B)/f1.bin:F1G; do \
	  ac -g $@ $${f#*:} | cmp - $${f%%:*} || { echo "$@: $${f#*:} is not whole (the disk is full?)"; rm -f $@; exit 1; }; done

.PHONY: all FORCE
