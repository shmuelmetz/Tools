# Tape tools: xmiread, xmiwrite, fdrread

Tools by Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה) for reading
old tapes and XMIT files on a PC and for writing XMIT files there, each
in ooRexx and in Python. Written by Claude (Opus 5.5).

This is the README of the tape tools package; the sections below are
those of the tools repository's README.md, which is the master copy.
Paths are relative to the top of the package (`src/...`).

## xmiread (ooRexx and Python)

Extract a TSO XMIT (NETDATA) file to a directory: a PDS unloaded by
IEBCOPY (RECFM F, FB, FBA, FBM, V, VB, VBA, VBM at any LRECL; U members
copied raw; VS and VBS not handled) or a sequential data set. Members
are matched to directory entries by TTR. `$DIRLIST.txt` lists every
member with its SPF statistics, aliases, and IEBUPDTX SSI and TIMES
data. Written by Claude (Opus 5.5). The record layouts, with links to
the IBM manuals, are in the comments at the top of each version.

It also reads an AWS virtual tape (the format Hercules uses), recognized
by its first block header. Each tape file goes to `outdir/file1`,
`file2`, ... in tape order, and `$TAPE.txt` lists the VOL1 label and
each file's HDR1 and HDR2 labels (name, file sequence, creation date,
system, RECFM, LRECL, BLKSIZE, job and step). Spanned records on the
tape are joined, so an IEBCOPY unload (RECFM=VS) is extracted as a PDS,
as from an XMIT file; any other file is written as `SEQ.txt`. A tape
with no labels (NL) is read as RECFM=U, one block per record. FDR dumps
are not decoded: they come out as `SEQ.txt` like any other file.

```
rexx src/xmiread.rex file outdir [CP=nnn|file] [SEQ=NO|YES|ISPF] [BIN=NO|YES]
python src/xmiread.py file outdir [CP=nnn|file] [SEQ=NO|YES|ISPF] [BIN=NO|YES]
```

- `CP=`: the EBCDIC code page, as a CCSID or a table file (default 037).
- `SEQ=`: `NO` (default) writes records as they are. `YES` takes the
  sequence numbers as TSO EDIT defines them (the last 8 columns of an F
  record, the first 8 after the RDW of a V record) out of each record
  and shows them on the left of the line, followed by a blank. `ISPF`
  does the same as ISPF defines them: the 6-digit line number, with the
  2-digit change level discarded. A member is treated as numbered only
  if every record has 8 digits there; V records with A or M control are
  not split.
- `BIN=YES`: write members as raw records instead of text; `SEQ=` does
  not apply.

Member names become file names unchanged, decoded with `CP=`: no
character is replaced or dropped. A member whose name cannot be a file
name as it is -- a Windows device name such as `CON`, a character the
file system refuses, a byte the code page does not define, or a name
whose file would be the same as another member's or as `$DIRLIST.txt`
-- is reported and not written, and the return code is 1. ooRexx 5.2
on Windows passes file names to Windows in the Windows active code
page (an 8-bit code page; Windows-1252 here), not UTF-8, so
`xmiread.rex` there converts each name to that code page and back; a
name that does not come back unchanged (Hebrew under Windows-1252, for
example) is reported and not written. `xmiread.py` writes any name.

Code pages. XMIT files come from installations all over the world, in
whatever EBCDIC code page the sender used, and a wrong choice gives
quietly wrong characters rather than an error. Tables are supplied, in
`src/xmiread-codepages/`, for IBM's national single-byte EBCDIC code
pages and 1047; the countries are as given in IBM's CCSID table ("CCSID
values defined on IBM i",
https://www.ibm.com/docs/en/i/7.5?topic=information-ccsid-values-defined-i).
Which ones are common enough to supply was decided by Claude (Opus 5.5),
not taken from IBM:

- the national Latin-1 code pages: **037** (US, Canada, Netherlands,
  Portugal, Brazil, Australia, New Zealand), **273** (Austria, Germany),
  **277** (Denmark, Norway), **278** (Finland, Sweden), **280** (Italy),
  **284** (Spain, Latin America), **285** (United Kingdom), **297**
  (France), **500** (International Latin-1) and **871** (Iceland);
- **1140**-**1149**, the same ten in that order with the euro sign
  (IBM labels them ECECP);
- **424** (Hebrew), **870** (Latin-2), **875** (Greek), **1025**
  (Cyrillic) and **1026** (Turkey Latin 5);
- **1047** (Latin-1/Open Systems), the code page of z/OS UNIX. It differs
  from 037 in exactly six positions -- X'5F', X'AD', X'B0', X'BA',
  X'BB', X'BD' -- which hold `[`, `]`, `^`, `¬`, `Ý` and `¨`.

The default, 037, is a fallback, not a detection: choose the sender's
code page with `CP=`. Double-byte (mixed) code pages such as 930 and 939
need shift-out/shift-in handling and are not supported.

