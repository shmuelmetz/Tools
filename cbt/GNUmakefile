# GNUmakefile -- CBT Tape submissions: an XMIT file of a PDS for each
# package, with @FILENNN, $README, $LICENSE and the release zip folded as
# FB-80 members, built by cbtfile.rex (see cbtfile.cls), plus the @FILE
# text alone as <name>-@FILENNN.txt for the CBT Tape's editor.
#
#   all        TAPETOOLS and EDITMACROS
#   TAPETOOLS  out/TAPETOOLS.XMI from the newest TAPETOOLS-* release
#   EDITMACROS out/EDITMACROS.XMI from the newest PrefixMacros-* and
#              CaseMacros-* releases
#   install    copy out/ to the directory CBTDIR (an environment variable)
#
# Each submission is built from its packages' released zips (run
# `make release` at the tag first) and from the readmes and the license
# as they were at those tags, so it matches what was released.
#
# Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).

REXX ?= rexx
tag = $(shell git describe --tags --abbrev=0 --match '$(1)-*' 2>/dev/null)
ver = $(patsubst $(1)-%,%,$(call tag,$(1)))
T := $(call tag,TAPETOOLS)
P := $(call tag,PrefixMacros)
C := $(call tag,CaseMacros)

.PHONY: all TAPETOOLS EDITMACROS install clean
all: TAPETOOLS EDITMACROS

out:
	mkdir -p out/src

# git show <tag>:<path> > file: a file as it was released
TAPETOOLS: | out
	test -f ../src/out/$(T).zip || { echo "no ../src/out/$(T).zip: run make release in src at $(T)"; exit 1; }
	git show $(T):src/TAPETOOLS.md > out/src/TAPETOOLS.md
	git show $(T):LICENSE > out/src/LICENSE-TAPETOOLS
	$(REXX) cbtfile.rex out/TAPETOOLS.XMI DSN=SMETZ.TAPETOOL DESC=TAPETOOLS.txt \
	  LICENSE=out/src/LICENSE-TAPETOOLS 'README=$$README=out/src/TAPETOOLS.md' \
	  ZIP=TAPEZIP=../src/out/$(T).zip WORK=out/TAPETOOLS.members
	$(REXX) cbtfile.rex out/TAPETOOLS-@FILENNN.txt BOX=TAPETOOLS.txt

EDITMACROS: | out
	test -f ../PrefixMacros/out/$(P).zip || { echo "no ../PrefixMacros/out/$(P).zip: run make release there at $(P)"; exit 1; }
	test -f ../CaseMacros/out/$(C).zip || { echo "no ../CaseMacros/out/$(C).zip: run make release there at $(C)"; exit 1; }
	git show $(P):PrefixMacros/README.md > out/src/PrefixMacros.md
	git show $(C):CaseMacros/README.md > out/src/CaseMacros.md
	git show $(C):LICENSE > out/src/LICENSE-EDITMACROS
	$(REXX) cbtfile.rex out/EDITMACROS.XMI DSN=SMETZ.EDITMACS DESC=EDITMACROS.txt \
	  LICENSE=out/src/LICENSE-EDITMACROS \
	  'README=$$PREFIX=out/src/PrefixMacros.md' 'README=$$CASE=out/src/CaseMacros.md' \
	  ZIP=PFXZIP=../PrefixMacros/out/$(P).zip ZIP=CASEZIP=../CaseMacros/out/$(C).zip \
	  WORK=out/EDITMACROS.members
	$(REXX) cbtfile.rex out/EDITMACROS-@FILENNN.txt BOX=EDITMACROS.txt

install:
	test -n "$(CBTDIR)" || { echo "set CBTDIR to the directory for the CBT Tape submissions"; exit 1; }
	cp out/*.XMI out/*-@FILENNN.txt "$(CBTDIR)"

clean:
	rm -rf out
