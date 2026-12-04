# TSO-ISPF

TSO/E REXX and ISPF pieces for z/OS: templates for ISPF dialog
artifacts, and a facility for customizing a user's TSO/E LOGON and
ISPF start that can be carried from shop to shop. Everything
site-specific lives in a configuration member, not in the code.
Written by Claude (Opus 5.5), 2026-12-03, for Seymour J. Metz
(Shmuel); not yet tested on z/OS.

The execs are TSO/E REXX: ooRexx runs on Linux, but under TSO there
is only REXX, so they use no ooRexx features.

Status: written against the z/OS 3.1 documentation (listed at the
end); **not yet run on a z/OS system**. See "To verify" below. The
execs pass ooRexx's syntax check (`rexxc`), but ooRexx accepts more
than TSO/E REXX does, so that proves less than a TSO/E run would.

Files are stored here with an extension that gives the member type;
upload each to a PDS (FB 80 for panels, messages and skeletons; FB 80
or VB 255 for execs) as a member named without the extension. REXX
lines stay within column 72, so FB 80 libraries with sequence numbers
are safe.

## Templates (`templates/`)

Replace the prefix `XYZ` throughout.

| Member | Type | What it shows |
|--------|------|---------------|
| XYZMENU | panel | Selection panel: `ZSEL` with `TRANS(TRUNC(&ZCMD,'.') ...)`, `.TRAIL` for multi-level options |
| XYZENTR | panel | Data-entry panel: input and output fields, `VER`, `VPUT ... PROFILE` |
| XYZLIST | panel | Table display (TBDISPL): `)MODEL`, `.ZVARS`, scroll field, line commands |
| XYZROW | panel | One table row, add or edit (`.ATTR` makes the key output when editing) |
| XYZHELP | panel | Help (tutorial) panel: `ZCONT`, `ZUP` |
| XYZ00 | messages | Message member: IDs XYZ000-XYZ009, `.ALARM`, `.TYPE` |
| XYZJOB | skeleton | File-tailoring JCL skeleton: `)CM`, `)SEL`, `)DOT` |
| XYZDLG | REXX | Dialog driver: LIBDEF ... STACK and ALTLIB, re-entry with NEWAPPL ... PASSLIB, DISPLAY loop, cleanup |
| XYZTBL | REXX | Table dialog: TBOPEN/TBCREATE, TBSORT, TBDISPL loop with ZTDSELS and ZTDTOP, TBADD/TBPUT/TBDELETE, TBCLOSE or TBEND |
| XYZMAC | REXX | Edit macro: MACRO, PROCESS RANGE with a line command, LINE get/put, ISRZ001 messages |

Message members: a message ID is a 1-5 character prefix, three digits
and an optional suffix letter; the member name is the prefix plus the
first two digits (XYZ001 is in member XYZ00).

## LOGON customization (`logon/`)

| Member | Type | Purpose |
|--------|------|---------|
| LGNSTART | REXX | The LOGON exec: allocations, TSOLIB, ISPF start |
| LGNCFG | config | Sample configuration (statements documented in it) |
| LGNSCRN | REXX | Sets up one ISPF logical screen and selects its initial option |
| LGNTAB | REXX | ISPF dialog that maintains the logical-screen table |
| LGNTAB0, LGNTAB1, LGNTABH | panels | Table list, row, help |
| LGNM00 | messages | LGNM000-LGNM008 |

### LGNSTART

Run from READY, normally from the LOGON procedure (`PARM='%LGNSTART'`)
or from the installation's LOGON exec: `LGNSTART [config-dsn]`; the
default configuration is `prefix.ISPF.LOGON(LGNCFG)`.

- **Allocation is by BPXWDYN** (ALLOC, CONCAT, FREE, INFO), with
  LISTDSI for record formats, which BPXWDYN INFO does not return.
  BPXWDYN allocates one data set per request, so a concatenation is
  built by allocating the first data set to the ddname and the rest
  to system-generated ddnames, then `CONCAT DDLIST(...)`.
- **LIB ddname dsn ...**: data sets that do not exist are skipped.
  If ddname is allocated (by the LOGON procedure, say), the new data
  sets go ahead of the existing ones under the same ddname; if not,
  ddname is allocated. If rebuilding fails, the old allocation is
  restored. Data sets already in the concatenation are not added
  again, so LGNSTART can be rerun.
- **FB and VB**: fixed and variable data sets cannot be concatenated,
  nor fixed data sets with different LRECLs. A data set whose format
  does not match the ddname's (or, for a new ddname, the first data
  set's) goes under the user-level alternative ddname instead:
  SYSUEXEC, SYSUPROC, ISPPUSR, ISPMUSR, ISPSUSR, ISPTUSR, ISPLUSR.
  These are searched ahead of the system ddnames. SYSUEXEC and
  SYSUPROC take effect only after `ALTLIB ACTIVATE USER(...)`, which
  LGNSTART issues for READY mode and LGNSCRN issues in each ISPF
  logical screen.