Every table is generated from one source, ICU's mapping file for the
CCSID (https://github.com/unicode-org/icu-data/tree/main/charset/data/ucm),
by `src/xmiread-codepages/mkcp.rex`, which downloads any file it lacks:

```
rexx src/xmiread-codepages/mkcp.rex ucm-dir
```

To add a code page, add its CCSID, ICU file name and description to the
list at the end of `mkcp.rex` and run it again. A table can also be
dropped in by hand as `cpNNN.txt` in the unicode.org vendor-mapping
format (`0xNN 0xUUUU`) or `cpNNN.ucm` in ICU's format; `CP=` may name a
table file directly. Both versions read the same tables.

Keeping the versions parallel. `xmiread.rex` and `xmiread.py` must
produce identical output: change both together, then run both on the
same inputs and compare the directories, for example

```
python src/xmiread-test/mktest.py tx
rexx src/xmiread.rex tx/VB255.XMI rx SEQ=YES
python src/xmiread.py tx/VB255.XMI py SEQ=YES
diff -r rx py
```

`mktest.py` writes small VB (LRECL 255), VBA (245) and FBA (241) test
libraries; also compare on real XMIT files (CBT Tape Files 860, 861,
862 and 957 were used, with each `SEQ=` value, several code pages
(including 273, whose `§` in member names tests column alignment) and
`BIN=YES`). AWS input was compared on nine tapes from 1977-1983: SL
tapes of IEBCOPY unloads and listings, FDR dumps and one NL tape.

An empty member (one with no records, only an end-of-file block) is
kept: the end-of-file block that follows the directory is skipped only
when its TTR is not in the directory.

`xmiread.rex` can also be loaded with `::requires`; its routines are
public, and `xmiwrite.rex` and `fdrread.rex` use them.

## fdrread (ooRexx and Python)

Rebuild a disk volume from an FDR full-volume dump on an AWS tape and
extract its data sets, with a map of the volume. Data in WYLBUR edit
format is decoded to text. Written by Claude (Opus 5.5).

This tool rests on the work of Gerhard Postpischil ז״ל (1943-2019): the FDR
dump format comes from his `@FDRREAD` and the WYLBUR edit format from
his `WDCOM` routine in `@SERVICE`, both in CBT Tape File 860. In
memoriam: https://edp.org/GerhardPostpischil/

```
rexx src/fdrread.rex tape.aws outdir
python src/fdrread.py tape.aws outdir
```

A tape with no track images is reported as not an FDR dump. On Windows,
`fdrread.rex` converts data set and member names to the active code
page, as `xmiread.rex` does; a name the code page cannot hold is
reported and not written.

Tested on four FDR dumps from 1978-1980; every track was rebuilt with no
bytes left over. The two versions give identical output trees on all
four (2958, 1211, 768 and 156 files).

## xmiwrite (ooRexx and Python)

Write a TSO XMIT file of a PDS, as CBT Tape files are distributed: the
reverse of xmiread. The source is either a directory of members as
xmiread writes them (`member.txt` text, `member.bin` raw records) or a
file of an AWS tape that holds an IEBCOPY unload, which is wrapped
unchanged. Members from a directory get ISPF statistics (today's date,
the line count, `ID=`), or none with `STATS=NO`. With `ADD=dir`, the
members of a directory are added to the tape's unload, which is then
rebuilt; each original member keeps its records and its directory user
data (ISPF statistics, IEBUPDTX SSI and TIMES), and empty members are
kept. Aliases are kept too: those in a tape's unload stay with their
members, and each `alias of MAIN` line in a directory's `$DIRLIST.txt`
(as xmiread writes it) makes an alias of member MAIN. Written by Claude (Opus 5.5); the layouts are in the comments at
the top, with xmiread's.

```
rexx src/xmiwrite.rex dir out.xmi [DSN=name] [ID=userid] [CP=nnn|file]
                      [LRECL=80] [BLKSIZE=3120] [RECFM=F|FB] [STATS=YES|NO]
rexx src/xmiwrite.rex tape.aws out.xmi FILE=n [ADD=dir] [STATS=YES|NO]
                      [DSN=name]
```

`python src/xmiwrite.py` takes the same arguments. The two versions
write the same bytes apart from time stamps (INMFTIME and today's ISPF
statistics); this was checked on directory input, `STATS=NO`, a tape
file wrapped and with `ADD=` (an empty `ADD=` directory included), and
on edge cases (CR, LF and NEL in lines, non-ASCII and over-long names,
a member as both `.txt` and `.bin`, an empty member), aliases (from
`$DIRLIST.txt`, and an unload's aliases kept through `ADD=`) and error
messages.

Tested by reading its output back with xmiread: the 44 FB 80 libraries
on three tapes from 1977-1983, and 54 of the 60 from two FDR dumps,
come back member for member. The other 6 have members holding CR or
LF bytes (object decks, mostly), which a text line cannot carry; such
members need `.bin` input, which was tested by a BIN=YES round trip. A
tape file wrapped with `FILE=` extracts identically to the tape itself.
Not yet tested with TSO RECEIVE.


## Requirements

- ooRexx with RexxUtil (tested with ooRexx 5.2):
  https://sourceforge.net/projects/oorexx/
- or Python 3 (tested with Python 3.8)

## License

MIT; see LICENSE.

## Author

Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה) <smetz3@gmu.edu>
https://mason.gmu.edu/~smetz3
