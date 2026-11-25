PrefixMacros regression-test inputs

Sample source files for exercising the prefix macros, one per language:
HLASM (test.asm), REXX (test.exec, test-end.exec), ooRexx (test.orx),
NetRexx (test.nrx), PL/I (test.pli, test-end.pli).

Where they were tested: in CRXTHE (THE with Regina) only, using
test-profile.the, which loads CRXTHE's Regina defaults, then THE's XEDIT
compatibility settings (set compat xedit), then the prefix synonyms from
setup\pfx.the. The XEDIT versions of the macros have not been run under
z/VM XEDIT; they were checked for syntax only.

Correction: the message of commit 0642580, which added these files, says
they were tested "in THE and XEDIT". That is wrong; the testing was in
CRXTHE (THE) only, as described above.
