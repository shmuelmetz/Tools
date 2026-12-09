# CaseMacros

Editor commands that change the case of identifiers, and separate
commands that change their format, for THE, XEDIT and ISPF EDIT. Written by Claude (Opus 5.5), 6 Dec 2026, for
Seymour J. Metz (Shmuel). `CML`, `SNK`, `SNT` and `TTL` change case only:
no character is added, removed or moved.

| Command | Case | `my_var_name` | `MY_VAR` | `myVarName` |
|---------|------|---------------|----------|-------------|
| `CML` | camel case: first word lower, later words capitalized | `my_Var_Name` | `my_Var` | `myVarName` |
| `SNK` | snake case: all lower | `my_var_name` | `my_var` | `myvarname` |
| `SNT` | sentence case: first word of a sentence capitalized | `My_var_name` | `My_var` | `Myvarname` |
| `TTL` | title case (MLA): every word capitalized, except small words inside a title | `My_Var_Name` | `My_Var` | `MyVarName` |

They are not part of PrefixMacros (structured input) and follow the
conventions of each host editor.

## Rules

An identifier is a run of letters, digits and underscores that does not
start with a digit. A new word starts after an underscore, at a capital
that follows a lower case letter or digit (`myVar`), and at the last
capital of a run of capitals followed by a lower case letter
(`XMLHttp` = `XML Http`). A sentence starts at the start of the text
being changed and after `.`, `!` or `?` followed by a blank or ending
the line, with any closing parentheses, brackets or quotation marks
between (`he said "stop." then` becomes `He said "stop." Then`), except after the period of a common abbreviation (al,
approx, ca, cf, dr, e.g., fig, i.e., jr, mr, mrs, ms, sr, st, viz, vs;
`Abbrevs` in `CASECNV`): `see fig. 3 by dr. smith` stays one sentence.
`etc.` is not in the list: it ends a sentence unless a comma follows
it (`pears, etc., and more`).

`CML` and `SNK` change each identifier on its own; `SNT` and `TTL`
work on all the words of a sentence, which can run on over several
lines. `TTL` capitalizes as the MLA Handbook does for titles: small
words (articles; and, but, for, nor, or, so, yet; to; prepositions
such as of, in, with, about, between) stay in lower case, except as
the first or last word of a title; a title also ends at a colon, so
the word after one is capitalized. `the end of the war` becomes
`The End of the War`, `what it is about.` becomes `What It Is About.`
and `not changed: the art of war` becomes `Not Changed: The Art of
War`. A small word that starts at a capital inside an identifier keeps
its capital (`endOfFile` becomes `EndOfFile`). `e.g.` and `vs.` are
small words (`Tools, e.g., Hammers`, `Dogs vs. Cats`), and an
abbreviation whose parts are joined by periods takes one capital at
most (`E.g.,`, `I.e.,`).

`SNT` and `TTL` keep a word of two or more capitals as it is (`XML`,
`IBM`), unless the identifier has no lower case letter and has an
underscore (`MY_VAR` becomes `My_Var`), so text in all capitals does
not change. They also keep the pronoun `I`, and write common
initialisms in their usual spelling whatever their case: `get Json from
the Api via ftp` becomes `Get JSON from the API via FTP`, `XMLHttpReq`
becomes `XMLHTTPReq` (TTL) and `db2` becomes `Db2`. The list
(`Initialisms` in `CASECNV`) holds each name as it is spelled; besides
common computing initialisms it has z/OS control block and lock names
(`cvt` becomes `CVT`) and JCL keywords (`disp=shr` becomes
`DISP=SHR`). An initialism or keyword that is also an ordinary word is
in a second list (`Exact`) and stays as it is only when typed as
spelled there: `PUT` stays `PUT`, but the verb `put` is changed like
any other word; likewise `US` and the pronoun `us`, `JOB` and `job`,
and the rest of that list (AS, ID, IT, OR, SPACE, UNIT ...).

As with each editor's CHANGE command, only identifiers that lie
entirely within the columns are changed.

## THE and XEDIT (`src/`, copied to `build/`)

- Command line, like `UPPERCAS`: `CML [target]` changes the lines from
  the current line up to but not including the target line (default
  `1`, the current line), within the zone. `CML ALL` changes the whole file.
- THE only: `CML BLOCK` changes the marked block, however it was
  marked (`MARK`, or highlighting with the mouse or keyboard in the CUA
  interface): the zone of each line of a line block, the columns of a
  box block, and exactly the marked text of a stream, word or CUA
  block. A key can be defined for it, e.g., `DEFINE F5 CML BLOCK`.
