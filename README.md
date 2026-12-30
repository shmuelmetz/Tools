# tools

Scripting tools by Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה).

A mix of ooRexx and Perl utilities. All tools use environment variables
for site-specific defaults; no personal paths are hardcoded.

## Tools

### webzip (ooRexx)

List the local files that a set of web pages needs, by following their
links (`href`, `src`, `srcset`, `poster`, and `url()` and `@import` in
style sheets), for piping to zip. Links that lead to no file are reported
on standard error. A file that only a script names is not found. Written
by Claude (Opus 5.6), generalized from an OS/2 script by the author. Needs
ooRexx 5.0 or later; `src/webzip.cls` has the details, and its routines
can be used from other programs.

```
rexx src/webzip.rex [page.html ...] | zip -@9 output.zip
```

Environment:
- `WEB_ROOT` — top directory of the web site (optional): links that start
  with `/` are followed from there, and links to files outside it are
  refused
- `WEB_MASTERS` — the pages to start from if none is given, separated by
  blanks, relative to `WEB_ROOT`

### mkusb (ooRexx, Windows)

Build bootable install media on USB thumb drives: ArcaOS, using Arca
Noae's own USB kit from the release archive (DFSee and `aosboot.dfs`,
then the ISO copied to `\ARCA_ISO\ARCAINST.ISO`), and openSUSE Leap,
whose hybrid ISO is written raw and read back to check. Run from an
administrator console; the target disk is wiped, after checks and a typed
confirmation. Written by Claude (Opus 5.5). Not yet tested: writing to a
disk; only `list`, the checks of the arguments and the wait for a stick
have been run.

```
mkusb list
mkusb arcaos   [<disk>] <ArcaOS archive .7z>
mkusb opensuse [<disk>] <openSUSE .iso>
mkusb both     <ArcaOS archive .7z> <openSUSE .iso>
```

Environment:
- `MKUSB_PROTECT` — volume labels never to overwrite
- `MKUSB_MAXGB` — largest disk accepted, in GB (default 128)
- `MKUSB_WORK` — work folder for the extracted ArcaOS kit
- `SEVENZIP` — path of 7-Zip's `7z.exe`

### unobfuscate (Perl)

Parse SMTP/MIME messages, decode obfuscation (QP, %xx, integer IPs),
perform DNS/WHOIS lookups, and produce a host report sorted by host
and URL or sender. Useful for analysing spam headers.

```
unobfuscate [options] file ...
```

See `unobfuscate --help` or `unobfuscate --man` for full documentation.

Environment:
- `UNOBFUSCATE_TEMP` — directory for temporary files

### build (ooRexx)

Prepend the platform-appropriate first line to a script for distribution.
Source files are kept clean; this script injects EXTPROC (OS/2),
shebang (*ix), or nothing (Windows) at build time.

```
build --platform <os2|unix|windows> [--perl path] [--rexx path] file ...
```

### groupsio2mbox (ooRexx)

Convert groups.io messages, saved as JSON from the groups.io API's
getmessages call, to an mbox file beside each input. groups.io does not
give members the original mail, so the From address, Message-ID and
threading headers are reconstructed (under the reserved `.invalid`
domain); the date, subject and body come from groups.io unchanged.
Bodies are text/html, quoted-printable; headers are UTF-8 (RFC 6532).
Needs ooRexx 5.0 or later (`json.cls`).

```
groupsio2mbox file.json [file.json ...]
```

### Baen-Extractor (ooRexx, Windows)

Extract each book in a Baen Free Library archive to a zip file of its
own. See [its README](Baen-Extractor/README.md).

### BookSource (ooRexx, BSF4ooRexx)

`BookSource/BookSource.cls`, classes that list, import and export books
through one interface, whether they are in a directory tree, a zip
archive or an online catalog. Needs BSF4ooRexx and a Java runtime. Not
yet tested against a live BSF4ooRexx installation.

### Implementation-Details (REXX)

Report which REXX interpreter is running, on what system, and its default
command environment. Works with any REXX. See
[its README](Implementation-Details/README.md).

