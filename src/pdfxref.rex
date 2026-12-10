/* pdfxref.rex -- catalog of PDF manual libraries (IBM indexed PDF packages
and loose folders of PDFs): file, form code (order number), title and
section, for several products and releases side by side; search across
them, and open a manual in a chosen viewer.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: pdfxref.py (Python).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).  Needs ooRexx 5.3 or later (CATCH and THROW); not for
OREXX or TSO/E REXX.

This is the command, and only a wrapper: the package pdfxref.cls (the
class Catalog and the public routines) does the work.  The command parses
its arguments, calls the package, prints the results, and reports the
condition USER PdfxrefError that the package throws.

usage: rexx pdfxref.rex BUILD TOC|FOLDER product release dir [CAT=catdir]
       rexx pdfxref.rex LIST [CAT=catdir]
       rexx pdfxref.rex QUERY [CAT=catdir] [PROD=p] [REL=r] term ...
       rexx pdfxref.rex OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key
       rexx pdfxref.rex CONTENTS [CAT=catdir] [PROD=p] [REL=r] [BROWSER=cmd]
       rexx pdfxref.rex SEARCH [CAT=catdir] [PROD=p] [REL=r] [MANUALS='key ...']
                               [WORDS='w ...'] [PHRASE='w ...'] [REGEX=pcre]
       rexx pdfxref.rex TRACK [CAT=catdir] url [localfile]
       rexx pdfxref.rex CHECK [CAT=catdir]
       rexx pdfxref.rex CHANGELEVEL [CAT=catdir] product release1 release2
       rexx pdfxref.rex CHANGELEVEL [CAT=catdir] product1 release1 product2 release2
       rexx pdfxref.rex CHANGETEXT [CAT=catdir] [PROD=p] [REL=r] [LINES=YES] key [key2]

The catalog is a directory (CAT=, default the environment variable
PDFXREF) holding one library file per product and release,
product_release.tsv: UTF-8, tab-separated; a line "#root" TAB the
library's directory, a line "#library" TAB product TAB release, a
header, and one row per PDF, sorted by file:
  file  form  title  section  present  form_source  updated
file is relative to the root, with / between directories; present is yes
or MISSING (listed in the TOC, not in the directory); form_source is TOC,
file name or front matter; updated is the month (yyyy-mm) the TOC says
the manual was last updated, where it says (z/VM's does), else the PDF's
own date (yyyy-mm-dd: its ModDate, else its CreationDate, from pdfinfo),
else empty.  The PDF's date can mislead: for a scan it is the date of the
scan.  A library file of an older pdfxref has no updated column; it is
read as empty.

BUILD TOC reads an IBM indexed PDF package: its table of contents (z/OS:
1.READ_ME_FIRST_*_TOC.htm; z/VM: 1._IBM_zVM_*_Open_Me_First.html) gives
section, title, order number and file of each PDF.  A PDF the TOC
does not list, and every PDF under BUILD FOLDER (subdirectories
included, the subdirectory as section), gets its title from the PDF's
Title (pdfinfo) and its form code from its file name or else the first
one in its first four pages (pdftotext).  Where the Title is no title
(empty, "untitled", or one word, such as HPRF480 or JREF.ps), the title
is the longest of the first six non-blank lines of the first page that
could be a title (no form code, at most 80 bytes, at least half its
non-blank bytes letters), else the file's name without .pdf.  pdfinfo
and pdftotext are from
Poppler and must be on the PATH.  BUILD replaces that product and
release's library file.  It also keeps the text of each present PDF for
SEARCH, in product_release.text beside the library file (pdftotext;
ligatures such as fi spelled out); it extracts only where the PDF is
newer than its text, removes texts of PDFs no longer there, and reports
how many texts it extracted, found current, or could not extract.

SEARCH finds pages in the texts: WORDS= every word on the page, in any
order; PHRASE= the words in sequence (across line ends); REGEX= a line a
Perl-compatible regular expression matches (PCRE2 in UTF-8 mode, by
pcre2.cls; its native library rxpcre2 must be built and installed, see
rxpcre2\GNUmakefile).  Given
together, a page must satisfy each.  All ignore case.  A word is a run
of letters, digits and non-ASCII characters; WORDS=z/OS is z and os.
PROD= and REL= select libraries; MANUALS= keys (separated by blanks),
each selecting manuals as OPEN's key does, select manuals (a form code
without its suffix is the newest edition; SC24-6252-* is every one).
It lists product, release, form (else file name), page (counted as a
PDF viewer counts them, not as printed) and up to 100 bytes of the line,
around the match.

LIST shows each library: product, release, rows, root.

QUERY lists the rows of every library (or those PROD= and REL= select,
ignoring case) in which every term occurs, ignoring case, in the file,
form code or title: product, release, form, updated, file and title in columns,
sorted by title, then product, release and file.  A form code without
its suffix (SA22-7832) finds every edition.  Searching never opens a
file.

CHANGELEVEL compares two libraries, usually two releases of a product: each
manual that differs, by title, with a mark, the old and new form codes,
and the title.  Manuals match by base form code (without the edition),
else by file name.  The marks are + (only in the second library), -
(only in the first), > (the second has a newer edition) and < (an older
one).  Where nothing differs it says no changes.

CHANGETEXT shows what changed in the text of a manual.  With two keys,
from the manual key selects to the one key2 selects (each as for OPEN).
With one key, from the second newest edition present to the newest: key
is a form code without its edition, or a pattern, which compares the
two newest editions of each manual it matches (one with a single
edition is reported and skipped).  The text is pdftotext's, without the
running heads and feet: of the first two and last two non-blank lines
of each page, those that are a page number (digits, or i v x l c d m)
and those that, digits aside, are among those lines on three pages or
more.  git diff --no-index compares the texts, by word, or by line with
LINES=YES; git must be on the PATH.  Where nothing changed it says no
changes from form to form.

A key with * (any characters) or ? (any one character) is a pattern: it
matches, ignoring case, the form code, the file name or the title, so
"*Assembler Services Reference*" matches every volume of that set.
OPEN and CHANGETEXT take patterns.

TRACK adds a manual to the tracking list, track.txt in the catalog: url is
IBM's PDF of it, whose file name holds its form code (for instance
https://www.ibm.com/docs/en/module_1678991624569/pdf/SA22-7832-14.pdf),
and localfile your copy.  An entry for the same base form code is
replaced.  CHECK asks IBM for the headers only (nothing is downloaded):
whether each tracked PDF is still there, and whether the next two
editions are; and it compares IBM's size with your copy's.  It lists
form, state (current, newer: form, HTTP n, or no answer), IBM's size
and date, and same size, size differs (your size) or missing.  It uses
curl, which must be on the PATH.

OPEN opens one manual.  key is a form code (without its suffix: the
newest edition), a file name or a pattern.  If key selects more than one manual,
OPEN lists them and opens none.  The viewer is VIEWER=, else the
environment variable PDFXREF_VIEWER, else the system's default for PDF
files; %f in it stands for the quoted path, which is otherwise appended.

CONTENTS shows the table of contents of the IBM package a library was
built from (BUILD TOC), IBM's own page with its links to the PDFs, in a
browser.  PROD= and REL= must select one library; if they select more,
CONTENTS lists them.  The browser is BROWSER=, else the environment
variable PDFXREF_BROWSER, else the system's default for HTML files; %f
as for VIEWER=.

Exit code 1 if nothing matches, on an error, or if CHECK finds a manual
that is not current or a copy whose size differs.
*/
-- The command line: a wrapper for the package pdfxref.cls.
  parse arg cmdline
  opt = .stem~new
  opt['CAT'] = value('PDFXREF', , 'ENVIRONMENT')
  opt['PROD'] = ''; opt['REL'] = ''; opt['LINES'] = ''
  opt['WORDS'] = ''; opt['PHRASE'] = ''; opt['REGEX'] = ''; opt['MANUALS'] = ''
  opt['VIEWER'] = value('PDFXREF_VIEWER', , 'ENVIRONMENT')
  opt['BROWSER'] = value('PDFXREF_BROWSER', , 'ENVIRONMENT')
  args = splitArgs(cmdline)
  if args~items > 0 then cmd = args[1]~upper; else cmd = ''
  words = splitOptions(args~section(2), opt)
  do
    select
      when cmd == 'BUILD' & words~items == 4 then do
        res = .Catalog~new(opt['CAT'])~build(words[1], words[2], words[3], words[4])
        parse value res[2]~counts with n miss extra
        say res[1]':' n 'rows;' miss 'listed but missing;' extra 'present but not in TOC'
        say 'texts:' res[3][1] 'extracted,' res[3][2] 'current,' res[3][3] 'failed'
        exit 0
      end
      when cmd == 'SEARCH' & words~items == 0 & (opt['WORDS'] \== '' | opt['PHRASE'] \== '' | opt['REGEX'] \== '') then do
        hits = .Catalog~new(opt['CAT'])~search(opt['WORDS'], opt['PHRASE'], opt['REGEX'], opt['PROD'], opt['REL'], opt['MANUALS'])
        if hits~items = 0 then throw user PdfxrefError description ('no page matches' asked(opt))
        do line over showSearch(hits); say line; end
        exit 0
      end
      when cmd == 'LIST' & words~items == 0 then do
        cat = .Catalog~new(opt['CAT'])
        libs = cat~libraries
        if libs~items = 0 then throw user PdfxrefError description ('no libraries in' cat~directory)
        do line over showLibraries(libs); say line; end
        exit 0
      end
      when cmd == 'QUERY' & words~items > 0 then do
        hits = .Catalog~new(opt['CAT'])~query(words, opt['PROD'], opt['REL'])
        if hits~items = 0 then throw user PdfxrefError description ('no manual matches' wanted(words, opt))
        do line over show(hits); say line; end
        exit 0
      end
      when cmd == 'OPEN' & words~items == 1 then do
        cat = .Catalog~new(opt['CAT'])
        say cat~open(theOne(cat, words[1], opt), opt['VIEWER'])
        exit 0
      end
      when cmd == 'CONTENTS' & words~items == 0 then do
        cat = .Catalog~new(opt['CAT'])
        libs = cat~libraries(opt['PROD'], opt['REL'])
        what = wanted(.array~new, opt)
        if libs~items = 0 then do
          if what \== '' then throw user PdfxrefError description ('no library matches' what)
          throw user PdfxrefError description ('no libraries in' cat~directory)
        end
        if libs~items > 1 then do
          do line over showLibraries(libs); say line; end
          if what \== '' then m = libs~items 'libraries match' what
          else m = libs~items 'libraries are in' cat~directory
          throw user PdfxrefError description (m'; narrow with PROD= or REL=')
        end
        say cat~contents(libs[1], opt['BROWSER'])
        exit 0
      end
      when cmd == 'CHANGETEXT' & (words~items == 1 | words~items == 2) then do
        cat = .Catalog~new(opt['CAT'])
        if words~items == 2 then pairs = .array~of(.array~of(theOne(cat, words[1], opt), theOne(cat, words[2], opt)))
        else pairs = textPairs(cat, words[1], opt)
        do p over pairs
          out = cat~changetext(p[1], p[2], opt['LINES']~upper == 'YES')
          if out~items = 0 then say 'no changes from' label(p[1]) 'to' label(p[2])
          else do line over out; say line; end
        end
        exit 0
      end
      when cmd == 'CHANGELEVEL' & (words~items == 3 | words~items == 4) then do
        if words~items == 3 then words = .array~of(words[1], words[2], words[1], words[3])
        rows = .Catalog~new(opt['CAT'])~changelevel(words[1], words[2], words[3], words[4])
        if rows~items = 0 then say 'no changes'
        else do line over showChangeLevel(rows); say line; end
        exit 0
      end
      when cmd == 'TRACK' & words~items >= 1 & words~items <= 2 then do
        if words~items = 1 then words~append('')
        say 'tracking' .Catalog~new(opt['CAT'])~track(words[1], words[2])
        exit 0
      end
      when cmd == 'CHECK' & words~items == 0 then do
        cat = .Catalog~new(opt['CAT'])
        if cat~tracked~items = 0 then throw user PdfxrefError description ('nothing is tracked in' cat~directory)
        res = cat~check
        do line over showChecks(res[1]); say line; end
        if res[2] then exit 0
        exit 1
      end
      otherwise nop
    end
  catch c = user PdfxrefError
    .stderr~lineout('pdfxref:' c~description)
    exit 1
  end
  .stderr~lineout('usage: rexx pdfxref.rex BUILD TOC|FOLDER product release dir [CAT=catdir]')
  .stderr~lineout('       rexx pdfxref.rex LIST [CAT=catdir]')
  .stderr~lineout('       rexx pdfxref.rex QUERY [CAT=catdir] [PROD=p] [REL=r] term ...')
  .stderr~lineout('       rexx pdfxref.rex OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key')
  .stderr~lineout('       rexx pdfxref.rex TRACK [CAT=catdir] url [localfile]')
  .stderr~lineout('       rexx pdfxref.rex CHECK [CAT=catdir]')
  .stderr~lineout('       rexx pdfxref.rex CHANGELEVEL [CAT=catdir] product release1 release2')
  .stderr~lineout('       rexx pdfxref.rex CHANGELEVEL [CAT=catdir] product1 release1 product2 release2')
  .stderr~lineout("       rexx pdfxref.rex SEARCH [CAT=catdir] [PROD=p] [REL=r] [MANUALS='key ...'] [WORDS='w ...'] [PHRASE='w ...'] [REGEX=pcre]")
  .stderr~lineout('       rexx pdfxref.rex CONTENTS [CAT=catdir] [PROD=p] [REL=r] [BROWSER=cmd]')
  .stderr~lineout('       rexx pdfxref.rex CHANGETEXT [CAT=catdir] [PROD=p] [REL=r] [LINES=YES] key [key2]')
  exit 1

