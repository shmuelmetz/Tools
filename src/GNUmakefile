# GNUmakefile -- TAPETOOLS: xmiread, xmiwrite and fdrread
#
#   release zip the tools, their code pages and test builder, with
#           TAPETOOLS.md as README.md and the license, into
#           out/TAPETOOLS-<version>.zip (version from the newest
#           TAPETOOLS-* tag, else the commit)
#
# Written by Claude (Opus 5.5), 8 Dec 2026, for Seymour J. Metz (Shmuel).

FILES := fdrread.py fdrread.rex fdrread.cls xmiread.py xmiread.rex \
         xmiread.cls xmiwrite.py xmiwrite.rex xmiwrite.cls toolutil.py \
         toolutil.cls wylbur.py wylbur.cls xmiread-test/mktest.py xmiread-codepages/mkcp.rex \
         $(sort $(wildcard xmiread-codepages/cp*.txt))
VERSION := $(patsubst TAPETOOLS-%,%,$(shell git describe --tags --match 'TAPETOOLS-*' --always 2>/dev/null))
STAGE := out/stage

.PHONY: release
release:
	rm -rf $(STAGE) out/TAPETOOLS-$(VERSION).zip
	mkdir -p $(STAGE)/src/xmiread-test $(STAGE)/src/xmiread-codepages
	for f in $(FILES); do cp $$f $(STAGE)/src/$$f; done
	cp TAPETOOLS.md $(STAGE)/README.md
	cp ../LICENSE $(STAGE)/LICENSE
	cd $(STAGE) && zip -q -X ../TAPETOOLS-$(VERSION).zip README.md LICENSE $(addprefix src/,$(FILES))
	rm -rf $(STAGE)
	@echo "wrote out/TAPETOOLS-$(VERSION).zip; attach it to the GitHub release TAPETOOLS-$(VERSION)"
