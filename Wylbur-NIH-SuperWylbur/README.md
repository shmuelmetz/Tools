# NIH WYLBUR and SuperWylbur: command syntax compared

A comparison chart of two editors: NIH WYLBUR (public domain) and
SuperWylbur (SuperWylbur Systems Inc). Written for the Wylbur project in
[zOS-clones](https://github.com/shmuelmetz/zOS-clones/tree/main/wylbur),
but kept here because it describes the old products, not the new one.

Draft by Claude (Opus 5.5), 21 December 2026, from NIH's 1978 manual.
Revised by Claude (Opus 5.6), 23 December 2026, from NIH's December 1980
manuals. The revision covers ranges, patterns, CHANGE, the data set
commands, the short forms and procedures. SuperWylbur's own additions are
listed only where they bear on a conflict.

There were two NIH WYLBURs:

- The original was developed at Stanford, then modified and extended at
  NIH. The February 1978 manual describes it.
- **NIH Extended WYLBUR** was its successor. The December 1980 manuals say
  that it was completely developed, designed and implemented at NIH.

In the tables, "NIH 1980" is NIH Extended WYLBUR, and it is the one that
matters for compatibility. Where the 1978 manual differs, the table or a
note says so.

Sources:

- NIH 1980: eight manuals, NIH Computer Center, December 1980:
  *Fundamentals*, *Fundamentals Reference Handbook*, *General Editing*
  (GE), *Document Formatting*, *Batch Processing* (BP), *Command
  Procedures* (CP), *Reference Handbook* (RH) and *Master Index*.
  Andi Tepper Klorman supplied the scans.
  References below are to printed page numbers.
  The Reference Handbook gives the syntax of every command as a diagram.
- NIH 1978: *WYLBUR Reference Manual*, Computer Center Branch, Division of
  Computer Research and Technology, National Institutes of Health,
  February 1978 (Bitsavers, `pdf/nih/WYLBUR_Reference_Manual_Feb78.pdf`).
  It is an introductory manual for typewriter terminals. It describes no
  pattern language and no macro language.
- Argonne: *WYLBUR Reference Manual*, ANL-AMD-TM-294, Argonne National
  Laboratory, April 1977 (OSTI 5425166), for the Stanford kind of
  procedures only; see that section.
- SuperWylbur: SSI manuals, Version 4.3, September 1996: *Command Guide*
  (the syntax of each command, and the table of abbreviations), *Text
  Editing* (ranges, patterns, SAVE and USE), *Job Entry and Retrieval* and
  *Macro Programming and User Panels*.

NIH retired WYLBUR at the end of 2009. Two later NIH documents are in a
2004 web archive of NIH's publications site (webharvest.gov): *Quick
Introduction to WYLBUR* (CIT154, 2002) and *WYLBUR Edit Format Utility
Package* (CIT004, January 2001). The first is a beginner's tour, and the
second is about the EDSUTIL program and subroutines for edit-format data
sets, so neither adds to the syntax compared here. What NIH changed after
1980 is not known.

## Columns

- **Same**: same text, same meaning.
- **NIH only** / **SW only**: the other has no such form.
- **Conflict**: the same text would mean different things, or one rejects
  what the other needs. The number refers to the list of conflicts below.

## Ranges

NIH 1980: RH pp. 91-96, GE pp. 38-58. SuperWylbur: *Text Editing*,
chapter 7, and *Command Guide*, "range" (the full syntax).

| Form | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `1/10`, `F/10`, `FIRST/LAST`, `ALL` | yes | yes | Same |
| Disjoint list `10.2,12,16/22` | yes (1978: at most ten numbers) | yes | Same |
| `CURRENT`, `END` | yes | yes | Same |
| Relative lines `72-3`, `1753.92/+5` | yes | yes, and `line/-n` | Same; `line/-n` is SW only |
| `'string' IN range`; `'string'` with no `IN` | yes | yes | Same |
| Either quote, doubled to include it | yes | yes | Same |
| Columns: `'INTEGER' 10/30`, `'NIH' 15` | yes, and `LAST-5` | yes | Same; relative columns are NIH only |
| Ordinals: `1ST OF 'X'`, `2ND, 5TH/7TH OF 'X'`, `-1ST/1ST AFTER 'X'`, `3RD BEFORE 'X'` | yes | yes | Same |
| `IN` for `OF` after an ordinal: `1ST IN 'X'` | yes | not in the syntax | NIH only |
| A series with `BEFORE` | descending ordinals, giving lines in ascending order: `3RD/1ST BEFORE 'X'`. `1ST/3RD BEFORE 'X'` is an error | ascending ordinals, giving lines in reverse order: `0TH/100000TH BEFORE LAST` lists a whole file backwards. Descending ordinals are not described | Different forms, no conflict |
| `EVERY 1ST BEFORE 4` | allowed; the manual doesn't state the order | lines 3, 2, 1 | Unsettled |
| `EVERY 2ND`, `EVERY 2ND OF 'X'` | yes | yes | Same |
| `EVERY 2ND START 1ST OF ALL` | yes | yes | Same |
| `EVERY 2ND START 1ST OF 'X'` | START takes only an ordinal, counted among the lines being chosen: every other line that contains X, from the first | START takes a whole search | **Possible conflict**: 9 |
| `EVERY 2ND OF 'X' START 1ST OF 'Y'` | no | yes, by the syntax | SW only |
| `EVERY` with a first and last ordinal | `WITHIN 1ST/9TH` | `BETWEEN 1ST/9TH` | Different words, no conflict |
| `NOT 'string'` | lines that do **not** contain the string (also in 1978) | lines that contain some characters other than the string | **Conflict**: 1 |
| `'A' AND 'B'` | lines that contain both | one piece of text that is both | **Conflict**: 1 |
| `'A' OR 'B'` | lines that contain either | text that is either | Same lines in simple cases; see 1 |
| `COMPLEMENT`, `INTERSECTION`, `UNION`, `SET ( )` | no | yes: the line operators. The *Command Guide* also allows plain parentheses; *Text Editing* requires `SET` | SW only |
| Several content tests: `'A' IN 'B' IN 1/50` | yes | yes (`search IN search`) | Same |
| `PLUS` joins ranges; `LINES ( range )` | yes | no | NIH only |
| `BACKWARDS` | yes | no; SW gets the effect with `BEFORE` | NIH only |
| Changed lines | `FLAGGED`, `UNFLAGGED`: selectors, which combine with others | `REVISED`: stands in place of line numbers | Different words, no conflict |
| `SPLIT`: match text split between two lines | yes | no | NIH only |
| Column extractor: `range COLUMNS 1/10` | yes | yes | Same |
| Source: `ACTIVE name`, `TEXT`, `SCRIPT` | yes | `TEMPORARY name`, `TEXT`, `SCRIPT` | Different words, no conflict |
| Source: a saved data set: `LIST FROM dsname ON vol` | yes | yes; `DSNAME` may replace `FROM` | Same |
| Instances of lines: `'INTEGER' (1,3,5/10) IN ALL` | no; 1978 only | no | 1978 only: 6 |

### SuperWylbur's associative ranges in full

Restated from the *Command Guide*, with what *Text Editing*'s examples add.
Brackets mean optional, bars mean or, and braces mean any number of times.

```
range      = [lines | REVISED | search {IN search} [IN lines]]
             [COLUMNS columns] [working-file] [USE from-ref]
search     = instances OF base
           | instances AFTER base
           | instances BEFORE base
           | EVERY instance [OF base] [START search]
           | EVERY instance BETWEEN instance/instance OF search
           | EVERY instance BEFORE base
           | boolean
base       = search | lines
boolean    = find | COMPLEMENT boolean | boolean INTERSECTION boolean
           | boolean UNION boolean | [SET] ( boolean )
find       = pattern [columns]
instances  = one or more of: instance, instance/instance
instance   = an integer, which may be zero or negative, with ST, ND, RD or TH
columns    = one or more of: column, column/column
column     = an integer, FIRST, LAST or END
```

COMPLEMENT, INTERSECTION and UNION combine sets of lines, in that order of
precedence; `SET ( )` overrides it. So `'A' UNION 'B' INTERSECTION 'C'` is
the lines with A, and the lines with both B and C.

The *Command Guide*'s own syntax is narrower than *Text Editing*'s
examples. It doesn't cover these:

- after OF, AFTER and BEFORE it allows only a `find`, but the examples have
  `1ST AFTER 1ST OF 'DATE'`, `EVERY 1ST BEFORE 4`, `BEFORE LAST` and
  `OF ALL`;
- it shows no zero or negative ordinals, but `-1ST/1ST AFTER 'DATE'` and
  `0TH/100000TH BEFORE LAST` are examples;
- it shows INTERSECTION only between two finds, but an example has
  `COMPLEMENT 'A' INTERSECTION 'B' UNION 'C'`;
- it makes `OF` part of `EVERY`, but `EVERY 2ND` alone is an example.

## Patterns

NIH 1978 had no patterns.

| Form | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| Parentheses around a pattern | `PATTERN ( ... )`; needed when AND, OR, NAND, THRU, UNTIL or LET is used inside one | plain `( ... )` | NIH only: the word `PATTERN` marks NIH's rules |
| `ANY`, `DIGIT`, `LETTER`, `UPPER`, `LOWER`, `BOL`, `EOL`, `EMPTY`, `UPLOW 'string'`, `ABOVE`, `BELOW` | yes | yes | Same |
| `BLANK`, `BLANKS` | blank characters only | also the beginning and end of the line | **Conflict**: 2 |
| `BBE`, `BBES` (blank, beginning or end) | yes | no; SW's `BLANK` and `BLANKS` | NIH only |
| `BCE`, `BCES` (blank, comma or equal sign) | yes | `ECB`, `ECBS`, which also match the ends of the line | Different words, no conflict |
| `PUNCTUATION` | includes `[ ] { }` | includes `+ - * /`, and not `[ ] { }` | **Conflict**: 2 |
| One character of a set | `ONE 'abc'` | `SOME 'abc'` | Different words, no conflict |
| `DIGITS`, `LETTERS`, `BOS`, `EOS`, `SPACE`, `SPACES`, `DASH` | not in GE's list | yes | SW only |
| `BULLET`, `PARAGRAPH`, `SECTION`, `UNPRINTABLE`, `UNDERSCORED` | not in GE's list; its `UNDERSCORE` is the underscore character, not underscored text | yes; the site's system programmer defines PARAGRAPH and SECTION | SW only |
| `DELIMITER`, `JUSTIFIED 'string'`, names of characters (`TILDE`, `TAB`, `LEFTSQUARE`, ...) | yes | a few, under other names (`LBRACKET`) | NIH only |
| Hexadecimal | `#'AD'` | `HEX AD`, `HEX #AD` | Different forms, no conflict |
| Repetition: `*3`, `*2/7`, `*1/INFINITY` | yes, longest match | yes, longest match, no backing up | Same |
| Concatenation | yes | yes | Same; its priority differs, see 1 |
| `X THRU Y` | yes, inside `PATTERN ( )`; THRU is a prefix, so `THRU Y` alone is allowed | yes; THRU stands between two patterns | Same inside `PATTERN ( )`; `THRU Y` alone is NIH only |
| `UNTIL`, `NAND` | yes | no (UNTIL is a CHANGE option) | NIH only |
| Assignment: `LET $V=DIGIT`, then `$V` | yes | no; SW macros use `MATCH` and `SCAN` | NIH only |

## CHANGE

NIH 1980: RH pp. 8-11, GE chapter on CHANGE.

| Form | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `CHANGE target TO replacement IN range` | yes | yes | Same |
| `AND target TO replacement` | yes | yes | Same |
| `THEN target TO replacement` (applied to the result) | yes | no | NIH only |
| `USING range` | yes, plus `CONTENT`, `CYCLE` | yes, plus `REPEAT` (or `CYCLE`), `DELETE` | Same |
| Target by columns `3/6`, or insertion before a column `3` | yes | yes | Same |
| Target with columns: `'BC' 5/8` | yes | yes | Same |
| Target by ordinal in each line: `2ND OF 'C'`, `EVERY 2ND OF DIGIT` | yes | not among the targets in *Text Editing* | NIH only |
| Target instance in each line: `'C' (2)` | no; 1978 only | no | 1978 only: 6 |
| Replacement: quoted string, or several in a row | yes | yes | Same |
| Replacement repeated: `'ab' * 3` | yes | yes: *Command Guide*, CHANGE, allows "repetition" of a quoted string, but no manual shows the form | Same purpose; SW's form is not shown |
| Replacement: counter | `COUNT start increment /limit` | `integer + integer`, `UNTIL` (as in 1978) | Different forms, no conflict |
| Replacement: the matched text, or part of it | `SAME`, `SAME 2/3` | `STRING`, `SUBSTRING 2/3` | Different words, no conflict |
| Replacement: `UPPER`, `LOWER` | yes, with columns | yes, plus `UNDERLINE` | Same |
| Replacement: `HEX` | the matched text turned into hexadecimal; columns may follow | a hexadecimal string must follow: `HEX 6D` | **Conflict**: 3 |
| `CHARACTERS`, `COLUMNS`, `IBM NUMBER`, `TSO NUMBER`, `PROMPT`, a variable | yes | no | NIH only |
| `LENGTH`, `NO LENGTH`, `NO LIST`, `NO TEXT`, `LINE` | yes | yes | Same |
| `GROUP n`, `OCCURRENCES`, `PREVIEW`, `VERIFY` | yes | no | NIH only |

## Other editing commands

| Command | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `COLLECT [line] [BY n] [UNNUMBERED or NUMBERED]` | yes, plus `MERGE`, `OVERLAY`, `PREVIEW`, `VERIFY`, `:command` | yes, plus a temporary, `MERGE`, `OVERLAY`, `COMMAND` | Same; the command operand is written differently |
| `LIST range [UNNUMBERED] [CC] [DOUBLE] [CLEAN] [MARKER=c]` | yes, plus many options | yes, plus many options | Same |
| `DELETE`, `INSERT`, `REPLACE` with a range | yes | yes | Same |
| `SUPPLANT` | no; 1978 only | no such command | 1978 only |
| `COPY range TO line [BY n]`, `AFTER`, `BEFORE`, `MERGE`, `OVERLAY` | yes | yes | Same |
| COPY to several places | `PLUS` | `AND` | Different words, no conflict |
| COPY from a saved data set: `COPY range FROM dsname TO line` | yes | yes | Same |
| `MOVE range TO line [BY n]` | yes | yes, with the same additions as COPY | Same |
| `MODIFY range` | yes | yes | Same |
| `ALIGN`, `JUSTIFY` with `INDENT=n+m`, `MARKER=c`, `LENGTH=n`, `SPACE`, `EVEN`, `HYPHENATE` | yes | yes, plus `STOP=` | Same |
| `CENTER`, `POSITION`, `PAGINATE`, `SORT`, `MERGE`, `COMPARE`, `OVERLAY` | yes | yes | Same purpose; options not compared |
| `NUMBER line BY n` | yes | yes, plus `AT` | Same |
| `SPLIT`, `JOIN`, `FLAG`, `MAP` | yes | no such commands (MODIFY splits and joins lines) | NIH only |
| `VIEW`, `FORWARD`, `BACKWARD` (screen display by lines) | yes | `EDIT` and `FSE`, a full-screen editor | Different |
| `CLEAR TEXT` | yes | yes (`CLEAR` needs an operand) | Same |

## Data sets

| Command | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| Save under a name | `SAVE AS name [ON vol]`; 1978: `SAVE name` | `SAVE INTO name`; `SAVE TEMP x INTO y` | Different words, no conflict; 1978's bare name: 7 |
| Bring in a data set | `USE FROM name [ON vol]`; 1978: `USE name` | `USE FROM name`, `USE DSN name` | Same; 1978's bare name: 7 |
| `RESAVE`, `RENAME`, `SCRATCH`, `CATALOG`, `RECATALOG`, `UNCATALOG`, `CONDENSE` | yes | yes | Same purpose; options not compared |
| `CREATE PDS` | yes | `SAVE` with `SPACE=` | NIH only |
| `SET PREFIX`, `SET VOLUME`, `SHOW VOLUME`, `SHOW DSNAMES` | yes | yes | Same |
| `FIND DSNAMES [LIKE x] [ON vol] [CURRENT] [PAST] [REMEMBER or FORGET] [FORGOTTEN]` | yes: finds data sets, including migrated ones; the only `FIND` command | `FIND` searches the *text* for a pattern; data sets are found by `FINDDSN` and `SHOW DSNAMES ... PAST` | **Conflict**, settled by the grammar: 5 |
| `RETRIEVE` (a migrated data set), `FORGET` | yes | `RETRIEVE` | Same purpose |
| Data set passwords | `SET KEYWORD`, `KEYWORD` | `SET PROTECT`; `PASSWORD string` with a data set name | Different words, no conflict |

## Jobs and output

NIH 1980: *Batch Processing*. Options were not compared one by one.

| Command | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `RUN [HOLD] [NOTIFY]`, `FETCH job`, `PRINT job`, `PURGE job`, `LOCATE job` | yes | yes (and `SUBMIT`) | Same |
| `ROUTE job` | a command in 1978; in 1980 only an option of the job commands | yes | Same as 1978 |
| `LIST OFFLINE`, `PUNCH` | yes | yes | Same command; options differ |
| Accounting and site options: `BOX`, `ACCOUNT`, `INITIALS`, `DISCOUNT`, `QUICK`, `OUTPUT dest`, `REMOTE dest`, `CENTRAL`, `FORMS`, `TRAIN` | yes | SW has `ACCOUNT acct`, `REMOTE dest`, `FORMS n`, `ROOM room` | Same for `ACCOUNT`, `REMOTE` and `FORMS`; the rest NIH only |
| `SET BATCH` (defaults for jobs submitted later) | yes | yes | Same purpose; options differ |
| `SET JOB job` (changes a job already submitted: HOLD, GO, routing, NOTIFY, PRIORITY, ...) | yes (BP p. 47) | no; `HOLD`, `RELEASE` and `ROUTE` are commands | NIH only |
| `SET LEVEL`, `SET DISCOUNT`, `SET QUICK`, `SET BOX`, `SHOW RUN`, `SHOW PRINT` | not found in the 1980 manuals; 1978 only | no, except `SHOW RUN` | 1978 only |

How jobs run on a PC is still an open decision in wylbur.md, so these may
matter only to a z/OS back end.

## SET and SHOW

| Command | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| `SET LENGTH n`, `SET TABS`, `SET UPLOW`, `SET NO TALK` | yes | yes | Same |
| `SET LENGTH=40` | yes: in a command, `=` and comma are blanks (CP p. 3) | yes: the same rule (*Macro Programming*, 1.2) | Same |
| `SET TERMINAL ...` | yes | no (SW has `SHOW TERMINAL`) | NIH only |
| `SET BACK`, `SHOW BACK` | 1978; in 1980 `SET TERMINAL BACK` and `SHOW TERMINAL BACK` (GE p. 319) | `SET BACK`, `SET NO BACK`, `SHOW BACK` | Same as 1978, and the same effect in all three |
| `SET DELTA` | not found in the 1980 manuals; 1978 only | no | 1978 only |
| `SHOW COUNT`, `SHOW PORT`, `SHOW TIME`, `SHOW SIZE`, `SHOW COLUMNS`, `SHOW STATUS`, `SHOW LENGTH` | yes | yes | Same |

## Short forms

NIH 1980 lists fixed short forms (RH pp. 133-136, checked against the page
images). One in parentheses in its list, such as `(C)` for COLLECT, is
valid only where a command is expected.

SuperWylbur's rule is different: a word may be cut anywhere between its
minimum abbreviation and its full length (JUS, JUST, JUSTI).

The two lists were compared by program, and the result checked by eye.
These NIH short forms could mean
another word in SuperWylbur:

| Short form | NIH 1980 meaning | SuperWylbur meaning | Class |
|---|---|---|---|
| `R` | REPLACE, as a command | RETRY, as a command | **Conflict**: 4 |
| `SH` | SHOW, as a command | SHORT, an option of COPY; SHOW is `SHO` | None: different places |
| `OUT` | OUTPUT, an option of job commands | OUTCLASS, in the table of abbreviations but in no command's syntax | None found |
| `P`, `S`, `D` | POINT, SPLIT, DELETE, as commands only | POSITIONAL, SECONDS, DESCENDING or DIRECTORY, all options | None: different places |
| `T` | TYPE, as a command only | TYPE as a command; TEMPORARY as an option | Same as a command |
| `E` | END (a line) | END, or EOL in a pattern | None: different places |
| `LET` | not short for anything; LET assigns a variable, also in a pattern | LETTER in a pattern | None if `LET` followed by a variable is the assignment |
| `COM` | COMMON | COMPARE, COMPLEMENT | None: different places |
| `INT` | INTEGER | INTACT, INTERSECTION | None: different places |
| `CONT` | CONTENT, CONTINUE | CONTINUATION, CONTINUE | None: different places |
| `CENT` | CENTSIGN, a pattern | CENTER, CENTRAL | None: different places |
| `DIS` | DISCOUNT, an option | DISPLAY, a command | None: different places |
| `MIN`, `PROC`, `AUTO`, `LOCAL` | MINIMUM, PROCEDURE, AUTOMATIC, CENTRAL | MINUTES, PROCLIB, AUTOLOG or AUTOMATIC, LOCAL | None: different places |

Two conflicts seen in the 1978 list are gone in 1980: `NUM` is now only
NUMBER (NUMBERED is `NUMD`, as in SuperWylbur), and `REM` is only REMOTE
(REMEMBER is `REMEM`).

NIH short forms that SuperWylbur's rule does not produce, such as `BKSP`,
`CTL`, `XEQ`, `RCV` and `PV`, can be added as synonyms.

## Procedures (macros)

NIH 1980: *Command Procedures*. SuperWylbur: *Macro Programming and User
Panels*. Both are complete languages with expressions, functions,
structured statements, string scanning and debugging aids. They were
designed apart, and this is where the two editors differ most.

| Feature | NIH 1980 | SuperWylbur 4.3 | Class |
|---|---|---|---|
| Running one | `EXECUTE range [WITH argument]` | `CALL`; `EXECUTE` runs a single line | Same for `EXECUTE line`; `EXECUTE range` is NIH only |
| How it runs | statements are compiled first; commands stay text | command by command | Different |
| Comment | `%` to the end of the line | `*` or `COMMENT`, as a command | **Conflict**: 8 |
| Continuation | `%%` at the split | a character that the user picks with `SET CONTINUATION` | **Conflict**: 8 (`%%` is a substitution in SuperWylbur) |
| Substitution in a command | `!(expr)`; quoted `!!(expr)` | `%(expr)`; quoted `%%(expr)` | **Conflict**: 8 |
| Variable names | begin with a period: `.N` | begin with a letter: `N` | **Conflict**: 8 |
| Function names | no period: `SQRT(.N)` | begin with a period: `.ACCOUNT` | **Conflict**: 8 |
| Declaration | required: `VARIABLE`, `CONSTANT`; STRING, REAL, NUMBER, INTEGER, BOOLEAN | none; `GLOBAL` for a global variable | NIH only |
| Scope | local, common, global | local, global | `COMMON` is NIH only |
| Assignment | `LET .N = 5` | `LET N = 5` | Same, but for the name |
| Comparison | `EQ`, `NE`, `LT`, ..., or `=`, `<`, ... | `.EQ`, `.LT`, ..., or `=`, `<`, ... | The symbols are the same; the bare words are NIH only |
| Logical operators | `AND`, `OR`, `XOR`, `NOT` | `.AND` or `&`, ... | The bare words are NIH only |
| Remainder | `MOD` | `.MOD` | Different forms |
| `5/2` | 2 (both are integers); `5.0/2` is 2.5 | 2.5 | **Conflict**: 8 |
| `5//2`, `2**3`, concatenation by juxtaposition | yes | yes | Same |
| Labels | `@NAME` or `@NAME:`; `GO TO @NAME` | `-NAME;` or `LABEL NAME;`; `GO TO %NAME` | Different forms; `%`: 8 |
| `IF` | `IF expr THEN statement; ELSE statement` | `IF (expr) command`, then `THEN`, `ELSE` as commands | Same for `IF (expr) THEN ...` |
| Group | `BEGIN` ... `END`, or braces | `DO` ... `END` | Different words |
| Selection | `CASE` ... `ENDCASE` | `SELECT`, `WHEN`, `OTHERWISE` | Different words |
| Loops | `WHILE expr DO`, `UNTIL expr DO`, `REPEAT`, `LOOP .I FROM a TO b BY c DO`, `FOREVER` | `DO WHILE (expr)`, `LOOP USING i FROM a TO b BY c` | Different forms |
| `EXIT`, `NEXT` | yes | yes | Same |
| Internal procedures | `PROCEDURE @NAME(...)`, `CALL`, `RETURN` | no; `CALL` runs another macro | `CALL @NAME` is NIH only |
| Terminal input | `REQUEST` | `DEMAND`; user panels | Different words |
| `SCAN POSITIONAL`, `SCAN KEYWORD` | yes | yes | Same purpose; operands to compare |
| Pattern test | functions `MATCH`, `MATCHA` | command `MATCH (pattern) (expr) command` | Different |
| Errors and attention | `HANDLE ERROR`, `HANDLE BREAK`, `IN ... ` | `SET EXIT ERROR`, `SET EXIT ATTENTION`, `SIGNAL` | Different words |
| Debugging | `PAUSE`, `STEP`, `GO`, `SET TRACE`, `SET PAUSE` at a line, `SHOW LOCALS` | `PAUSE`, `CALL ... STEP`, `GO`, `SET TRACE`, `SHOW LOCALS` | Mostly the same words |
| User-defined commands | `SET COMMAND` | `SET COMMAND` | Same purpose; form to compare |

### The Stanford kind of procedure

NIH's 1978 manual does not describe procedures. The nearest thing to what
came before NIH Extended WYLBUR is the preprocessor in Argonne's 1977
manual. Argonne took its WYLBUR from SLAC and Stanford; its preface says
the NIH MVT version was installed at SLAC in 1970 and that some extensions
were first written at NIH and Columbia, without saying which.

| Feature | Argonne 1977 (Stanford) | SuperWylbur 4.3 | Class |
|---|---|---|---|
| Procedure file | execute file, run by `EXEC` | macro, run by `CALL`, `EXECUTE`, or as a command | Different words; `EXECUTE`/`EXEC` exists in both |
| Substitution into commands | any escape character the user picks with `SET ESCAPE`; also `SET SKIP`, `SET RESCAN` | fixed `%(expr)` and `%%(expr)` (quoted) | **Conflict**: SW has no SET ESCAPE; a procedure using `%` as its escape may work in SW, any other character will not |
| Variables | 30 predeclared: `N0`-`N9` integer, `W0`-`W9` line number, `S0`-`S9` string; set by `SET VALUE` | any name, `LOCAL` or `GLOBAL`; set by `LET` | Names fit SW; `SET VALUE` is Argonne only |
| System values | keyword variables: `DATE`, `JOBNO`, `LENGTH`, `PREFIX`, `USER`, `VOLUME`, `FIRST`, `LAST`, `CURRENT`, ... | functions whose names begin with a period: `.ACCOUNT`, `.WIDTH`, ... (about 160) | Different spelling for the same idea |
| Conditional | `IF (expr relop expr) command`, relops written `LT`, `GT`, ... | `IF (expression) [THEN] command`, `ELSE`; relops `<` or `.LT`, ... | Same form; the bare relops `LT`, `GT` are Argonne only |
| Branching and loops | `IF (...) EXEC n`: go to line *n* of the execute file | `GO TO` label, `DO WHILE`, `LOOP FROM ... TO`, `SELECT`/`WHEN`/`OTHERWISE` | **Conflict**: 8. `EXECUTE n` in SW runs line *n* of a working data set as one command, and does not branch; `GO TO n` is SW's branch. SW adds structured statements |
| Terminal input | `READ` | functions and user panels | Argonne only |
| Hex constants | `N'FFF'`, `W'FFF'`, `S'C8C9'` | numbers: `#FFF`, at most 8 digits; strings: the function `.HEXSTR:('C8C9')`; `HEX` in patterns and CHANGE | Different forms, no conflict |

It is an add-on to the command language: text substitution, a few SET
commands and IF. The 1980 *Command Procedures* manual describes a
different language, not an extension of this one: it compiles its
statements, declares its variables, and has a fixed substitution
character. An old procedure that set its own escape character needs either
`SET ESCAPE` support or conversion.

## The conflicts, and whether the grammar can settle them

The first four can't be settled by the grammar: both editors accept the
same text and do different things.

1. **NOT, AND and OR between strings.** In NIH, outside `PATTERN ( )`,
   they apply to lines. In SuperWylbur they always apply to the text
   being matched, and lines are combined with COMPLEMENT, INTERSECTION and
   UNION. This is the serious one: `DELETE NOT 'Cancer' IN ALL`, an example
   in NIH's 1978 manual, deletes the lines without that word in NIH, and in
   SuperWylbur would delete almost every line. (`PATTERN(NOT x)` in NIH
   means what `NOT x` means in SuperWylbur.) The order of operations
   differs too: concatenation comes before AND and OR in NIH, and after
   them in SuperWylbur, so `DIGIT OR LETTER '.'` groups differently.
2. **BLANK, BLANKS and PUNCTUATION** match different characters.
3. **`TO HEX n`** in CHANGE: `n` is a column in NIH, and a hexadecimal
   string in SuperWylbur. Without a number it can only be NIH's.
4. **`R` as a command**: REPLACE in NIH, RETRY in SuperWylbur.

The grammar can settle these:

5. **FIND.** NIH has only `FIND DSNAMES`, which finds data sets;
   SuperWylbur's `FIND` searches the text. DSNAME and DSNAMES are not in
   SuperWylbur's list of patterns, so `FIND DSNAMES ...` can mean the NIH
   command, and every other `FIND` the SuperWylbur one.
6. **1978 instance lists**, `'C' (2)` and `'X' (1,3) IN ALL`. NIH replaced
   them with ordinals, which SuperWylbur has too. If they are wanted at
   all, a list of integers in parentheses right after a string or its
   columns can't be a pattern.
7. **1978 `SAVE name` and `USE name`.** NIH replaced these with `SAVE AS`
   and `USE FROM`. If they are wanted, a word that is not one of the
   command's keywords is a data set name.

Procedures are a case of their own:

8. **`%`, the leading period, and integer division.** `%` starts a comment
   in NIH and a substitution in SuperWylbur. A name that begins with a
   period is a variable in NIH and a function in SuperWylbur. A parser
   can't tell which is meant from one line, but it does not have to, if
   each procedure says which language it is in. In
   the Stanford kind of procedure, `EXEC n` goes on from line *n*; in
   SuperWylbur it runs line *n* of a working data set as one command. The
   same remedy covers it.

One is unsettled, because SuperWylbur's manuals don't describe the case:

9. **`EVERY 2ND START 1ST OF 'X'`.** NIH counts only lines that contain X.
   In SuperWylbur's syntax `1ST OF 'X'` is the search that START takes, so
   the lines counted could be all lines, from the first that contains X.
   The only example uses `OF ALL`, where the two readings agree.

Not a conflict after all: `KEYWORD=value` beside `KEYWORD value`. Both
editors treat `=` and comma as blanks in commands (except in expressions).

## Answer so far

Most commands can share one grammar: they are the same in both, or use
different words for the same thing, or exist in only one. NIH's 1980
version is closer to SuperWylbur than the 1978 version was: ordinals
replaced instance lists, `USE FROM` replaced `USE name`, and `NUM` and
`REM` no longer clash.

But the 1980 manuals also show differences that one grammar can't cover.
A bare `NOT` or `AND` selects different lines, `BLANK` and `PUNCTUATION`
match different characters, and `R` is a different command. So a setting
is needed that says which meaning applies, and it has to cover ranges and
patterns, not only a table of short forms. The unambiguous forms can work
under either setting: NIH's `PATTERN ( )`, and SuperWylbur's COMPLEMENT,
INTERSECTION and UNION.

Procedures need the same choice for each procedure, not for each session,
so that a user can run old ones of both kinds.

Still to check:

- `EVERY` with `START` or `BEFORE` (conflict 9, and the table of ranges);
- the form of a repeated replacement in SuperWylbur's CHANGE, which the
  manuals mention but don't show;
- the options of COMPARE, MERGE, SORT, POSITION, PAGINATE and the data set
  and job commands, one by one;
- *Document Formatting* against SuperWylbur's *Document Preparation*: the
  marker commands;
- the functions of the two procedure languages, one by one;
- what NIH changed after 1980.
