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

The catalog is a directory (CAT=, default the environment variable
PDFXREF) holding one library file per product and release,
product_release.tsv: UTF-8, tab-separated; a line "#root" TAB the
library's directory, a line "#library" TAB product TAB release, a
header, and one row per PDF, sorted by file:
  file  form  title  section  present  form_source
file is relative to the root, with / between directories; present is yes
or MISSING (listed in the TOC, not in the directory); form_source is TOC,
file name or front matter.

BUILD TOC reads an IBM indexed PDF package: its 1.READ_ME_FIRST_*_TOC.htm
gives section, title, order number and file of each PDF.  A PDF the TOC
does not list, and every PDF under BUILD FOLDER (subdirectories
included, the subdirectory as section), gets its title from the PDF's
Title (pdfinfo) and its form code from its file name or else the first
one in its first four pages (pdftotext); pdfinfo and pdftotext are from
Poppler and must be on the PATH.  BUILD replaces that product and
release's library file.

LIST shows each library: product, release, rows, root.

QUERY lists the rows of every library (or those PROD= and REL= select,
ignoring case) in which every term occurs, ignoring case, in the file,
form code or title: product, release, form, file and title in columns,
sorted by title, then product, release and file.  A form code without
its suffix (SA22-7832) finds every edition.  Searching never opens a
file.

OPEN opens one manual.  key is a form code (without its suffix: the
newest edition) or a file name.  If key selects more than one manual,
OPEN lists them and opens none.  The viewer is VIEWER=, else the
environment variable PDFXREF_VIEWER, else the system's default for PDF
files; %f in it stands for the quoted path, which is otherwise appended.

Exit code 1 if nothing matches, or on an error.
*/
-- The command line: a wrapper for the package pdfxref.cls.
  parse arg cmdline
  opt = .stem~new
  opt['CAT'] = value('PDFXREF', , 'ENVIRONMENT')
  opt['PROD'] = ''; opt['REL'] = ''
  opt['VIEWER'] = value('PDFXREF_VIEWER', , 'ENVIRONMENT')
  args = splitArgs(cmdline)
  if args~items > 0 then cmd = args[1]~upper; else cmd = ''
  words = splitOptions(args~section(2), opt)
  do
    select
      when cmd == 'BUILD' & words~items == 4 then do
        res = .Catalog~new(opt['CAT'])~build(words[1], words[2], words[3], words[4])
        parse value res[2]~counts with n miss extra
        say res[1]':' n 'rows;' miss 'listed but missing;' extra 'present but not in TOC'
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
        hits = cat~select(words[1], opt['PROD'], opt['REL'])
        if hits~items = 0 then throw user PdfxrefError description ('no manual matches' wanted(words, opt))
        if hits~items > 1 then do
          do line over show(hits); say line; end
          throw user PdfxrefError description (hits~items 'manuals match' wanted(words, opt)';' -
            'narrow with PROD=, REL= or a full form code')
        end
        say cat~open(hits[1], opt['VIEWER'])
        exit 0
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
  exit 1

::requires 'pdfxref.cls'
::requires 'toolutil.cls'
