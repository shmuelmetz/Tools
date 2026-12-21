# NIH WYLBUR and SuperWylbur: command syntax compared

A comparison chart of two editors: NIH WYLBUR (public domain) and
SuperWylbur (SuperWylbur Systems Inc). Written for the Wylbur project in
[zOS-clones](https://github.com/shmuelmetz/zOS-clones/tree/main/wylbur),
but kept here because it describes the old products, not the new one.

Draft by Claude (Opus 5.5), 21 December 2026. Covers every command and
short form in the NIH manual. SuperWylbur's own additions are listed only
where they bear on a conflict.

Sources:

- NIH: *WYLBUR Reference Manual*, Computer Center Branch, Division of
  Computer Research and Technology, National Institutes of Health,
  February 1978 (Bitsavers, `pdf/nih/WYLBUR_Reference_Manual_Feb78.pdf`).
  It is an introductory manual for typewriter terminals. It describes no
  pattern language and no macro language.
- Argonne: *WYLBUR Reference Manual*, ANL-AMD-TM-294, Argonne National
  Laboratory, April 1977 (OSTI 5425166), for procedures only; see that
  section.
- SuperWylbur: SSI manuals, Version 4.3, September 1996: *Command Guide*
  (the syntax of each command, and the table of abbreviations), *Text
  Editing* (ranges, patterns, SAVE and USE), *Job Entry and Retrieval* and
  *Macro Programming and User Panels*.

NIH later rewrote WYLBUR, and retired it at the end of 2009. Two later
NIH documents are in a
2004 web archive of NIH's publications site (webharvest.gov): *Quick
Introduction to WYLBUR* (CIT154, 2002) and *WYLBUR Edit Format Utility
Package* (CIT004, January 2001). The first is a beginner's tour, and the
second is about the EDSUTIL program and subroutines for edit-format data
sets, so neither adds to the syntax compared here. The manuals that would
(*General Editing*, *Command Procedures*, *Reference Handbook*) were sold
in print only and are not on line. Which of these documents describe the
rewritten WYLBUR, and which the original, is not known. For the editing
syntax, NIH as it stood in 1978 is all that can be compared.

## Columns

- **Same**: same text, same meaning.
- **NIH only** / **SW only**: the other has no such form.
- **Conflict**: the same text would mean different things, or one rejects
  what the other needs.

## Ranges

| Form | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `1/10`, `F/10`, `FIRST/LAST`, `ALL` | yes | yes | Same |
| Disjoint list `10.2,12,16/22` | yes, at most ten numbers | yes | Same (NIH's limit of ten need not be kept) |
| `END`: the integer just above LAST | yes | yes (a *line* may be `CURRENT` or `END`) | Same |
| Relative lines `72-3/+7`, `1753.92/+5` | not described | yes | SW only |
| `'string' IN range` | yes | yes | Same |
| `'string'` with no `IN` | yes: its examples include `LIST 'DATA'` | yes: all lines are searched | Same |
| `NOT 'string'` | yes | yes (NOT is a pattern operator) | Same |
| Either quote, doubled to include it | yes | yes | Same |
| Columns: `'INTEGER' 10/30`, `'NIH' 15` | yes | yes | Same |
| Instances of lines: `'INTEGER' (1,3,5/10) IN ALL` | yes | no; SW uses ordinals: `1ST OF 'X'`, `EVERY 2ND`, `1ST AFTER` | **Conflict**: 1 below |
| Ordinals, `AFTER`, `BEFORE`, `BETWEEN`, `EVERY` | no | yes | SW only |
| Patterns: `DIGIT`, `LETTER*2/6`, `AND`, `OR`, `THRU` | no | yes | SW only |
| Case-blind search: `UPLOW 'string'` | no (SET UPLOW is for typing) | yes | SW only |

## CHANGE

| Form | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `CHANGE target TO replacement IN range` | yes | yes | Same |
| `CHANGE target IN range USING range` | yes | yes, plus `REPEAT`, `DELETE` | Same |
| Target by columns `3/6`, or insertion before a column `3` | yes | yes | Same |
| Target with columns: `'BC' 5/8` | yes | yes | Same |
| Target instance in each line: `'C' (2)`, `'c' 8/50 (2)` | yes | no instance list | **Conflict**: 1 below |
| Replacement: quoted string | yes | yes | Same |
| Replacement: incremented integer `1`, `0+5`, `' 15'-5`; `LINE` | yes | yes (`integer + integer`, `LINE`, `UNTIL`) | Same; negative increments to check |
| Replacement: `UPPER`, `LOWER` | yes | yes, plus `UNDERLINE` | Same |
| `NOLIST` | yes | yes, plus `NOTEXT` | Same |
| `AND target TO replacement`, `HEX`, `STRING`, `SUBSTRING`, `LENGTH`, `NOLENGTH` | no | yes | SW only |

## Other editing commands

| Command | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `COLLECT [line] [BY n] [UNNUMBERED or NUMBERED]` | yes | yes, plus a temporary, `MERGE`, `OVERLAY`, `COMMAND` | Same |
| `LIST range [UNNUMBERED] [CC] [DOUBLE] [CLEAN] [MARKER=c]` | yes | yes, plus many options | Same |
| `DELETE`, `INSERT`, `REPLACE` with a range | yes | yes | Same |
| `SUPPLANT` | yes | no such command | NIH only |
| `COPY range TO line [BY n]` | yes | yes; also `AFTER`, `BEFORE`, `AND`, `MERGE`, `OVERLAY`, `DITTO` | Same |
| `COPY range TO line FROM dsn ON vol` (lines from a saved data set) | yes | not in COPY's syntax; SW reads other data sets with `USE FROM` into named temporaries | NIH only (to check) |
| `MOVE range TO line [BY n]` | yes | yes, with the same additions as COPY | Same |
| `MODIFY range` | yes | yes | Same |
| `ALIGN`, `JUSTIFY` with `INDENT=n+m`, `MARKER=c`, `LENGTH=n`, `SPACE`, `EVEN` | yes | yes, plus `STOP=`, `HYPHENATE` | Same |
| `CENTER` | yes | yes | Same |
| `NUMBER line BY n` | yes | yes, plus `AT` | Same |
| `CLEAR TEXT` | yes | `CLEAR` | Same in effect (to check) |

## Data sets

| Command | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `SAVE name [ON vol] [SCRATCH] [CARD] [PRINT] [NUMBERED]` | the data set name follows SAVE | the data set name follows `INTO`; a temporary follows `TEMP` (`SAVE TEMP x INTO y`) | **Conflict** in form: 3 below |
| `USE name [ON vol]` | the name follows USE | `USE FROM name`; `USE TEMPORARY t FROM name` | **Conflict** in form: 3 below |
| `SCRATCH name ON vol` | yes | yes | Same |
| `SET PREFIX`, `SET VOLUME`, `SHOW VOLUME`, `SHOW DSNAMES` | yes | yes | Same |
| `FIND DSNAMES [LIKE x] [ON vol] [PAST] [REMEMBER or FORGET]`, `FIND DSNAME=x` | yes: finds data sets, including migrated ones | `FIND` searches the *text* for a pattern; data sets are found by `FINDDSN` and `SHOW DSNAMES ... PAST` | **Conflict**: 2 below |
| `RETRIEVE` (a migrated data set) | yes | yes | Same purpose; NIH's operands are NIH accounting |
| `SET KEYWORD` (data set passwords) | yes | `SET PROTECT` | NIH only |

## Jobs and output

| Command | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `RUN [HOLD] [NOTIFY]`, `FETCH job`, `PRINT job`, `PURGE job`, `LOCATE job`, `ROUTE job` | yes | yes (and `SUBMIT`) | Same |
| `LIST OFFLINE`, `PUNCH` | yes | yes | Same command; options differ |
| NIH accounting and site options: `BOX=`, `ACCOUNT=`, `INITIALS=`, `DISCOUNT`, `QUICK`, `LEVEL=`, `REMOTE=`, `FORMS=`, `TRAIN=` | yes | SW has `ACCOUNT acct`, `REMOTE dest`, `FORMS n`, `ROOM room`, written without `=` | NIH only, or Same with `=`: 5 below |
| `SET JOB`, `SET LEVEL`, `SET NOPURGE`, `SET DISCOUNT`, `SET QUICK`, `SET BOX`, `SHOW RUN`, `SHOW PRINT` | yes | no | NIH only (NIH's 1978 billing and print rooms) |

How jobs run on a PC is still an open decision in wylbur.md, so these may
matter only to a z/OS back end.

## SET and SHOW

| Command | NIH 1978 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `SET LENGTH`, `SET TABS`, `SET UPLOW`, `SET BACK`, `SET NOTALK` | yes | yes (`SET NO TALK`) | Same |
| `SET LENGTH = 30`, `SET LENGTH=40` | yes | `SET LENGTH n` in the syntax | 5 below |
| `SET TERMINAL ...`, `SET DELTA` | yes | no (SW has `SHOW TERMINAL`) | NIH only (typewriter terminals) |
| `SHOW COUNT`, `SHOW PORT`, `SHOW TIME`, `SHOW SIZE`, `SHOW COLUMNS`, `SHOW STATUS` | yes | yes | Same |

## Short forms

NIH's Appendix A (page 101) pairs each word with its short form; the
pairs below were checked against the page image.

SuperWylbur's rule is different: a word may be cut anywhere between its
minimum abbreviation and its full length (JUS, JUST, JUSTI). So most NIH
short forms are also valid SuperWylbur truncations (INS for INSERT, whose
minimum is I; UPP for UPPER, minimum UP; KEY for KEYWORD, minimum K).

| NIH short form | NIH meaning | SuperWylbur meaning | Class |
|---|---|---|---|
| `SH` | SHOW | SHORT (SHOW is `SHO`) | **Conflict** |
| `OUT` | OUTPUT | OUTCLASS | **Conflict** in job operands |
| `REM` | REMEMBER and REMOTE | REMOTE | Conflict only for REMEMBER, an NIH-only option of FIND |
| `NUM` | NUMBER, and NUMBERED | NUMBER (NUMBERED is `NUMD`) | Conflict only as the COLLECT option |
| `B` | BOX | BACKWARD | Operands of different commands; to check |
| `C` | COLLECT (a command) | CURRENT (a line) | Different places in a command: none |
| `COL` | COLLECT, and COLUMN(S) | COLLECT (COLUMNS is `COLS`) | Conflict only where a column keyword is allowed |
| `CUR` | CURRENT | a truncation of CURRENT, and also CURSORPOSN | Same in a range |
| `INIT` | INITIALS | INITIAL | NIH-only operand; none in practice |
| `BKSP`, `CTL` | BACKSPACE, CONTROL | `BSP`, `CNTL` | NIH only (add as synonyms) |
| `DEN`, `DISC`, `ESC`, `FAST`, `FOR`, `FF`, `IGN`, `NODISC`, `NOF`, `SLOW`, `SUP` | NIH-only words, or FASTLIST and SLOWLIST | not defined | NIH only |
| ACC, AFT, ALI, BEF, CEN, CH, CLR, DEL, DSN, DSNS, EXC, FET, IND, INS, JUS, KEY, L, LEN, LEV, LOC, LOW, MAR, MER, MOD, NOL, OFF, OPER, OPR, PRE, PRT, PUN, REP, RET, RTN, SCR, SP, SUG, TERM, UNN, UPP, VOL, WID; F and L as FIRST and LAST; the not sign for NOT | the word | the same word | Same |

## Procedures (macros)

NIH's 1978 manual does not describe procedures. NIH documented them
later in *Wylbur Command Procedures* (NIH Computer Center, December
1980), which is cited in the literature but is not on line; NIH's 2002
*Quick Introduction* says only that the facility exists. NIH's own
procedure syntax therefore cannot be compared yet.

The nearest available relative is the preprocessor in Argonne's *WYLBUR
Reference Manual* (ANL-AMD-TM-294, April 1977, on OSTI). Argonne took
its WYLBUR from SLAC and Stanford; its preface says the NIH MVT version
was installed at SLAC in 1970 and that some extensions were first
written at NIH and Columbia, without saying which. So the table below
compares the Stanford/Argonne preprocessor, not NIH's procedures.

| Feature | Argonne 1977 (Stanford) | SuperWylbur 4.3 | Class |
|---|---|---|---|
| Procedure file | execute file, run by `EXEC` | macro, run by `CALL`, `EXECUTE`, or as a command | Different words; `EXECUTE`/`EXEC` exists in both |
| Substitution into commands | any escape character the user picks with `SET ESCAPE`; also `SET SKIP`, `SET RESCAN` | fixed `%(expr)` and `%%(expr)` (quoted) | **Conflict**: SW has no SET ESCAPE; a procedure using `%` as its escape may work in SW, any other character will not |
| Variables | 30 predeclared: `N0`-`N9` integer, `W0`-`W9` line number, `S0`-`S9` string; set by `SET VALUE` | any name, `LOCAL` or `GLOBAL`; set by `LET` | Names fit SW; `SET VALUE` is Argonne only |
| System values | keyword variables: `DATE`, `JOBNO`, `LENGTH`, `PREFIX`, `USER`, `VOLUME`, `FIRST`, `LAST`, `CURRENT`, ... | functions whose names begin with a period: `.ACCOUNT`, `.WIDTH`, ... (about 160) | Different spelling for the same idea |
| Conditional | `IF (expr relop expr) command`, relops written `LT`, `GT`, ... | `IF (expression) [THEN] command`, `ELSE`; relops `<` or `.LT`, ... | Same form; the bare relops `LT`, `GT` are Argonne only |
| Branching and loops | `IF (...) EXEC n`: go to line *n* of the execute file | `GO TO` label, `DO WHILE`, `LOOP FROM ... TO`, `SELECT`/`WHEN`/`OTHERWISE` | SW adds structured statements; `EXEC n` as a branch to check |
| Terminal input | `READ` | functions and user panels | Argonne only |
| Hex constants | `N'FFF'`, `W'FFF'`, `S'C8C9'` | `HEX` in CHANGE; others to check | to check |

What this suggests for one grammar: the Stanford/Argonne preprocessor is
an add-on to the command language (text substitution, a few SET commands
and IF), while SuperWylbur's is a full macro language. Most of the
Stanford forms can be accepted beside SuperWylbur's, as before by the
words used: `SET VALUE`, `READ`, the relops `LT` and `GT` inside IF's
parentheses, and `EXEC n` inside an execute file. The one real choice is
the substitution character: a procedure that set its own escape character
needs either `SET ESCAPE` support or conversion. Whether NIH's 1980
procedures follow Stanford's model is not known until that manual is
found.

## The conflicts, and whether the grammar can settle them

1. **Instance lists**, `'C' (2)` and `'X' (1,3) IN ALL`. In SW,
   parentheses group parts of a pattern (`DIGIT AND NOT ('8' OR '9')`),
   and a string followed by a group is concatenation. If SW never puts a
   bare integer or integer range inside pattern parentheses, then
   `( integer {, integer | integer/integer} )` right after a string or its
   columns can mean instances in both dialects, and anything else in
   parentheses is grouping.
2. **FIND**. NIH `FIND DSNAMES` and `FIND DSNAME=` find data sets; SW
   `FIND` searches the text. If DSNAME and DSNAMES are not pattern words
   in SW, then `FIND DSNAMES ...` and `FIND DSNAME=...` can mean the NIH
   command in both dialects, and every other `FIND` the SW one.
3. **SAVE name, USE name**. NIH puts the data set name right after the
   command; SW uses `INTO` and `FROM`, and keeps the bare word for
   keywords (`SAVE REMOVE`, `USE ... DEFAULT`) and for temporaries after
   `TEMP`. Since SW's documented syntax never has a bare data set name
   there, one grammar can take one: a word that is not one of the
   command's keywords is a data set name. A data set whose name is also a
   keyword (one called REMOVE) needs `INTO` or `FROM`, as in SW.
4. **The short forms SH and OUT**, and perhaps REM for REMEMBER and NUM
   for NUMBERED. These cannot be settled by grammar: the same word stands
   in the same place with a different meaning. They are the only real
   dialect choices found. Either keep SW's meanings and let an NIH table
   of short forms map `SH` to SHOW and `OUT` to OUTPUT, or require the
   longer forms (`SHO`, `OUTP`) in both.
5. **keyword=value**. NIH writes `ACCOUNT=aaaa` and `SET LENGTH=40`; SW
   writes `ACCOUNT acct` and `SET LENGTH n`, but also `MARKER=`,
   `INDENT=` and `LENGTH=` in ALIGN and JUSTIFY, and `user=bobby` in
   FETCH. Accepting both `KEYWORD value` and `KEYWORD=value` for every
   operand settles it, unless `=` means something else in some operand.

## Answer so far

The two dialects can coexist almost entirely in one grammar. Every NIH
1978 command is the same in SuperWylbur, absent from it (and so free to
add), or different in a way a parser can recognize from the words used:
instance lists, `FIND DSNAMES`, SAVE and USE with a bare name, and `=`.
Only a few short forms (`SH`, `OUT`, perhaps `REM` and `NUM`) mean
different things in the same place. They are the whole case for a
run-time option, and a small one: a table of short forms, chosen per user
or per macro, covers them without a separate NIH mode.

Still to check:

- that SW never puts a bare integer in pattern parentheses, and has no
  pattern word DSNAME or DSNAMES;
- whether SW accepts `=` in every `KEYWORD value` operand;
- whether SW's COPY can take lines from a saved data set;
- what NIH's rewritten WYLBUR changed, and which NIH manuals describe it
  rather than the original.
- NIH's *Wylbur Command Procedures* (December 1980): find a copy, and
  compare it with the procedures section; it may describe the original
  NIH WYLBUR rather than the rewrite.