::routine asked                -- what a SEARCH asked for, for messages:
  use arg opt                  -- WORDS=, PHRASE= and REGEX= (quoted), PROD=
  s = ''                       -- and REL=, as given
  do k over .array~of('WORDS', 'PHRASE', 'REGEX', 'MANUALS')
    if opt[k] \== '' then s = s k"='"opt[k]"'"
  end
  do k over .array~of('PROD', 'REL')
    if opt[k] \== '' then s = s k'='opt[k]
  end
  return s~strip('L', ' ')

::routine theOne               -- the one present manual key selects; if
  use arg cat, key, opt        -- more do, lists them and throws
  hits = cat~select(key, opt['PROD'], opt['REL'])
  if hits~items = 0 then throw user PdfxrefError description ('no manual matches' wanted(.array~of(key), opt))
  if hits~items > 1 then do
    do line over show(hits); say line; end
    throw user PdfxrefError description (hits~items 'manuals match' wanted(.array~of(key), opt)';' -
      'narrow with PROD=, REL= or a full form code')
  end
  return hits[1]

::routine textPairs            -- for CHANGETEXT with one key: (older,
  use arg cat, key, opt        -- newer) for the two newest editions of each
  if isPattern(key) then       -- manual key names (see above)
    bases = cat~bases(key, opt['PROD'], opt['REL'])
  else if isBaseForm(key) then bases = .array~of(key~upper)
  else throw user PdfxrefError description (key 'is not a form code without its edition' -
    'or a pattern; to compare two manuals, name both')
  pairs = .array~new
  do b over bases
    e = cat~editions(b, opt['PROD'], opt['REL'])
    if e~items >= 2 then pairs~append(.array~of(e[2], e[1]))
    else if \isPattern(key) then do
      if e~items = 0 then throw user PdfxrefError description ('no manual matches' wanted(.array~of(key), opt))
      throw user PdfxrefError description ('only one edition of' b 'is present:' e[1][4][2])
    end
    else say 'only one edition of' b 'is present:' e[1][4][2]
  end
  if pairs~items = 0 then throw user PdfxrefError description ('no manual with two editions matches' -
    wanted(.array~of(key), opt))
  return pairs

::requires 'pdfxref.cls'
::requires 'toolutil.cls'