### PriorityQueue (ooRexx)

`next-pending.rex` prints the first entry in a queue file that has not
been marked done, so that a script can resume where it stopped. See
[its README](PriorityQueue/README.md).

### Set-Accessibility (PowerShell, Windows 11)

Make the scroll bars wider and the mouse pointer larger. See
[its README](Set-Accessibility/README.md).

### Moved: editor macros, ISPF and TSO/E

PrefixMacros (now StructuredInput) and CaseMacros (now CaseConversion),
with the ISPF screen setup and dialog templates, are in
[ISPF-THE-XEDIT-tools](https://github.com/shmuelmetz/ISPF-THE-XEDIT-tools);
the TSO/E LOGON exec is in
[TSO-tools](https://github.com/shmuelmetz/TSO-tools). Their history
moved with them. The releases PrefixMacros 1.0 to 1.1.1 and CaseMacros
1.0 and 1.1 stay on this repository's release page.

The next three tools (xmiread, fdrread, xmiwrite) are also packaged on
their own, with `src/TAPETOOLS.md` as the package's README.md; it
copies their sections, so keep it in step when they change.

### xmiread (ooRexx and Python)

Extract a TSO XMIT (NETDATA) file to a directory: a PDS unloaded by
IEBCOPY (RECFM F, FB, FBA, FBM, V, VB, VBA, VBM at any LRECL; U, below;
VS and VBS not handled) or a sequential data set. A RECFM=U member in
WYLBUR edit format is decoded to `member.txt`, its WYLBUR line numbers
to `member.wylnum`; a load module (told by its directory entry) or other
RECFM=U data is copied raw to `member.bin`, as is everything with
`BIN=YES`. Members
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

Each command is only a wrapper. In ooRexx the work is done by a package
loaded with `::requires`: `xmiread.cls` (the routine `extract`),
`xmiwrite.cls` (`xmit`) and `fdrread.cls` (`volume` and
`extractVolume`), and the routines they share with other tools are in
`toolutil.cls`; their routines are public, for other programs to use.
The packages must be in the same directory as the commands. In Python
each program is a module whose `main` runs only when it is the command:
`xmiread.extract`, `xmiwrite.xmit`, `fdrread.volume` and
`fdrread.extract_volume`, with `toolutil.py`.

WYLBUR edit format is in its own package, `wylbur.cls` and `wylbur.py`,
used by all three tools: decoding, encoding, and the test for a load
module's directory entry. Its comment gives the block layout, from
Gerhard Postpischil's `WDCOM` and compression routines in `@SERVICE`
(CBT Tape File 860), and the two forms of line numbers (a fullword of
the number times 1000, or a halfword integer part and a halfword of
thousandths). Tested on the 268 WYLBUR members of two FDR dumps: each
decodes and encodes back to the same lines, and to the same bytes with
WYLBUR's own block limit there (3156 bytes, BLKSIZE=3665).

In Python the library routines raise an exception when they cannot go
on, and the command catches it, prints its text and ends with return
code 1. The text is the message without the program's name, which the
command adds in front (`xmiread: `, `xmiwrite: ` or `fdrread: `). Files
that cannot be read or written raise `OSError`, which is passed
through; the xmiwrite command reports it as `xmiwrite: cannot open `*path*.
In the texts, italic words stand for the actual values; in fdrread's,
*name* is `volume`'s `name` argument (default `the tape`), to which the
command passes the tape's path. *where* names the unload: `tape file `*n*` of `*path*,
`file `*n*` of `*path* (an XMIT file with more than one file), or *path*.

| Exception | Raised by | Text |
|-----------|-----------|------|
| `xmiread.XmireadError` | `load_codepage` | `no code page table for CP=`*spec*` (looked for `*paths*`)` |
| `xmiwrite.XmiwriteError` | `xmit` | *src*` is not a directory, an XMIT file or an AWS tape` |
| | | *src*` is an AWS tape, and FILE= is not given` |
| | | `RECFM=`*x*` is not F or FB` |
| | | `BLKSIZE=`*b*` is not a multiple of LRECL=`*l* |
| | | `BLKSIZE=`*b*` is over 32760` |
| | | `FILE=`*x*` is not a whole number` |
| | | *path*` has no file `*n*`: its files are 1-`*k* |
| | | *path*` holds no IEBCOPY unload` |
| | | *path*` holds `*k*` unloads (files `*a*`, `*b*`), and FILE= is not given` |
| | | *where*` is not an IEBCOPY unload` |
| | | `ADD=: `*where*` has RECFM=`*r*`, not F, FB or U` |
| | | `ADD=: member `*name*` in `*where*` is a load module` |
| | | `ADD=: member `*name*` in `*where*` is not WYLBUR edit format` |
| | | `ADD=: `*where*` has keys (KEYLEN=`*k*`)` |
| | | `ADD=: member `*name*` in `*where*` has notes` |
| | | `ADD=: alias `*name*` in `*where*` has TTR `*tttttt*`, and no member has that TTR` |
| | | `the member at TTR `*tttttt*` in `*where*` is not in the directory` |
| | | `the directory of `*where*` has `*j*` members, the unload `*m* |
| `fdrread.FdrError` | `volume` | *name*` has no data file` |
| | | *name*` has no track images: not an FDR dump?` |

The ooRexx packages do not raise conditions, since THROW needs ooRexx
5.3 and the installed rexx is 5.2: a routine that cannot go on writes the same message to
`.stderr`, with the program's name in front as the Python command
prints it, and returns `.nil`. Where Python raises `OSError`,
`xmiwrite.cls` writes `xmiwrite: cannot open `*path* and returns `.nil`.
`toolutil.cls`'s `writeBin` returns `.nil` if it cannot open the file.

### fdrread (ooRexx and Python)

Rebuild a disk volume from an FDR full-volume dump on an AWS tape and
extract its data sets, with a map of the volume. Data in WYLBUR edit
format is decoded to text, as xmiread does: `member.txt` and
`member.wylnum`, while load modules (told by their directory entries)
are written raw. Written by Claude (Opus 5.5).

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

### xmiwrite (ooRexx and Python)

Write a TSO XMIT file of a PDS, as CBT Tape files are distributed: the
reverse of xmiread. The source is either a directory of members as
xmiread writes them (`member.txt` text, `member.bin` raw records), an
XMIT file of a PDS, or a file of an AWS tape that holds an IEBCOPY
unload; an unload is wrapped unchanged. Members from a directory get ISPF statistics (today's date,
the line count, `ID=`), or none with `STATS=NO`. With `ADD=dir`, the
members of a directory are added to the XMIT file's or tape's unload,
which is then rebuilt (RECFM F, FB, or U in WYLBUR edit format: each
`member.txt` is encoded, numbered from its `member.wylnum` if there is
one, else 1, 2, 3 ..., in blocks up to the unload's BLKSIZE); each original member keeps its records and its directory user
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
rexx src/xmiwrite.rex in.xmi out.xmi [FILE=n] [ADD=dir] [STATS=YES|NO]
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

### pdfxref (ooRexx and Python)

A catalog of PDF manual libraries, both IBM indexed PDF packages and
loose folders of PDFs. For several products and releases side by side,
it records each PDF's file, form code (order number), title and section.
It can search across the libraries and open a manual in a chosen viewer.
Written by Claude (Opus 5.5).

```
rexx src/pdfxref.rex BUILD TOC|FOLDER product release dir [CAT=catdir]
rexx src/pdfxref.rex LIST [CAT=catdir]
rexx src/pdfxref.rex QUERY [CAT=catdir] [PROD=p] [REL=r] term ...
rexx src/pdfxref.rex OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key
rexx src/pdfxref.rex CONTENTS [CAT=catdir] [PROD=p] [REL=r] [BROWSER=cmd]
rexx src/pdfxref.rex SEARCH [CAT=catdir] [PROD=p] [REL=r] [MANUALS='key ...'] [WORDS='w ...'] [PHRASE='w ...'] [REGEX=pcre]
rexx src/pdfxref.rex TRACK [CAT=catdir] url [localfile]
rexx src/pdfxref.rex CHECK [CAT=catdir]
rexx src/pdfxref.rex CHANGELEVEL [CAT=catdir] product release1 release2
rexx src/pdfxref.rex CHANGETEXT [CAT=catdir] [PROD=p] [REL=r] [LINES=YES] key [key2]
```

The Python version, `src/pdfxref.py`, takes the same arguments. The
catalog directory is `CAT=`, else the environment variable `PDFXREF`.
`BUILD TOC` reads an IBM package's table of contents: z/OS's
`1.READ_ME_FIRST_*_TOC.htm` or z/VM's `1._IBM_zVM_*_Open_Me_First.html`,
whose "Updated" month it keeps in the library's `updated` column.
Where the table of contents gives no date, `updated` is the PDF's own
(its ModDate, else its CreationDate); for a scan, that is when it was
scanned. `QUERY` and `OPEN` show it.
`CONTENTS` opens that table of contents in a browser (`BROWSER=`, else
`PDFXREF_BROWSER`, else the system's default). Where a PDF has no
real Title (empty, "untitled", or one word such as `HPRF480`), pdfxref
takes the title from its first page. `BUILD` also keeps each PDF's
text, and `SEARCH` searches it: `WORDS=` (all on one page), `PHRASE=`
(in sequence) and `REGEX=` (PCRE2, through `pcre2.cls` or `pcre2lib.py`), ignoring case,
within `PROD=`, `REL=` and `MANUALS=` (keys as for `OPEN`). It lists
form, page and an excerpt of the line. `BUILD
FOLDER`, and any PDF the TOC does not list, takes the title and form
code from the PDF itself, which needs Poppler's `pdfinfo` and
`pdftotext`. `OPEN` uses `VIEWER=`, else `PDFXREF_VIEWER`, else the
system's default for PDF files; `%f` in the viewer command stands for
the quoted path. It has been tested with Foxit PDF Reader and Adobe
Acrobat on Windows. `TRACK` puts a standalone manual on a tracking
list: IBM's URL for its PDF (with the form code in the file name) and
your copy. `CHECK` asks IBM for headers only, so nothing is downloaded.
It reports whether each tracked PDF is still there, whether the next
edition is, and whether your copy has IBM's size. It uses `curl`,
because IBM refuses Python's own HTTP client. `CHANGELEVEL` compares two
libraries, usually two releases of a product. It lists each manual that
was added, dropped, or has a newer or older edition. `CHANGETEXT` shows
what changed in the text of a manual: between two manuals, or between
the two newest editions of one. It removes running heads and feet
before comparing, and uses Poppler's `pdftotext` and `git diff
--no-index`, by word, or by line with `LINES=YES`. A key with `*` or `?`
is a pattern, matched against the form code, the file name and the
title, so `"*Assembler Services Reference*"` takes in every volume of a
set; `OPEN` and `CHANGETEXT` accept patterns. The ooRexx version
needs ooRexx 5.3 or later (CATCH and THROW). The full description is in the comment at the top of each
version.

### manuals (ooRexx; experimental, not tested on Linux)

One shelf for the manuals on a system, wherever they came from, and the
programs that show them. Needs ooRexx 5.3. Written by Claude (Opus 5.5).
**Experimental: tested only on Windows 11, not on Linux.**

```
rexx src/manuals.rex LIST [SOURCE=s] [word ...]
rexx src/manuals.rex SEARCH word ...
rexx src/manuals.rex SHOW [SOURCE=s] [PAGE=n] [VIEWER=name] word ...
rexx src/manuals.rex ADD TOC|FOLDER product release directory
rexx src/manuals.rex RECORD file product release title url [form]
rexx src/manuals.rex WHERE product [release]
rexx src/manuals.rex CHECK
rexx src/manuals.rex SETTINGS
rexx src/manualsgui.rex
```

The sources are:

- **Collections**: the libraries in pdfxref's catalog, with page search.
  `ADD` is pdfxref's `BUILD`. This source alone needs `rxpcre2`; if it
  cannot be loaded, the other sources are listed and the problem is
  reported.
- **Downloads**: documents that Claude (or anybody) downloaded. `RECORD`
  notes the file, its URL, date and size; `CHECK` reports files that are
  gone or have changed size; `WHERE` gives the directory for a product.
- **Packages**: PDF and HTML documents that a package manager installed:
  pacman (Arch, and MSYS2 on Windows), dpkg (`.deb`: Debian, Ubuntu),
  rpm (Fedora, Red Hat, SUSE), Homebrew and FreeBSD's pkg. Windows has no record of which files a program installed, so there
  it looks in the directories that the registry's uninstall entries name.
  TeX Live's trees (directories named `texlive` or `texmf...`) are left
  out: most of their PDFs are pictures used by LaTeX packages. dpkg, rpm
  and pkg list every file a package installed, so from them only files
  in a documentation directory (`doc`, `docs`, `documentation`, `help`,
  `manual`, `manuals`, `gtk-doc` or `devhelp`) are kept. A file that the
  package manager records but that is not on disk is listed, marked
  `(missing)`.
- **Folders**: any other directories.

The settings file is text: the document root, a layout for each product
(such as `IBM/zOS/{release}`), folders, package managers, and any number
of named PDF viewers and web browsers as command templates with `%f`
(file), `%p` (page) and `%u` (URL). `src/manuals.cls` documents it.
Showing a document reports an error when the viewer's program is not
installed or not on the PATH, or when the command fails.

`manualsgui.rex` is the same in an ooDialog window, with a dialog for
the settings. It is a test case for ooDialog on other systems, so it
keeps to what Tom Dyer's Qt port supports. Tested only on Windows 11
with ooRexx 5.3.0 beta r13890, and with Foxit PDF Reader and Adobe
Acrobat at a page. Tom Dyer ran it on Linux, unchanged, in three
renderers of his ooDialog port (the browser by WebAssembly, Qt6, and
ncurses) and ran `manuals.rex` with dpkg on Ubuntu 24.04; rpm, pkg,
Homebrew and a desktop with a window manager have not been tried, and
their output was tested only with sample lines (`src/manuals-test.rex`).

### PCRE2 (ooRexx and Python)

Perl-compatible regular expressions, by the PCRE2 library
(https://www.pcre.org/). `src/pcre2.cls` gives ooRexx the classes
`PCRE2` (a compiled pattern: `match`, `matches`, `lines`, `names`) and
`PCRE2Match`; `src/pcre2lib.py` is the same in Python. Both take flags
`i m s x n u` and give the same messages; ooRexx positions are 1-based,
Python's 0-based. The ooRexx class needs the native library `rxpcre2`
(C++, `src/rxpcre2/rxpcre2.cpp`), built by `src/rxpcre2/GNUmakefile` on
Windows (MinGW-w64 gcc, as in MSYS2; PCRE2 is linked in) or Linux (gcc,
the system's libpcre2-8): `make`, `make test`, `make install`. The Python
module calls the PCRE2 library directly through ctypes, so it needs no
compiler: set `PCRE2_LIBRARY` to the library's path, or put it where the
system finds libraries. The ooRexx class needs ooRexx 5.0 or later. The
full description is in the comment at the top of each file. Written by
Claude (Opus 5.5).

### CBT Tape submissions (`cbt/`, ooRexx)

`cbt/GNUmakefile` builds each package's CBT Tape submission with the
same structure as the CBT Tape's other files: a PDS of 80-byte records,
archived as an XMIT file. The PDS holds an `@FILENNN` member describing
the package, a `$README`, a `$LICENSE`, and the released zips folded into
FB-80 members, which you download in binary to get the zip back. The
CBT Tape's own File 001 describes that convention. `make TAPETOOLS` and
`make EDITMACROS` write `out/<name>.XMI` and `out/<name>-@FILENNN.txt`.
`make install` copies them to the directory named by the environment
variable `CBTDIR`. The descriptions are `cbt/TAPETOOLS.txt` and
`cbt/EDITMACROS.txt`; `cbt/cbtfile.cls` gives their format. In the
readme and license members, the name forms that EBCDIC cannot hold are
replaced, and lines over 80 columns are wrapped. Each submission is
built from the released zips, and from the readmes and license as they
were at the release tags. Written by Claude (Opus 5.5).

### FirefoxSession (ooRexx)

Report on and tidy a Firefox session store: count, list and sort the
tabs, close duplicates, and close the YouTube tabs whose video is
private or removed. The container comes from RexxLZ4 and the JSON from
ooRexx json.cls, so neither format is implemented twice. Nothing is
written without --apply, every write backs the file up and verifies its
round trip, and a write is refused while Firefox is running.

### RexxLZ4 (ooRexx)

LZ4 in ooRexx, needing no Java and no external library: decoding of the
block format, decoding of the frame format with its content checksum
verified, and compression by hash table and greedy matching.
Decoding runs at about 30 MiB/s on ooRexx 5.2 -- a 3.2 MB Firefox
session store expands to 16.9 MB in half a second -- because LZ4 moves data
in runs rather than byte by byte. Compressing is far slower, about
0.9 MiB/s, at a ratio of 6.3 to 1 on JSON, which is a shade better than the
reference implementation's own fast mode and about 90 times slower. An optional ooRexx external function package in `native/`, written from
the same specification, encodes a block in C: about 500 times faster for
0.1% more output, and the package runs without it. Firefox's `mozLz40`
container is a client of the package, in `mozlz4.cls`; `lz4.cls` knows
about no application. Everything takes and returns byte
strings and nothing translates a code page. Written by Claude (Opus 5)
from the LZ4 block and frame specifications. See
[RexxLZ4/README.md](RexxLZ4/README.md).

```
rexx RexxLZ4/lz4.rex decode recovery.jsonlz4 session.json
```

## Comparisons

- `ISPF-LPEX-mapping/ISPF-LPEX-mapping.bib`: a BibTeX bibliography of
  IBM's documentation of the LPEX and ISPF editors. The comparison is in
  [ISPF-IDz-mapping](https://github.com/shmuelmetz/ISPF-IDz-mapping).
- [Wylbur-NIH-SuperWylbur](Wylbur-NIH-SuperWylbur/README.md): the command
  syntax of NIH WYLBUR (1978) and SuperWylbur 4.3, command by command,
  with the conflicts between them.

## Techniques

Papers on programming techniques, in TeX (build with `xelatex`, twice).

- `Techniques/BXH-switches.tex`: testing successive switches with BXH and
  BXLE (William Collier's technique, IBM TR 00.1412-1, 1966).

## Platform notes

| Platform   | Perl first line              | ooRexx first line      |
|------------|------------------------------|------------------------|
| OS/2 / ArcaOS | `extproc perl.exe -SW`  | `extproc rexx.exe`     |
| *ix / macOS   | `#!/usr/bin/env perl`   | `#!/usr/bin/env rexx`  |
| Windows       | (none -- file assoc)    | (none -- file assoc)   |

Use `build.rex` to produce platform-specific distributions from the
clean source files in `src/`.

## Dependencies

### ooRexx
- ooRexx 4.0 or later: https://sourceforge.net/projects/oorexx/
- RexxUtil (ships with ooRexx)

### Perl
- Perl 5.10.0 or later
- See `docs/CPAN-deps.md` for the full dependency list for unobfuscate

## License

See individual files. unobfuscate has a custom license (unmodified
redistribution free; modified must be open source, no closed-source
dependencies). Other tools are MIT licensed.

## Author

Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה) <smetz3@gmu.edu>
https://mason.gmu.edu/~smetz3

[docs/MANUALS.md](docs/MANUALS.md) lists the reference manuals this project is read against, each with its local path and a URL to fetch it from.
