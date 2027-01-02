# build.mk -- FujiNet F1 Racer for MS-DOS (make msdos), with Open Watcom
# (small model, 8086 instructions). The whole make runs in the defoogi
# container (the Makefile): wcc, wasm, wlink, python3 and mtools are there.
#
#   F1VGA.EXE     VGA's and MCGA's mode 13h (src/msdos/vga)
#   F1SEL.COM     AUTOEXEC.BAT's: types the one for the machine
#   -> build/msdos/f1.img, a 360K disk with no DOS on it
#
# Knobs: AUTO=1 (the rigs': hands for the car; build/msdos-auto), TEST=1 (src/test.c: no server; build/msdos-test), XFLAGS (the C's),
# AFLAGS (the assembly's). Flags are stamped: a change rebuilds.

FUJINET_LIB ?= 5.1.0
FNLIB := _cache/fujinet-lib/$(FUJINET_LIB)-msdos
B := build/msdos
PYTHON ?= python3

CBASE := -zq -ms -os -s -zp1 -0 -bt=dos -w3 -fr -D__MSDOS__ -D__fastcall__= \
	-i=src -i=src/platform-specific -i=gen -i=gen/msdos -i=src/msdos -i=$(FNLIB)
ABASE := -zq -0 -i=src/msdos

TESTSRC :=
ifeq ($(TEST),1)
  CBASE += -DTEST_BUILD -DTEST_NO_NET -DNO_APPKEYS
  B := build/msdos-test
  TESTSRC := src/test.c gen/msdos/testtrk.c
endif
ifeq ($(AUTO),1)
  CBASE += -DRIG_AUTO
  TESTSRC += $(if $(TESTSRC),src/atari/rigauto.c)
  ifneq ($(TEST),1)
    B := build/msdos-auto
  endif
endif
CBASE += $(XFLAGS)
ABASE += $(AFLAGS)

HDRS := $(wildcard src/*.h src/platform-specific/*.h src/msdos/*.h src/msdos/vga/*.h) \
	gen/server.h gen/msdos/cartab.h gen/msdos/vga/vgatab.h

SRC := $(or $(strip $(TESTSRC)),src/main.c src/menus.c src/appkey.c src/net.c src/room.c src/ui.c src/drive.c $(if $(filter 1,$(AUTO)),src/atari/rigauto.c)) \
	src/msdos/plat.c src/msdos/input.c src/msdos/nstrans.c src/msdos/fbnet.c src/msdos/fbport.c \
	src/msdos/lobby.c src/msdos/scr.c src/msdos/snd.c src/msdos/race.c src/msdos/car.c src/msdos/run.c \
	gen/msdos/cartab.c \
	src/msdos/uartisr.asm src/msdos/fbasm.asm src/msdos/timer.asm src/msdos/same.asm

.PHONY: all engdos FORCE
all: $(B)/f1.img

# $(1) the screen, $(2) the program's name, $(3) its defines
define PROG
$(1)_DIR := $(B)/$(1)
$(1)_SRC := $(SRC) $(filter-out %eng.c,$(sort $(wildcard src/msdos/$(1)/*.c src/msdos/$(1)/*.asm))) src/msdos/$(1)/eng.c gen/msdos/$(1)/$(1)tab.c
$(1)_OBJ := $$(patsubst %,$$($(1)_DIR)/%.o,$$($(1)_SRC))
$(1)_CF := $(CBASE) -i=src/msdos/$(1) -i=gen/msdos/$(1) $(addprefix -D,$(3))
$(1)_AF := $(ABASE) -i=gen/msdos/$(1) $(addprefix -d,$(3))

$$($(1)_DIR)/flags: FORCE
	@mkdir -p $$(dir $$@)
	@echo '$$($(1)_CF) | $$($(1)_AF)' | cmp -s - $$@ || \
	    echo '$$($(1)_CF) | $$($(1)_AF)' > $$@

# (the picture's C is made for speed)
$$($(1)_DIR)/src/msdos/$(1)/eng.c.o $$($(1)_DIR)/src/msdos/car.c.o: FAST := -otexan

$$($(1)_DIR)/%.c.o: %.c $$($(1)_DIR)/flags $(HDRS)
	@mkdir -p $$(dir $$@)
	wcc $$($(1)_CF) $$(FAST) -fo=$$@ $$<

$$($(1)_DIR)/%.asm.o: %.asm $$($(1)_DIR)/flags gen/msdos/$(1)/$(1)tab.inc
	@mkdir -p $$(dir $$@)
	wasm $$($(1)_AF) -fo=$$@ $$<

$(B)/$(2).exe: $$($(1)_OBJ)
	wlink option quiet system dos option map=$(B)/$(2).map option stack=4096 \
	    disable 1014 name $$@ file {$$^} libpath $(FNLIB) library fujinet-msdos-$(FUJINET_LIB).lib
endef

$(eval $(call PROG,vga,f1vga,DOS_VGA SND_SUB=4))

EXES := $(B)/f1vga.exe

$(B)/f1sel.com: tools/msdos/f1sel.asm
	@mkdir -p $(B)
	wasm -zq -fo=$(B)/f1sel.o $<
	wlink option quiet format dos com name $@ file $(B)/f1sel.o

# the engine alone, for server/cmd/vgacheck (tools/msdos/engcheck.sh)
ENG := $(addprefix $(B)/vga/,src/msdos/vga/eng.c.o $(patsubst %,%.o,$(wildcard src/msdos/vga/eng*.asm)) gen/msdos/vga/vgatab.c.o tools/msdos/engdos.c.o)
$(B)/engdos.exe: $(ENG)
	wlink option quiet system dos option map=$(B)/engdos.map option stack=4096 disable 1014 name $@ file {$^}
engdos: $(B)/engdos.exe

# (mformat -C makes the image anew each time)
$(B)/f1.img: $(EXES) $(B)/f1sel.com FORCE
	printf 'ECHO OFF\r\nF1SEL\r\n' > $(B)/autoexec.bat
	mformat -C -f 360 -v F1RACER -i $@.new ::
	mcopy -i $@.new $(B)/f1vga.exe ::F1VGA.EXE
	mcopy -i $@.new $(B)/f1sel.com ::F1SEL.COM
	mcopy -i $@.new $(B)/autoexec.bat ::AUTOEXEC.BAT
	mv $@.new $@
	@$(PYTHON) tools/msdos/memcheck.py $(B)
