# build.mk -- FujiNet F1 Racer for MS-DOS (make msdos), with Open Watcom
# (small model, 8086 instructions). The whole make runs in the defoogi
# container (the Makefile): wcc, wasm, wlink, python3 and mtools are there.
#
#   F1.EXE        CGA's four colours (src/msdos/bit)
#   F1JR.EXE      the PCjr's and the Tandy 1000's sixteen (src/msdos/bit)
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

HDRS := $(wildcard src/*.h src/platform-specific/*.h src/msdos/*.h src/msdos/*/*.h) \
	gen/server.h gen/msdos/cartab.h $(wildcard gen/msdos/*/*.h)

SRC := $(or $(strip $(TESTSRC)),src/main.c src/menus.c src/appkey.c src/net.c src/room.c src/ui.c src/drive.c $(if $(filter 1,$(AUTO)),src/atari/rigauto.c)) \
	src/msdos/plat.c src/msdos/input.c src/msdos/nstrans.c src/msdos/fbnet.c src/msdos/fbport.c \
	src/msdos/lobby.c src/msdos/race.c src/msdos/car.c src/msdos/run.c \
	gen/msdos/cartab.c \
	src/msdos/uartisr.asm src/msdos/fbasm.asm src/msdos/timer.asm

.PHONY: all engdos FORCE
all: $(B)/f1.img

# $(1) the screen, $(2) the program's name, $(3) its defines, $(4) its source's
# folder under src/msdos, $(5) the shared files that not all have, $(6) its stack
define PROG
$(1)_DIR := $(B)/$(1)
$(1)_ENG := src/msdos/$(4)/eng.c gen/msdos/$(1)/$(4)tab.c
$(1)_SRC := $(SRC) $(5) $(filter-out %eng.c,$(sort $(wildcard src/msdos/$(4)/*.c src/msdos/$(4)/*.asm))) $$($(1)_ENG)
$(1)_OBJ := $$(patsubst %,$$($(1)_DIR)/%.o,$$($(1)_SRC))
$(1)_CF := $(CBASE) -i=src/msdos/$(4) -i=gen/msdos/$(1) $(addprefix -D,$(3))
$(1)_AF := $(ABASE) -i=gen/msdos/$(1) $(addprefix -d,$(3))

$$($(1)_DIR)/flags: FORCE
	@mkdir -p $$(dir $$@)
	@echo '$$($(1)_CF) | $$($(1)_AF)' | cmp -s - $$@ || \
	    echo '$$($(1)_CF) | $$($(1)_AF)' > $$@

# (the picture's C is made for speed)
$$($(1)_DIR)/src/msdos/$(4)/eng.c.o $$($(1)_DIR)/src/msdos/car.c.o: FAST := -otexan

$$($(1)_DIR)/%.c.o: %.c $$($(1)_DIR)/flags $(HDRS)
	@mkdir -p $$(dir $$@)
	wcc $$($(1)_CF) $$(FAST) -fo=$$@ $$<

$$($(1)_DIR)/%.asm.o: %.asm $$($(1)_DIR)/flags gen/msdos/$(1)/$(4)tab.inc
	@mkdir -p $$(dir $$@)
	wasm $$($(1)_AF) -fo=$$@ $$<

$(B)/$(2).exe: $$($(1)_OBJ)
	wlink option quiet system dos option map=$(B)/$(2).map option stack=$(6) \
	    disable 1014 name $$@ file {$$^} libpath $(FNLIB) library fujinet-msdos-$(FUJINET_LIB).lib

# its engine alone, for server/cmd/vgacheck (tools/msdos/engcheck.sh)
$(1)_ENGO := $$(addprefix $$($(1)_DIR)/,$$(patsubst %,%.o,$$($(1)_ENG) $(wildcard src/msdos/$(4)/eng*.asm)) tools/msdos/engdos.c.o)
$(B)/eng$(1).exe: $$($(1)_ENGO)
	wlink option quiet system dos option map=$(B)/eng$(1).map option stack=4096 disable 1014 name $$@ file {$$^}
endef

$(eval $(call PROG,cga,f1,DOS_CGA SND_SUB=4,bit,src/msdos/snd.c,2048))
$(eval $(call PROG,jr,f1jr,DOS_JR SND_SUB=1,bit,src/msdos/sn.c,1536))
$(eval $(call PROG,vga,f1vga,DOS_VGA SND_SUB=4,vga,src/msdos/snd.c src/msdos/scr.c src/msdos/same.asm,4096))

EXES := $(B)/f1.exe $(B)/f1jr.exe $(B)/f1vga.exe

$(B)/f1sel.com: tools/msdos/f1sel.asm
	@mkdir -p $(B)
	wasm -zq -fo=$(B)/f1sel.o $<
	wlink option quiet format dos com name $@ file $(B)/f1sel.o

engdos: $(B)/engcga.exe $(B)/engjr.exe $(B)/engvga.exe

# (mformat -C makes the image anew each time)
$(B)/f1.img: $(EXES) $(B)/f1sel.com FORCE
	printf 'ECHO OFF\r\nF1SEL\r\n' > $(B)/autoexec.bat
	mformat -C -f 360 -v F1RACER -i $@.new ::
	mcopy -i $@.new $(B)/f1.exe ::F1.EXE
	mcopy -i $@.new $(B)/f1jr.exe ::F1JR.EXE
	mcopy -i $@.new $(B)/f1vga.exe ::F1VGA.EXE
	mcopy -i $@.new $(B)/f1sel.com ::F1SEL.COM
	mcopy -i $@.new $(B)/autoexec.bat ::AUTOEXEC.BAT
	mv $@.new $@
	@$(PYTHON) tools/msdos/memcheck.py $(B)
