# build.mk -- FujiNet F1 Racer for the Apple II (cc65, in the defoogi
# container: the top-level Makefile's `make apple2` runs it), less the IIgs,
# which has its own (tools/apple2gs/build.mk): two programs, F1H in hi-res
# for any of them with 64K, F1D in double hi-res for those with 128K. They
# are packed (server/cmd/a2pack) and put on the disk by the Makefile.
#
#   ... TEST=1    the test build: no server, the circuits built in, the
#                 rigs' hooks (src/test.c)

T      := $(if $(filter 1,$(TEST)),-test,)
GEN    := gen/apple2
FNLIB  := _cache/fujinet-lib/$(FUJINET_LIB)-apple2

all: build/apple2$(T)/h/f1.lc build/apple2$(T)/d/f1.lc

C := src/apple2gs/race.c src/apple2/plat.c src/apple2/boot.c src/apple2/scr.c src/apple2gs/input.c src/atari/rigauto.c
S := src/apple2/start.s src/apple2/engine.s src/apple2/low.s src/apple2/snd.s src/apple2/txt.s src/apple2gs/run.s \
	src/atari/car.s src/atari/others.s $(GEN)/tables.s
ifeq ($(TEST),1)
  C += src/test.c
  S += $(GEN)/testtracks.s
else
  C += src/main.c src/net.c src/drive.c src/ui.c src/menus.c src/room.c src/appkey.c src/apple2gs/nslink.c src/apple2/bus.c
  S += src/apple2gs/link.s src/apple2/sp.s
endif

# the screens' code (start.s: it is where the picture is, by turns), and what
# is in the language card beside the engine
UI_C  := src/menus.c src/room.c src/ui.c src/appkey.c src/apple2/scr.c src/apple2/boot.c src/apple2gs/input.c
LC_h  := src/drive.c
LC_d  :=
# (what these keep: over the circuit)
TOP_C := src/net.c src/room.c src/menus.c src/apple2gs/input.c

HDR := $(wildcard src/*.h src/platform-specific/*.h src/apple2/*.h src/apple2/*.inc src/atari/*.inc $(GEN)/*.inc $(GEN)/*/*.inc) gen/server.h

define program
B_$(1)      := build/apple2$(T)/$(1)
CFLAGS_$(1) := -t apple2 -Os -Cl -O --cpu 6502 -DAPPLE2 $(if $(filter d,$(1)),-DDHGR) $(if $(filter 1,$(TEST)),-DTEST_BUILD -DTEST_NO_NET) \
	-I src -I src/platform-specific -I src/apple2 -I gen -I $(FNLIB) $(XFLAGS)
AFLAGS_$(1) := -g -t apple2 -D APPLE2 $(if $(filter d,$(1)),-D DHGR) $(if $(filter 1,$(TEST)),-D TEST_NO_NET) \
	-I src/apple2 -I src/atari -I $(GEN) -I $(GEN)/$(2) $(patsubst -D%,-D %,$(filter -D%,$(XFLAGS)))
OBJ_$(1)    := $$(patsubst %,$$(B_$(1))/%.o,$(C) $(S) $(GEN)/$(2)/engtab.s)

$$(B_$(1))/flags: FORCE
	@mkdir -p $$(@D)
	@echo '$$(CFLAGS_$(1)) $$(AFLAGS_$(1)) $(LC_$(1))' | cmp -s - $$@ || echo '$$(CFLAGS_$(1)) $$(AFLAGS_$(1)) $(LC_$(1))' > $$@

$$(B_$(1))/%.c.o: %.c $(HDR) tools/apple2/build.mk $$(B_$(1))/flags
	@mkdir -p $$(@D)
	cl65 $$(CFLAGS_$(1)) $$(if $$(filter $$<,$(UI_C)),--code-name UICODE --rodata-name UICODE) $$(if $$(filter $$<,$(LC_$(1))),--code-name LC --rodata-name LC) $$(if $$(filter $$<,$(TOP_C)),--bss-name TOPBSS) -c -o $$@ $$<

$$(B_$(1))/%.s.o: %.s $(HDR) tools/apple2/build.mk $$(B_$(1))/flags
	@mkdir -p $$(@D)
	ca65 $$(AFLAGS_$(1)) -o $$@ $$<

$$(B_$(1))/f1.lc: $$(OBJ_$(1)) src/apple2/f1$(1).cfg
	cl65 -t apple2 -C src/apple2/f1$(1).cfg -vm -m $$(B_$(1))/f1.map -Ln $$(B_$(1))/f1.lbl -o $$(B_$(1))/f1 $$(OBJ_$(1)) \
	  --lib-path $(FNLIB) fujinet-apple2-$(FUJINET_LIB).lib || { rm -f $$@; exit 1; }
	@grep -A40 '^Segment list' $$(B_$(1))/f1.map | grep -E '^[A-Z]+[A-Z0-9]* ' | awk '{printf "  %-8s %s-%s %s\n", $$$$1, $$$$2, $$$$3, $$$$4}'
endef
$(eval $(call program,h,hgr))
$(eval $(call program,d,dhgr))

.PHONY: all FORCE
