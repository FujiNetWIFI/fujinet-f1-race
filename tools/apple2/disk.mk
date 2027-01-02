# disk.mk -- the Apple II's disk (the top-level Makefile's `make apple2`, in
# the defoogi container): ProDOS, and one program for each kind of them:
# F1.SYSTEM (tools/a2loader), which ProDOS starts, F1G (the IIgs's:
# tools/apple2gs/build.mk), F1H and F1D (tools/apple2/build.mk). 800K: a
# FujiNet has it in its first drive for any Apple II. TEST=1 as theirs.

T      := $(if $(filter 1,$(TEST)),-test,)
R      := r2r/apple2$(T)
A      := build/apple2$(T)
G      := build/apple2gs$(T)
PRODOS := _cache/apple2/PRODOS8-2.4.3.po
FILES  := $(G)/loader.bin:F1.SYSTEM $(G)/f1.bin:F1G $(A)/h/f1.bin:F1H $(A)/d/f1.bin:F1D

all: $(R)/f1.po

$(R)/f1.po: $(foreach f,$(FILES),$(firstword $(subst :, ,$(f)))) $(PRODOS) tools/apple2/disk.mk
	@mkdir -p $(R)
	@rm -f $@
	acx create -d $@ --format $(PRODOS) --prodos --size=800kb --name=F1
	ac -d $@ BASIC.SYSTEM
	ac -p $@ F1.SYSTEM SYS 0x2000 < $(G)/loader.bin
	ac -p $@ F1G BIN 0x0803 < $(G)/f1.bin
	ac -p $@ F1H BIN 0x6000 < $(A)/h/f1.bin
	ac -p $@ F1D BIN 0x6000 < $(A)/d/f1.bin
	@ac -l $@ | tail -7
	@for f in $(FILES); do \
	  ac -g $@ $${f#*:} | cmp - $${f%%:*} || { echo "$@: $${f#*:} is not whole (the disk is full?)"; rm -f $@; exit 1; }; done

.PHONY: all