- Prefix area: `CML`, `CML5`, and `CMLL` on the first and last lines of
  a block (as with THE's `lcc` and `ucc`). The profile needs
  `SET PREFIX SYNONYM CML CML` and `SET PREFIX SYNONYM CMLL CML`, and
  the same for `SNK`/`SNKK`, `SNT`/`SNTT` and `TTL`/`TTLL`.

The same Rexx file serves both editors; `make build` copies
`src/<name>.rex` to `build/the/<name>.the` and
`build/xedit/<NAME>.XEDIT`, and `make check` fails if they differ.
`make release` zips the THE, XEDIT and ISPF macros with this README
into `out/CaseMacros-<version>.zip`.
`CML`, `SNK`, `SNT` and `TTL` are front ends; the work is in `CASECNV`.

## ISPF EDIT (`ispf/`)

TSO/E REXX edit macros: upload `CASECNV`, `CML`, `SNK`, `SNT` and `TTL` to a
SYSEXEC or SYSPROC library (lines stay within column 72).

- Command line, as with CHANGE: `CML [.A .B] [startcol [endcol]]`,
  e.g., `CML .F .L 10 40`; labels and columns in either order.
  - Lines: from label `.A` to label `.B`; with no labels, the current
    line (the cursor line, or the first data line on the screen when
    the cursor is on the command line).
  - Columns override the BOUNDS: with both, the identifiers entirely
    within them; with `startcol` alone, only an identifier that starts
    in that column; with none, the identifiers within the BOUNDS.
- Line command: `CML`, `CML5`, `CMLL` ... `CMLL`, from an edit line
  command table (ISPF option 3.16, "Table is an EDIT line command
  table"), with one row per command: User Command `CML`, Macro `CML`,
  Program Macro `N`, Block Format `Y`, Multi line `Y`, Dest Used `N`;
  likewise `SNK`, `SNT` and `TTL`. Name the table in the Line Command Table
  field of the Edit or View entry panel.

Source: *z/OS 3.2 ISPF Edit and Edit Macros*, SC19-3621-70, "Working
with an edit line command table" and "Using the PROCESS command with
edit line macros".

## Format commands: CAMEL and SNAKE

These change the format of identifiers, so they add or remove
underscores and a line can grow or shrink:

| Command | Format | `my_var_name` | `MY_VAR` | `myVarName` |
|---------|--------|---------------|----------|-------------|
| `CAMEL` | camelCase: words joined, first lower, the rest capitalized | `myVarName` | `myVar` | `myVarName` |
| `SNAKE` | snake_case: words in lower case, joined by underscores | `my_var_name` | `my_var` | `my_var_name` |

Words are found as for the case commands; leading and trailing
underscores are kept. They take the same operands as `CML` on the
command line, and have the same prefix and line command forms:
`CAMEL`, `CAMEL5`, and `CAMELL` on the first and last lines of a
block; `SNAKE`, `SNAKE5` and `SNAKEE`. In THE and XEDIT the profile
needs `SET PREFIX SYNONYM CAMEL CAMEL`, `SET PREFIX SYNONYM CAMELL
CAMEL`, `SET PREFIX SYNONYM SNAKE SNAKE` and `SET PREFIX SYNONYM
SNAKEE SNAKE`; in ISPF the line command table needs rows for `CAMEL`
and `SNAKE`, as for `CML`. The work is in `IDFMT` (`src/idfmt.rex`,
`ispf/IDFMT.rexx`).

When a name grows or shrinks, they do what each editor's CHANGE does:

- THE and XEDIT: the rest of the line moves. A line that would pass
  the truncation column is left unchanged, with a message (return
  code 4).
- ISPF: a shorter name moves the data to its right left only up to the
  next blank or the right bound; a longer name takes room from blanks
  to its right before the right bound, leaving one blank between
  words. A name that does not fit is not changed, and the macro ends
  with "Change error" (return code 4). The rule of one blank between
  words is a reading of the manual, not yet checked on live ISPF.

Upload `IDFMT`, `CAMEL` and `SNAKE` with the others for ISPF.

## Testing

THE: tested in CRXTHE 0.9.1 with Regina, in batch mode (command-line
targets, prefix forms called as THE calls them) and, except for `TTL`,
with a startup
profile for MARK (stream, box and line blocks). The commands were not
typed interactively, and highlighting with the mouse was not tried.
XEDIT has not been run under z/VM, and the ISPF macros have not been
run on z/OS; the ISPF conversion routines (CASECNV, and IDFMT with
its CHANGE-style shifting) were run under ooRexx. In a few
batch runs, CRXTHE capitalized the first character of line 1 when a
line was replaced, also with no macro involved (a plain `REPLACE` in a
profile, 1 run in 3); it is a CRXTHE problem, not one in these
macros.