- **TSOLIB**: valid only from READY; from a REXX exec, only TSOLIB
  DISPLAY may be issued directly, and the rest must be put on the
  data stack, which TSO/E reads after the exec ends, before the next
  READY prompt. LGNSTART allocates the TSOLIB load libraries (RECFM U)
  to `LGNLOAD` and QUEUEs `TSOLIB ACTIVATE FILE(LGNLOAD)`, then any
  QUEUE statements, then the ISPF start command. If LGNSTART is
  called by another exec, the queued commands run when the outermost
  exec ends.
- Under ISPF, LGNSTART refuses to run: ISPF has its libraries open.

### Logical screens: LGNTAB, LGNSCRN

Table `LGNSCRT`, in the user's profile library (TBOPEN ...
LIBRARY(ISPPROF)), keyed on the screen name. Each row has:

- screen name (2-8 characters, not NEXT, PREV or LIST): given to
  SELECT ... SCRNAME(), so SWAP name reaches the screen;
- sequence number: the order of starting;
- initial option: an option of the primary option menu (3.4), or a
  dialog, PANEL(...), CMD(...) or PGM(...) with operands;
- optional application ID (NEWAPPL ... PASSLIB);
- description;
- per-screen libraries: ALTLIB EXEC and CLIST, LIBDEF ISPPLIB,
  ISPMLIB, ISPSLIB, ISPTLIB, ISPLLIB. Each list must be all fixed
  (one LRECL) or all variable; LGNTAB rejects mixed lists. Only the
  top application-level ALTLIB request is searched, so a list cannot
  be split over two requests of the same type; a VB exec library and
  an FB one can go one in the EXEC list and one in the CLIST list
  (REXX execs in a CLIST library need the REXX comment on line 1).

On END, LGNTAB saves the table and stores an initial command stack in
the ISR profile, as variable `LGNSTK`:

```
ISPF;TSO %LGNSCRN *;START 'CMD(%LGNSCRN EDT) NEWAPPL(ISR)';START ...;SWAP EDT
```

(`;` is the user's command delimiter, ZDEL.) LGNSTART queues
`ISPF LGNSTK` when the table exists; ISPF processes the stack as if
typed on the primary option menu. `LGNSCRN *` activates the
user-level ALTLIBs in the first screen. Each START creates a logical
screen running `LGNSCRN name`, which reads the row, issues the
screen's ALTLIB and LIBDEF requests (needed per screen: ALTLIB search
orders are per application and per logical screen, and an ALTLIB
issued in line mode before ISPF is not in effect inside it), selects
the initial option with SCRNAME, and removes the libraries when the
option ends, which also ends the screen.

The table lives in ISPPROF, so `LGNTAB` and `LGNSCRN` work wherever
the profile does; the stack variable could instead be ZSTART, the
default (SET STACKVAR ZSTART and LGNTAB STACKVAR(ZSTART)), but that
would replace any ZSTART the user already has.

### Installing

1. Upload `LGNSTART`, `LGNSCRN`, `LGNTAB` to an exec library,
   `LGNTAB0`, `LGNTAB1`, `LGNTABH` to a panel library, `LGNM00` to a
   message library, `LGNCFG` to `prefix.ISPF.LOGON`.
2. Edit LGNCFG. Its LIB statements can bring in the libraries that
   hold LGNSTART's own panels and execs.
3. Have the LOGON procedure run `%LGNSTART`, or run it once from
   READY to try it.
4. In ISPF, run `TSO LGNTAB` to define screens; they appear at the
   next ISPF start.

## To verify on a z/OS system

- The command stack: that `TSO %LGNSCRN *` as its first element lets
  the remaining elements run, and that START with a quoted CMD(...)
  dialog is accepted there.
- Whether a long stack (many screens) is cut short; how many logical
  screens the user's settings allow.
- Freeing and reallocating SYSEXEC/SYSPROC while the LOGON exec
  itself was loaded from them.
- The output format of TSOLIB DISPLAY, which LGNSTART scans to avoid
  activating LGNLOAD twice.
- Whether ISPF substitutes SETMSG message variables when SETMSG is
  issued (LGNSCRN issues LGNM008 from a subroutine).
- `)FIELD ... LEN(LGFLEN)` on LGNTAB1.

## Sources

IBM z/OS 3.1 documentation, read in IBM Documentation:

- z/OS TSO/E Command Reference: ALTLIB (search order, ISPF, stacking
  application-level requests), TSOLIB.
- Using REXX and z/OS UNIX System Services: BPXWDYN (request types,
  keywords, allocation, concatenation, deconcatenation, unallocation,
  allocation information, dynamic output, return codes, message
  processing, REXX examples).
- z/OS ISPF Services Guide: LIBDEF (parameters, search order),
  TBDISPL (operation, return codes, control variables).
- z/OS ISPF Reference Summary: SELECT, ISPSTART, and the table
  services (TBCREATE, TBOPEN, TBADD, TBMOD, TBPUT, TBGET, TBDELETE,
  TBSKIP, TBTOP, TBBOTTOM, TBSORT, TBSCAN, TBVCLEAR, TBDISPL, TBCLOSE,
  TBEND, TBSAVE, TBQUERY, TBSTATS, TBEXIST).
- z/OS ISPF Dialog Developer's Guide and Reference: ISPSTART
  parameters (initial command stack, ZSTART, BASIC), primary option
  menus, START service, panel definition sections, scrollable fields.
- z/OS ISPF User's Guide: required ISPF libraries (FB and VB limits),
  START command.
