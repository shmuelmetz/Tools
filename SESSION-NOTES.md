# Session notes: tools

The authoritative record of open work in this repository (see
Personal/docs/PERSONAL-RULES.md, "Session management").

## manuals: open items

Written 2026-12-14 at Shmuel's request: "create a framework for reading
manuals as a test case for cross platform ooDialog", handling documents
installed by the host's package manager, documents downloaded by Claude,
indexed PDF collections, and configuration of the directory structure,
PDF viewers and web browsers. manuals.cls has no GUI in it; a new kind
of source or package manager is one subclass.

- Documented as experimental, not tested on Linux (Shmuel, 2026-12-14).
- **Linux**: run manualsgui.rex on Tom Dyer's Qt 6 port (branch
  oodialog-qt6-v0.22 of github.com/animatedads/oorexx; needs Qt 6.4 and
  an ooRexx 5.3 build), and manuals.rex with real dpkg and rpm. Not run
  there yet (no Linux here).
- On Windows 11 under 5.3.0 beta r13890, tested: list, page search,
  resizing, changing and saving settings, bad input, Show and
  double-click, choosing a program (fileNameDialog), opening and
  canceling simpleFolderBrowse. Not tried: choosing a folder there, and
  opening a web browser.
- The tree of sections planned under pdfxref is not in it yet.
- The "windows" package manager is a heuristic, not a file list.
- ooRexx 5.3 is not installed here, only unpacked, so it needs the
  unpacked directory and src\rxpcre2 on the PATH.

## pdfxref: open items

As of 2026-12-09.

- **FETCH**: download manuals; each download needs Shmuel's approval.
  Per-product handlers and Bot Index pages, as discussed when FETCH was
  first planned.
- **Collection full-text index**: each IBM indexed PDF package has an
  Acrobat search index: a `.pdx` descriptor (it begins `%PDX-3.2`) and
  binary `.idx` files beside it (z/VM 7.5: `index.idx` and `index1.idx`,
  86 MB). A browser cannot display these files.
  Checked 2026-12-09: the `.idx` format is not documented. Adobe
  describes only the file layout; PRONOM (fmt/448) gives only `.pdx`
  signatures; Adobe's SDK says Acrobat Search uses an engine licensed
  from Verity. In the z/VM 7.5 index the document table is readable (all
  83 PDF names, PDF-style dates), but the words are not stored as plain
  text ("pipeline" never appears); they look compressed (about 7,900
  possible zlib headers, not confirmed). Reverse-engineering it would be
  costly and uncertain.
  Done instead (2026-12-09): BUILD keeps each PDF's text, and SEARCH
  (his name; options key=value: WORDS=, PHRASE=, REGEX=, MANUALS= to
  select manuals) searches it. REGEX= first went through git grep -P;
  Shmuel rejected that (git is version control, not a regex engine;
  "PCRE2 ... means PCRE2", the library). Now: src/pcre2.cls with the
  native C++ library src/rxpcre2 (GNUmakefile for Windows MinGW and
  Linux), and src/pcre2lib.py by ctypes. Built and tested on Windows
  only; the Linux side of the makefile is untested (no Linux here).
  On this machine the test needs PATH to include src\rxpcre2 (or make
  install) and PCRE2_LIBRARY for Python. Shmuel's decision (2026-12-09):
  "for the time being rely on environment variables" -- no install into
  a PATH directory and no permanent PATH change for now.
- PCRE2 announcement: drafted to oorexx-users (he is not on oorexx-devel
  or pcre2-dev), offering the class to ooRexx; PCRE2 to be asked
  separately (GitHub, no list membership needed) (Claude\drafts\pcre2-oorexx-announcement-
  2026-12-09.txt); Shmuel sends it. Awaiting replies. Not yet tried on
  the z/OS 3.2 package (414 PDFs; extraction took 2 min 48 s for z/VM's
  83).
- **HTML page and GUI**: the GUI can show a collection as a tree of
  sections from the catalog (section, title, form, file, updated), each
  manual opening its PDF. The command line stays a wrapper for the same
  classes and routines.
- **CBT Tape package for pdfxref**, built with tools/cbt like TAPETOOLS
  and EDITMACROS.

Done on 2026-12-09: CHANGELEVEL, CHANGETEXT, wildcard keys, TRACK and
CHECK, CONTENTS, z/VM tables of contents with the `updated` column, and
titles from the first page where a PDF's Title is no title; QUERY shows
`updated`, which falls back on the PDF's own date ("show; use metadata
if no other source").
