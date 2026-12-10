"""pdfxref.py -- catalog of PDF manual libraries (IBM indexed PDF packages
and loose folders of PDFs): file, form code (order number), title and
section, for several products and releases side by side; search across
them, and open a manual in a chosen viewer.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: pdfxref.rex (ooRexx).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).

The work is done by the class Catalog (methods build, libraries, query,
select and open) and the routines below it; they return data and raise
PdfxrefError, and never print.  The command line is a wrapper for them,
and so will the GUI be.

usage: python pdfxref.py BUILD TOC|FOLDER product release dir [CAT=catdir]
       python pdfxref.py LIST [CAT=catdir]
       python pdfxref.py QUERY [CAT=catdir] [PROD=p] [REL=r] term ...
       python pdfxref.py OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key
       python pdfxref.py CONTENTS [CAT=catdir] [PROD=p] [REL=r] [BROWSER=cmd]
       python pdfxref.py SEARCH [CAT=catdir] [PROD=p] [REL=r] [MANUALS='key ...']
                                [WORDS='w ...'] [PHRASE='w ...'] [REGEX=pcre]
       python pdfxref.py TRACK [CAT=catdir] url [localfile]
       python pdfxref.py CHECK [CAT=catdir]
       python pdfxref.py CHANGELEVEL [CAT=catdir] product release1 release2
       python pdfxref.py CHANGELEVEL [CAT=catdir] product1 release1 product2 release2
       python pdfxref.py CHANGETEXT [CAT=catdir] [PROD=p] [REL=r] [LINES=YES] key [key2]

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
pcre2lib.py; the PCRE2 library must be installed).  Given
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
"""
import sys, re, os, glob, subprocess, tempfile, shutil

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toolutil import split_options, unescape  # noqa: E402
from pcre2lib import Pattern, PCRE2Error    # noqa: E402

# A form code: 1-2 capital letters, 2-3 digits, 4 digits, 1-2 digits, as a
# whole word (SA22-7832-14, S550-0435-07, GI13-5664-00).
FORM = re.compile(r'\b([A-Z]{1,2}\d{2,3}-\d{4}-\d{1,2})\b')
BASE_FORM = re.compile(r'^[A-Za-z]{1,2}\d{2,3}-\d{4}$')
WS = re.compile(r'[ \t\r\n\f\v]+')
HEADER = 'file\tform\ttitle\tsection\tpresent\tform_source\tupdated'
# The table of contents of an IBM indexed PDF package: z/OS's, z/VM's.
TOCS = ('1.READ_ME_FIRST*TOC.htm', '1.*Open_Me_First.html')


class PdfxrefError(Exception):
    """An error for the caller to report.  The library raises it with
    one of these texts (k, root, path and the like stand for the actual
    values):

        no catalog: CAT= is not given, and PDFXREF is not set
                                                  (Catalog, when made)
        BUILD kind k is not TOC or FOLDER         (build)
        no 1.READ_ME_FIRST*TOC.htm or 1.*Open_Me_First.html in root
                                                  (build, kind TOC)
        cannot open path                          (a TOC page or library file)
        url names no form code                    (track)
        curl is not on the PATH                   (check)
        no library product release in catdir      (library, changelevel)
        pdftotext is not on the PATH              (changetext, build)
        no texts for product release in catdir; BUILD it again
                                                  (search: a library built
                                                  by an older pdfxref)
        no manual matches MANUALS='keys'          (search)
        cannot compile REGEX='p': at offset n: PCRE2's message   (search)
        REGEX='p' in file: matching failed on line n: PCRE2's message
                                                  (search: a match or
                                                  resource limit, e.g.)
        PCRE2 library not found: set PCRE2_LIBRARY to the path of libpcre2-8
                                                  (search)
        PCRE2_LIBRARY=path cannot be loaded: the system's message   (search)
        pdftotext cannot read path: message       (changetext)
        git is not on the PATH                    (changetext)
        git diff failed: message                  (changetext)

    The command adds these, where what is the words asked for, with
    PROD= and REL= if given:

        no libraries in catdir                    (LIST, CONTENTS)
        no library matches what                   (CONTENTS)
        no page matches what                      (SEARCH; what is WORDS=,
                                                  PHRASE=, REGEX=, MANUALS=,
                                                  PROD= and REL= as given)
        k libraries match what; narrow with PROD= or REL=
        k libraries are in catdir; narrow with PROD= or REL=
                                                  (CONTENTS; the libraries
                                                  are listed first)
        no manual matches what                    (QUERY, OPEN, CHANGETEXT)
        k manuals match what; narrow with PROD=, REL= or a full form code
                                                  (OPEN, CHANGETEXT; the
                                                  manuals are listed first)
        nothing is tracked in catdir              (CHECK)
        key is not a form code without its edition or a pattern; to
          compare two manuals, name both          (CHANGETEXT)
        only one edition of base is present: form (CHANGETEXT)
        no manual with two editions matches what  (CHANGETEXT, a pattern)

    The command prints the text after 'pdfxref: ' and ends with return
    code 1."""


# ------------------------------------------------------------------ BUILD

def cell_text(c):
    """Text of one <td>: tags removed, entities decoded, blanks collapsed."""
    return WS.sub(' ', unescape(re.sub(r'<[^>]+>', '', c))).strip(' ')


def toc_rows(text):
    """[section, title, form, file, updated] for each PDF the TOC lists, in
    order.  z/OS's: a row of (anything,) title, order number and file; a
    row whose order number is 'Order number' heads a section.  z/VM's: a
    row of order number, title, a link to the file, and the month it was
    updated; an <h3> heads a section."""
    rows, section, heading = [], '', ''
    for m in re.finditer(r'<h3.*?</h3>|<tr.*?</tr>', text, re.S | re.I):
        r = m.group(0)
        if r[:3].lower() == '<h3':
            heading = cell_text(r)
            continue
        raw = re.findall(r'<td.*?</td>', r, re.S | re.I)
        c = [cell_text(x) for x in raw]
        link = re.search(r'href="([^"]*)"', raw[2], re.I) if len(raw) == 4 else None
        if link and FORM.fullmatch(c[0]) and link.group(1).lower().endswith('.pdf'):
            rows.append([heading, c[1], c[0], unescape(link.group(1)), month(c[3])])
            continue
        c = c[1:4] if len(c) >= 4 else c
        if len(c) < 3:
            continue
        title, form, fname = c
        if form == 'Order number':          # a section's heading row
            section = title
        elif fname.lower().endswith('.pdf'):
            rows.append([section, title, form, fname, ''])
    return rows


def month(s):
    """'September 2026' as 2026-09; anything else as it is."""
    w = s.split(' ')
    if len(w) == 2 and w[0][:3].title() in MONTHS and len(w[1]) == 4 and w[1].isdigit():
        return f'{w[1]}-{MONTHS.index(w[0][:3].title()) + 1:02d}'
    return s


def run(cmd):
    """stdout of a command as lines ([] if it cannot be run)."""
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             encoding='utf-8', errors='replace').stdout
    except OSError:
        return []
    return out.split('\n')


def pdf_info(path):
    """[Title, date] of a PDF (pdfinfo): date is its ModDate, else its
    CreationDate, as yyyy-mm-dd; '' where it has none."""
    title, dates = '', {}
    for line in run(['pdfinfo', '-isodates', path]):
        k, _, v = line.partition(':')
        v = v.strip(' \t\r')
        if k == 'Title':
            title = v
        elif k in ('ModDate', 'CreationDate') and re.match(r'[0-9]{4}-[0-9]{2}-[0-9]{2}', v):
            dates[k] = v[:10]
    return [title, dates.get('ModDate') or dates.get('CreationDate', '')]


def pdf_form(path):
    """The first form code in the first four pages, or ''."""
    for line in run(['pdftotext', '-l', '4', path, '-']):
        m = FORM.search(line)
        if m:
            return m.group(1)
    return ''


def junk_title(t):
    """Whether a PDF's Title is no title: empty, 'untitled', or one word
    (a file or member name such as HPRF480 or JREF.ps)."""
    t = t.strip(' \t\r')
    return not t or t.lower() == 'untitled' or ' ' not in t


def page_title(path):
    """The title on the first page: of its first six non-blank lines,
    those that look like a title (title_like), the longest (in bytes; the
    first of equals); or ''."""
    lines = [s.strip(' \t\r\f') for s in
             run(['pdftotext', '-enc', 'UTF-8', '-f', '1', '-l', '1', path, '-'])]
    best = ''
    for s in [s for s in lines if s][:6]:
        if title_like(s) and len(s.encode('utf-8')) > len(best.encode('utf-8')):
            best = s
    return best


def title_like(s):
    """Whether a line could be a title: no form code, at most 80 bytes, and
    at least half its non-blank bytes letters (A-Z, a-z)."""
    b = s.encode('utf-8')
    letters = sum(1 for c in b if 65 <= c <= 90 or 97 <= c <= 122)
    return (not FORM.search(s) and len(b) <= 80
            and 2 * letters >= len(b) - b.count(b' '))


def loose_row(root, rel, section):
    """The row of a PDF that no TOC describes.  Its title is the PDF's
    Title, or where that is no title (junk_title), the first page's, else
    the file's name without .pdf; its updated date, the PDF's (pdf_info)."""
    path = os.path.join(root, *rel.split('/'))
    name = rel.split('/')[-1]
    m = FORM.search(name.replace('_', ' '))
    form = m.group(1) if m else pdf_form(path)
    src = 'file name' if m else ('front matter' if form else '')
    title, date = pdf_info(path)
    if junk_title(title):
        title = page_title(path) or (name[:-4] if name.lower().endswith('.pdf') else name)
    return [rel, form, title, section, 'yes', src, date]


def pdfs_under(root, deep):
    """Relative paths (with /) of the PDFs in root, or under it if deep."""
    pat = os.path.join(root, '**', '*.pdf') if deep else os.path.join(root, '*.pdf')
    return [os.path.relpath(p, root).replace(os.sep, '/')
            for p in glob.glob(pat, recursive=deep) if os.path.isfile(p)]


def build_toc(root):
    """Rows for an indexed PDF package."""
    toc = sorted(p for t in TOCS for p in glob.glob(os.path.join(root, t)))
    if not toc:
        raise PdfxrefError(f'no {" or ".join(TOCS)} in {root}')
    try:
        text = open(toc[0], 'rb').read().decode('cp1252', 'replace')
    except OSError:
        raise PdfxrefError('cannot open ' + toc[0]) from None
    rows = toc_rows(text)
    present = set(pdfs_under(root, False))
    listed = {r[3] for r in rows}
    out = [[n, f, t, s, 'yes' if n in present else 'MISSING', 'TOC',
            u or (pdf_info(os.path.join(root, n))[1] if n in present else '')]
           for s, t, f, n, u in rows]
    for n in sorted(present - listed):
        out.append(loose_row(root, n, '(not in TOC)'))
    return sort_rows(out)


def build_folder(root):
    """Rows for a directory of PDFs, subdirectories included."""
    return sort_rows([loose_row(root, n, n.rpartition('/')[0])
                      for n in sorted(pdfs_under(root, True))])


def sort_rows(rows):
    return sorted(rows, key=lambda r: r[0].lower())


# ------------------------------------------------------------------ catalog

def lib_name(product, release):
    """File name of a library: product_release.tsv, unsafe characters _."""
    return re.sub(r'[^A-Za-z0-9.+-]', '_', product + '_' + release) + '.tsv'


class Library:
    """One product and release: its root directory and its rows."""

    def __init__(self, product, release, root, rows):
        self.product, self.release, self.root, self.rows = (
            product, release, root, rows)

    def write(self, path):
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write('#root\t' + self.root + '\n')
            f.write('#library\t' + self.product + '\t' + self.release + '\n')
            f.write(HEADER + '\n')
            for r in self.rows:
                f.write('\t'.join(x.replace('\t', ' ') for x in r) + '\n')

    @staticmethod
    def read(path):
        try:
            with open(path, encoding='utf-8', newline='') as f:
                lines = f.read().split('\n')
        except OSError:
            raise PdfxrefError('cannot open ' + path)
        lib = Library('', '', '', [])
        for l in lines:
            if not l or l == HEADER:
                continue
            c = l.split('\t')
            if c[0] == '#root':
                lib.root = c[1] if len(c) > 1 else ''
            elif c[0] == '#library':
                lib.product, lib.release = (c + ['', ''])[1:3]
            elif not c[0].startswith('#'):
                lib.rows.append(c + [''] * (7 - len(c)))   # older files: 6
        return lib

    def counts(self):
        """(rows, listed but missing, present but not in TOC)."""
        return (len(self.rows), sum(r[4] == 'MISSING' for r in self.rows),
                sum(r[3] == '(not in TOC)' for r in self.rows))


class Catalog:
    """A directory of library files.  A hit is [product, release, root, row]."""

    def __init__(self, directory):
        if not directory:
            raise PdfxrefError('no catalog: CAT= is not given, and PDFXREF is not set')
        self.directory = directory

    def build(self, kind, product, release, root):
        """Catalog the PDFs under root (kind TOC or FOLDER): (file, Library)."""
        root = os.path.abspath(root)
        kind = kind.upper()
        if kind == 'TOC':
            rows = build_toc(root)
        elif kind == 'FOLDER':
            rows = build_folder(root)
        else:
            raise PdfxrefError('BUILD kind ' + kind + ' is not TOC or FOLDER')
        os.makedirs(self.directory, exist_ok=True)
        path = os.path.join(self.directory, lib_name(product, release))
        lib = Library(product, release, root, rows)
        lib.write(path)
        texts = extract_texts(text_dir(self.directory, product, release), lib)
        return path, lib, texts

    def search(self, words='', phrase='', regex='', prod='', rel='', manuals=''):
        """The pages of the libraries prod and rel select (and of the
        manuals that the keys in manuals select, as select does) that hold
        every word of words, the words of phrase in sequence, and a line
        regex (a Perl-compatible regular expression, PCRE2, in UTF-8)
        matches, ignoring case: [product, release, row, page, line] each,
        in library, file and page order."""
        w = [t for t in tokens(words.encode('utf-8', 'surrogateescape')).split(b' ') if t]
        ph = tokens(phrase.encode('utf-8', 'surrogateescape'))
        keys = manuals.split(' ')
        chosen = {(h[0], h[1], h[3][0]) for k in keys if k for h in self.select(k, prod, rel)}
        if manuals.strip(' ') and not chosen:
            raise PdfxrefError(f"no manual matches MANUALS='{manuals}'")
        look = [t for t in w + ph.split(b' ')[:1] if t]   # each must be in the text
        pat = None
        if regex:
            try:
                pat = Pattern(regex, 'iu')
            except PCRE2Error as e:       # a bad pattern, or no PCRE2 library
                msg, head = str(e), f"cannot compile pattern '{regex}': "
                if msg.startswith(head):
                    msg = f"cannot compile REGEX='{regex}': " + msg[len(head):]
                raise PdfxrefError(msg) from None
        hits = []
        for lib in self.libraries(prod, rel):
            tdir = text_dir(self.directory, lib.product, lib.release)
            if not os.path.isdir(tdir):
                raise PdfxrefError(f'no texts for {lib.product} {lib.release} in '
                                   f'{self.directory}; BUILD it again')
            cands = {text_name(r[0]) for r in lib.rows if r[4] == 'yes' and
                     (not chosen or (lib.product, lib.release, r[0]) in chosen)}
            cands &= set(os.listdir(tdir))
            for r in lib.rows:
                n = text_name(r[0])
                if n not in cands:
                    continue
                with open(os.path.join(tdir, n), 'rb') as f:
                    data = f.read()
                low = data.lower()
                if any(t not in low for t in look):
                    continue
                rx = None
                if pat is not None:
                    try:
                        rx = {line: pos for line, pos, _ in pat.lines(data)}
                    except PCRE2Error as e:
                        why = str(e)[len(f"pattern '{regex}': "):]
                        raise PdfxrefError(f"REGEX='{regex}' in {n}: {why}") from None
                    if not rx:
                        continue
                for p, line in search_text(data, w, ph, rx):
                    hits.append([lib.product, lib.release, r, p, line])
        return hits

    def libraries(self, prod='', rel=''):
        """The libraries that prod and rel select (ignoring case), sorted."""
        libs = []
        for p in sorted(glob.glob(os.path.join(self.directory, '*.tsv')),
                        key=str.lower):
            lib = Library.read(p)
            if prod and lib.product.lower() != prod.lower():
                continue
            if rel and lib.release.lower() != rel.lower():
                continue
            libs.append(lib)
        return sorted(libs, key=lambda l: (l.product.lower(), l.release.lower()))

    def query(self, terms, prod='', rel=''):
        """Hits in which every term occurs in file, form or title, by title."""
        terms = [t.lower() for t in terms]
        hits = hits_of(self.libraries(prod, rel),
                       lambda r: all(t in '\t'.join(r[:3]).lower() for t in terms))
        return sorted(hits, key=lambda h: (h[3][2].lower(), h[0].lower(),
                                           h[1].lower(), h[3][0].lower()))

    def select(self, key, prod='', rel=''):
        """The present manuals key names; a bare form code: newest only."""
        k = key.lower()

        def test(r):
            f, n = r[1].lower(), r[0].lower()
            if is_pattern(key):
                return r[4] == 'yes' and matches(key, r)
            return r[4] == 'yes' and (f == k or f.startswith(k + '-') or
                                      n == k or n.rpartition('/')[2] == k)
        hits = hits_of(self.libraries(prod, rel), test)
        if hits and BASE_FORM.match(key):
            top = max(edition(h[3][1]) for h in hits)
            hits = [h for h in hits if edition(h[3][1]) == top]
        return sorted(hits, key=lambda h: (h[0].lower(), h[1].lower(),
                                           h[3][0].lower()))

    def bases(self, pattern, prod='', rel=''):
        """The base form codes of the present manuals pattern matches, in
        order."""
        return sorted({r[1].rpartition('-')[0]
                       for h in hits_of(self.libraries(prod, rel),
                                        lambda r: r[4] == 'yes' and edition(r[1]) >= 0
                                        and matches(pattern, r))
                       for r in [h[3]]})

    def editions(self, key, prod='', rel=''):
        """One present manual for each edition of the base form code key,
        newest first."""
        k = key.lower() + '-'
        hits = hits_of(self.libraries(prod, rel),
                       lambda r: r[4] == 'yes' and r[1].lower().startswith(k))
        hits.sort(key=lambda h: (99 - edition(h[3][1]), h[0].lower(),
                                 h[1].lower(), h[3][0].lower()))
        out, seen = [], set()
        for h in hits:
            if h[3][1] not in seen:
                seen.add(h[3][1])
                out.append(h)
        return out

    def changetext(self, old, new, lines=False):
        """What changed in the text from the manual of hit old to that of
        hit new: git diff's lines, by word (by line if lines); [] if
        nothing did."""
        tmp = tempfile.mkdtemp(prefix='pdfxref')
        try:
            names = []
            for d, h in (('old', old), ('new', new)):
                os.mkdir(os.path.join(tmp, d))
                names.append(d + '/' + label(h) + '.txt')
                with open(os.path.join(tmp, names[-1]), 'w', encoding='utf-8',
                          errors='surrogateescape', newline='\n') as f:
                    f.write(manual_text(full_path(h)))
            cmd = ['git', '-C', tmp, 'diff', '--no-index', '--no-color',
                   '--no-ext-diff'] + ([] if lines else ['--word-diff=plain']) + names
            try:
                r = subprocess.run(cmd, capture_output=True)
            except OSError:
                raise PdfxrefError('git is not on the PATH') from None
            if r.returncode > 1:
                raise PdfxrefError('git diff failed: ' + first_line(r.stderr))
            out = r.stdout.decode('utf-8', 'surrogateescape').split('\n')
            if out[-1] == '':
                out.pop()
            return [s.rstrip('\r') for s in out]
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def contents(self, lib, browser=''):
        """Start the browser on the table of contents of an IBM package's
        library; its path."""
        toc = sorted(p for t in TOCS for p in glob.glob(os.path.join(lib.root, t)))
        if not toc:
            raise PdfxrefError(f'no {" or ".join(TOCS)} in {lib.root}')
        launch(toc[0], browser)
        return toc[0]

    def open(self, hit, viewer=''):
        """Start the viewer on a hit's file; the file's path."""
        path = full_path(hit)
        launch(path, viewer)
        return path

    def tracked(self):
        """The tracking list: [url, local file or ''] for each entry."""
        path = os.path.join(self.directory, TRACK)
        if not os.path.exists(path):
            return []
        try:
            with open(path, encoding='utf-8', newline='') as f:
                lines = f.read().split('\n')
        except OSError:
            raise PdfxrefError('cannot open ' + path)
        return [(l.rstrip('\r').split('\t') + [''])[:2] for l in lines
                if l.strip() and not l.startswith('#')]

    def track(self, url, local=''):
        """Add url (a PDF whose file name has a form code) to the tracking
        list, with the local copy to compare with; an entry for the same
        base form code is replaced.  Returns the form code."""
        form = url_form(url)
        if not form:
            raise PdfxrefError(url + ' names no form code')
        local = os.path.abspath(local) if local else ''
        base = form.rpartition('-')[0]
        keep = [e for e in self.tracked() if url_form(e[0]).rpartition('-')[0] != base]
        os.makedirs(self.directory, exist_ok=True)
        with open(os.path.join(self.directory, TRACK), 'w', encoding='utf-8',
                  newline='\n') as f:
            f.write('# pdfxref tracking list: url TAB local copy\n')
            for u, l in sorted(keep + [[url, local]], key=lambda e: url_form(e[0])):
                f.write(u + '\t' + l + '\n')
        return form

    def check(self):
        """For each tracked manual, probe's row; and whether all are
        current, with the same size as the copy where one is given."""
        rows = [probe(u, l) for u, l in self.tracked()]
        return rows, all(r[1] == 'current' and r[4] in ('', 'same size')
                         for r in rows)

    def library(self, product, release):
        """The one library of product and release (ignoring case)."""
        libs = self.libraries(product, release)
        if not libs:
            raise PdfxrefError(f'no library {product} {release} in {self.directory}')
        return libs[0]

    def changelevel(self, p1, r1, p2, r2):
        """What changed from library (p1, r1) to (p2, r2): [mark, old
        form, new form, title] for each manual that differs, by title.
        Manuals match by base form code, else by file name; mark is +
        (only in the second), - (only in the first), > (a newer edition
        in the second) or < (an older one)."""
        old = manuals(self.library(p1, r1))
        new = manuals(self.library(p2, r2))
        out = []
        for k in old.keys() | new.keys():
            o, n = old.get(k), new.get(k)
            if o and not n:
                out.append(['-', o[1], '', o[2]])
            elif n and not o:
                out.append(['+', '', n[1], n[2]])
            elif edition(n[1]) != edition(o[1]):
                out.append(['>' if edition(n[1]) > edition(o[1]) else '<',
                            o[1], n[1], n[2]])
        return sorted(out, key=lambda d: (d[3].lower(), d[1] or d[2]))


# ------------------------------------------------------------------ CHECK

TRACK = 'track.txt'
MONTHS = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split()


def url_form(url):
    """The form code in the file name at the end of url, or ''."""
    m = FORM.search(url.rpartition('/')[2])
    return m.group(1) if m else ''


def head(url):
    """IBM's answer to a request for url's headers, by curl (Python's
    own client is refused): [status, size, date (yyyy-mm-dd)]; status 0
    if there is no answer.  Redirects are followed."""
    try:
        r = subprocess.run(['curl', '-sIL', '--max-time', '30', url],
                           capture_output=True)
    except FileNotFoundError:
        raise PdfxrefError('curl is not on the PATH') from None
    status, size, date = 0, '', ''
    for line in r.stdout.decode('latin-1').splitlines():
        k, _, v = line.partition(':')
        if line.startswith('HTTP/'):
            status, size, date = int(line.split()[1]), '', ''
        elif k.lower() == 'content-length':
            size = v.strip()
        elif k.lower() == 'last-modified':
            d = v.split()
            if len(d) >= 4 and d[2] in MONTHS:
                date = f'{d[3]}-{MONTHS.index(d[2]) + 1:02d}-{int(d[1]):02d}'
    if status != 200:
        size, date = '', ''
    return [status, size, date]


def probe(url, local):
    """[form, state, IBM size, IBM date, local] for a tracked manual.
    state is 'current', 'newer: form' (the next edition or the one after
    is there), or 'HTTP n' or 'no answer' for url itself; local is ''
    (no copy given), 'same size', 'size differs (n)' or 'missing'."""
    form = url_form(url)
    status, size, date = head(url)
    base, _, ed = form.rpartition('-')
    state = 'current' if status == 200 else (f'HTTP {status}' if status else 'no answer')
    for e in (int(ed) + 1, int(ed) + 2):
        nf = f'{base}-{e:0{len(ed)}d}'
        if head(url.replace(form, nf))[0] == 200:
            state = 'newer: ' + nf
    there = ''
    if local:
        if not os.path.isfile(local):
            there = 'missing'
        elif size and os.path.getsize(local) == int(size):
            there = 'same size'
        else:
            there = f'size differs ({os.path.getsize(local)})'
    return [form, state, size, date, there]


# ------------------------------------------------------------------ CHANGELEVEL

def manuals(lib):
    """A library's rows by manual: the base form code (the form code
    without its edition), else 'file:' and the file's name in lower
    case; where a library has a manual twice, the newest edition."""
    out = {}
    for r in lib.rows:
        k = (r[1].rpartition('-')[0] if edition(r[1]) >= 0
             else 'file:' + r[0].rpartition('/')[2].lower())
        if k not in out or edition(r[1]) > edition(out[k][1]):
            out[k] = r
    return out


def show_changelevel(rows):
    """mark, old form, new form and title in columns."""
    w = [max(len(r[i]) for r in rows) for i in (1, 2)]
    return [(r[0] + '  ' + r[1].ljust(w[0]) + '  ' + r[2].ljust(w[1]) + '  ' + r[3])
            .rstrip(' ') for r in rows]


# ------------------------------------------------------------------ SEARCH

def text_dir(directory, product, release):
    """The directory of a library's texts: product_release.text."""
    return os.path.join(directory, lib_name(product, release)[:-4] + '.text')


def text_name(rel):
    """The file holding the text of the PDF at rel (/ as __)."""
    return rel.replace('/', '__') + '.txt'


# The ligatures of Unicode's Alphabetic Presentation Forms (U+FB00-FB06)
# in UTF-8, and their letters: pdftotext keeps them; searches want letters.
LIGATURES = ((b'\xef\xac\x80', b'ff'), (b'\xef\xac\x81', b'fi'), (b'\xef\xac\x82', b'fl'),
             (b'\xef\xac\x83', b'ffi'), (b'\xef\xac\x84', b'ffl'), (b'\xef\xac\x85', b'st'),
             (b'\xef\xac\x86', b'st'))


def extract_texts(tdir, lib):
    """Bring the texts of a library's present PDFs up to date (pdftotext,
    UTF-8, Unix line ends; a form feed begins each page after the first;
    ligatures spelled out, LIGATURES): (extracted, current, failed).  A text is current if it is not older than its PDF;
    texts of PDFs no longer in the library are removed."""
    os.makedirs(tdir, exist_ok=True)
    want = {text_name(r[0]): r for r in lib.rows if r[4] == 'yes'}
    for n in sorted(os.listdir(tdir)):
        if n not in want:
            os.remove(os.path.join(tdir, n))
    made = kept = failed = 0
    for n in sorted(want):
        pdf = os.path.join(lib.root, *want[n][0].split('/'))
        txt = os.path.join(tdir, n)
        if os.path.exists(txt) and int(os.path.getmtime(txt)) >= int(os.path.getmtime(pdf)):
            kept += 1
            continue
        try:
            r = subprocess.run(['pdftotext', '-enc', 'UTF-8', '-eol', 'unix', pdf, txt],
                               capture_output=True)
        except OSError:
            raise PdfxrefError('pdftotext is not on the PATH') from None
        if r.returncode == 0:
            made += 1
            with open(txt, 'rb') as f:
                data = f.read()
            new = data
            for lig, letters in LIGATURES:
                new = new.replace(lig, letters)
            if new != data:
                with open(txt, 'wb') as f:
                    f.write(new)
        else:
            failed += 1
            if os.path.exists(txt):
                os.remove(txt)
    return made, kept, failed


WORDCHARS = bytes(range(48, 58)) + bytes(range(65, 91)) + bytes(range(97, 123)) + bytes(range(128, 256))
NONWORD = bytes(c for c in range(256) if c not in WORDCHARS)
TO_BLANK = bytes.maketrans(NONWORD, b' ' * len(NONWORD))


def tokens(b):
    """The words of b (bytes): runs of letters, digits and non-ASCII
    bytes, A-Z in lower case, joined by single blanks."""
    return b' '.join(w for w in b.lower().translate(TO_BLANK).split(b' ') if w)


def search_text(data, words, phrase, regex_hits):
    """The pages of one text (bytes) that qualify: [page, excerpt] each.
    words: tokens each on the page; phrase: tokens in sequence on the
    page; regex_hits: None, or {line number: position} of the first
    match of REGEX in each line it matches (Pattern.lines), then the page
    must hold one of those lines.  The excerpt is of the first such line,
    else of the first line with a word (or the phrase's first word),
    around it (excerpt)."""
    lines = data.split(b'\n')
    pages, page = {}, 1                 # page number: [(line number, text)]
    for i, s in enumerate(lines, 1):
        page += s.count(b'\f')          # a form feed begins each new page
        if regex_hits is not None and i in regex_hits:   # the position, form
            pos = regex_hits[i]                          # feeds not counted
            regex_hits[i] = pos - s[:pos].count(b'\f')
        pages.setdefault(page, []).append((i, s.replace(b'\f', b'')))
    out = []
    for p in sorted(pages):
        ls = pages[p]
        shown = None
        if regex_hits is not None:
            hit = [(s, regex_hits[i]) for i, s in ls if i in regex_hits]
            if not hit:
                continue
            shown = hit[0]
        if words or phrase:
            t = b' ' + tokens(b'\n'.join(s for i, s in ls)) + b' '
            if any(b' ' + w + b' ' not in t for w in words):
                continue
            if phrase and b' ' + phrase + b' ' not in t:
                continue
            if shown is None:
                look = words or phrase.split(b' ')[:1]
                for i, s in ls:
                    st = b' ' + s.lower().translate(TO_BLANK) + b' '   # as s, byte for byte
                    at = [st.find(b' ' + w + b' ') for w in look]
                    at = [a for a in at if a >= 0]
                    if at:
                        shown = (s, min(at))
                        break
        out.append([p, excerpt(*shown) if shown else b''])
    return out


def excerpt(s, pos, width=100, before=30):
    """At most width bytes of the line s (bytes) around pos, starting
    before bytes ahead of it, not splitting a UTF-8 character, blanks at
    the ends removed; ... where it is cut."""
    s0 = s
    s = s.strip(b' \t\r')
    pos = max(0, pos - (len(s0) - len(s0.lstrip(b' \t\r'))))
    if len(s) <= width:
        return s
    a = max(0, pos - before)
    while a > 0 and 0x80 <= s[a] < 0xC0:
        a -= 1
    b = min(len(s), a + width)
    while b < len(s) and 0x80 <= s[b] < 0xC0:
        b -= 1
    return (b'...' if a > 0 else b'') + s[a:b] + (b'...' if b < len(s) else b'')


# ------------------------------------------------------------------ CHANGETEXT

def is_pattern(key):
    """Whether key has a wildcard: * (any characters) or ? (one)."""
    return '*' in key or '?' in key


def matches(pattern, row):
    """Whether pattern matches, ignoring case, the row's form code, file
    name (without its directory) or title."""
    rx = ''.join('.*' if c == '*' else '.' if c == '?' else re.escape(c)
                 for c in pattern.lower())
    return any(re.fullmatch(rx, s.lower(), re.S)
               for s in (row[1], row[0].rpartition('/')[2], row[2]))


def label(hit):
    """A hit's form code, else its file's name without .pdf."""
    name = hit[3][0].rpartition('/')[2]
    return hit[3][1] or (name[:-4] if name.lower().endswith('.pdf') else name)


def first_line(err):
    """The first non-blank line of a command's stderr (bytes)."""
    for s in err.decode('utf-8', 'replace').split('\n'):
        if s.strip():
            return s.strip()
    return 'no message'


def manual_text(path):
    """The text of a PDF (pdftotext), without its running heads and feet:
    of the first two and last two non-blank lines of each page, those
    that are a page number (digits, or i v x l c d m) and those that,
    digits aside, are among those lines on three pages or more.  Runs of
    blank lines become one; none at the start or end."""
    try:
        r = subprocess.run(['pdftotext', '-enc', 'UTF-8', path, '-'],
                           capture_output=True)
    except OSError:
        raise PdfxrefError('pdftotext is not on the PATH') from None
    if r.returncode != 0:
        raise PdfxrefError(f'pdftotext cannot read {path}: ' + first_line(r.stderr))
    text = r.stdout.decode('utf-8', 'surrogateescape')
    pages = []
    for p in text.split('\f'):
        ls = p.split('\n')
        if ls[-1] == '':                # as ooRexx's makeArray: no empty
            ls.pop()                    # last item
        pages.append([s.strip(' \t\r') for s in ls])
    norm = lambda s: re.sub('[0-9]', '#', s)
    count, ends = {}, []
    for p in pages:
        nb = [i for i, s in enumerate(p) if s]
        e = set(nb[:2] + nb[-2:])
        ends.append(e)
        for k in {norm(p[i]) for i in e}:
            count[k] = count.get(k, 0) + 1
    out = []
    for p, e in zip(pages, ends):
        for i, s in enumerate(p):
            if i in e and (count[norm(s)] >= 3 or
                           re.fullmatch('[0-9]+|[ivxlcdm]+', s)):
                continue
            if s or (out and out[-1]):
                out.append(s)
    while out and not out[-1]:
        out.pop()
    return '\n'.join(out) + '\n' if out else ''


def show_checks(rows):
    """form, state, IBM size (right-aligned), IBM date and local in
    columns."""
    w = [max(len(r[i]) for r in rows) for i in range(4)]
    return [('  '.join(r[i].rjust(w[i]) if i == 2 else r[i].ljust(w[i])
                       for i in range(4)) + '  ' + r[4]).rstrip(' ') for r in rows]


def hits_of(libs, test):
    """[product, release, root, row] for each row that test accepts."""
    return [[l.product, l.release, l.root, r]
            for l in libs for r in l.rows if test(r)]


def wanted(words, opt):
    """What a QUERY or OPEN asked for, for messages: its words, and
    PROD= and REL= if given."""
    return ' '.join(list(words) + [f'{k}={opt[k]}' for k in ('PROD', 'REL')
                                   if opt.get(k)])


def show(hits):
    """product, release, form, updated, file and title in columns."""
    cols = [[h[0], h[1], h[3][1], h[3][6], h[3][0]] for h in hits]
    w = [max(len(c[i]) for c in cols) for i in range(5)]
    return [('  '.join(c[i].ljust(w[i]) for i in range(5)) + '  ' + h[3][2])
            .rstrip(' ') for c, h in zip(cols, hits)]


def show_search(hits):
    """product, release, form (else file name), page (right-aligned) and
    line in columns; lines as bytes, the line as it is in the text."""
    cols = [[h[0], h[1], label([h[0], h[1], '', h[2]]), str(h[3])] for h in hits]
    w = [max(len(c[i]) for c in cols) for i in range(4)]
    return [('  '.join(c[i].rjust(w[i]) if i == 3 else c[i].ljust(w[i])
                       for i in range(4)).encode('utf-8') + b'  ' + h[4]).rstrip(b' ')
            for c, h in zip(cols, hits)]


def show_libraries(libs):
    """product, release, rows and root in columns."""
    cols = [[l.product, l.release, str(len(l.rows))] for l in libs]
    w = [max(len(c[i]) for c in cols) for i in range(3)]
    return [c[0].ljust(w[0]) + '  ' + c[1].ljust(w[1]) + '  ' +
            c[2].rjust(w[2]) + '  ' + l.root for c, l in zip(cols, libs)]


def edition(form):
    """The edition number of a form code (-1 if it has none)."""
    m = re.match(r'^[A-Z]{1,2}\d{2,3}-\d{4}-(\d{1,2})$', form)
    return int(m.group(1)) if m else -1


def full_path(hit):
    return os.path.join(hit[2], *hit[3][0].split('/'))


def launch(path, viewer):
    """Start the viewer on path without waiting for it."""
    q = '"' + path + '"'
    if viewer:
        cmd = viewer.replace('%f', q) if '%f' in viewer else viewer + ' ' + q
        if os.name == 'nt':
            cmd = 'start "" ' + cmd
        subprocess.Popen(cmd, shell=True)
    elif os.name == 'nt':
        os.startfile(path)
    elif sys.platform == 'darwin':
        subprocess.Popen(['open', path])
    else:
        subprocess.Popen(['xdg-open', path])


# ------------------------------------------------------------------ main
# The command line: a wrapper for the class and routines above.  (Python
# runs main only under __main__, so importing this module runs nothing.)

USAGE = ('usage: python pdfxref.py BUILD TOC|FOLDER product release dir [CAT=catdir]\n'
         '       python pdfxref.py LIST [CAT=catdir]\n'
         '       python pdfxref.py QUERY [CAT=catdir] [PROD=p] [REL=r] term ...\n'
         '       python pdfxref.py OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key\n'
         '       python pdfxref.py TRACK [CAT=catdir] url [localfile]\n'
         '       python pdfxref.py CHECK [CAT=catdir]\n'
         '       python pdfxref.py CHANGELEVEL [CAT=catdir] product release1 release2\n'
         '       python pdfxref.py CHANGELEVEL [CAT=catdir] product1 release1 product2 release2\n'
         "       python pdfxref.py SEARCH [CAT=catdir] [PROD=p] [REL=r] [MANUALS='key ...'] [WORDS='w ...'] [PHRASE='w ...'] [REGEX=pcre]\n"
         '       python pdfxref.py CONTENTS [CAT=catdir] [PROD=p] [REL=r] [BROWSER=cmd]\n'
         '       python pdfxref.py CHANGETEXT [CAT=catdir] [PROD=p] [REL=r] [LINES=YES] key [key2]')


def asked(opt):
    """What a SEARCH asked for, for messages: WORDS=, PHRASE= and REGEX=
    (quoted), PROD= and REL=, as given."""
    return ' '.join([f"{k}='{opt[k]}'" for k in ('WORDS', 'PHRASE', 'REGEX', 'MANUALS') if opt[k]] +
                    [f'{k}={opt[k]}' for k in ('PROD', 'REL') if opt[k]])


def the_one(cat, key, opt):
    """The one present manual key selects; if more do, lists them and
    raises."""
    hits = cat.select(key, prod=opt['PROD'], rel=opt['REL'])
    if not hits:
        raise PdfxrefError('no manual matches ' + wanted([key], opt))
    if len(hits) > 1:
        print('\n'.join(show(hits)))
        raise PdfxrefError(f'{len(hits)} manuals match {wanted([key], opt)}; '
                           'narrow with PROD=, REL= or a full form code')
    return hits[0]


def text_pairs(cat, key, opt):
    """For CHANGETEXT with one key (a form code without its edition, or a
    pattern): [older, newer] for the two newest editions of each manual it
    names.  For a pattern, a manual with one edition is reported and
    skipped."""
    if is_pattern(key):
        bases = cat.bases(key, prod=opt['PROD'], rel=opt['REL'])
    elif BASE_FORM.match(key):
        bases = [key.upper()]
    else:
        raise PdfxrefError(f'{key} is not a form code without its edition '
                           'or a pattern; to compare two manuals, name both')
    pairs = []
    for b in bases:
        e = cat.editions(b, prod=opt['PROD'], rel=opt['REL'])
        if len(e) >= 2:
            pairs.append([e[1], e[0]])
        elif not is_pattern(key):
            if not e:
                raise PdfxrefError('no manual matches ' + wanted([key], opt))
            raise PdfxrefError(f'only one edition of {b} is present: {e[0][3][1]}')
        else:
            print(f'only one edition of {b} is present: {e[0][3][1]}')
    if not pairs:
        raise PdfxrefError('no manual with two editions matches ' + wanted([key], opt))
    return pairs


def main(argv):
    opt = {'CAT': os.environ.get('PDFXREF', ''), 'PROD': '', 'REL': '', 'LINES': '',
           'WORDS': '', 'PHRASE': '', 'REGEX': '', 'MANUALS': '',
           'VIEWER': os.environ.get('PDFXREF_VIEWER', ''),
           'BROWSER': os.environ.get('PDFXREF_BROWSER', '')}
    words = split_options(argv[2:], opt)
    cmd = argv[1].upper() if len(argv) > 1 else ''
    try:
        if cmd == 'BUILD' and len(words) == 4:
            path, lib, texts = Catalog(opt['CAT']).build(*words)
            print('%s: %d rows; %d listed but missing; %d present but not in TOC'
                  % ((path,) + lib.counts()))
            print('texts: %d extracted, %d current, %d failed' % texts)
            return 0
        if cmd == 'SEARCH' and not words and (opt['WORDS'] or opt['PHRASE'] or opt['REGEX']):
            hits = Catalog(opt['CAT']).search(opt['WORDS'], opt['PHRASE'], opt['REGEX'],
                                              opt['PROD'], opt['REL'], opt['MANUALS'])
            if not hits:
                raise PdfxrefError('no page matches ' + asked(opt))
            sys.stdout.flush()
            for line in show_search(hits):
                sys.stdout.buffer.write(line + os.linesep.encode())  # as print
            return 0
        if cmd == 'LIST' and not words:
            cat = Catalog(opt['CAT'])
            libs = cat.libraries()
            if not libs:
                raise PdfxrefError('no libraries in ' + cat.directory)
            print('\n'.join(show_libraries(libs)))
            return 0
        if cmd == 'QUERY' and words:
            hits = Catalog(opt['CAT']).query(words, prod=opt['PROD'],
                                             rel=opt['REL'])
            if not hits:
                raise PdfxrefError('no manual matches ' + wanted(words, opt))
            print('\n'.join(show(hits)))
            return 0
        if cmd == 'OPEN' and len(words) == 1:
            cat = Catalog(opt['CAT'])
            print(cat.open(the_one(cat, words[0], opt), viewer=opt['VIEWER']))
            return 0
        if cmd == 'CONTENTS' and not words:
            cat = Catalog(opt['CAT'])
            libs = cat.libraries(opt['PROD'], opt['REL'])
            if not libs:
                raise PdfxrefError('no library matches ' + wanted([], opt)
                                   if opt['PROD'] or opt['REL']
                                   else 'no libraries in ' + cat.directory)
            if len(libs) > 1:
                print('\n'.join(show_libraries(libs)))
                what = wanted([], opt)
                raise PdfxrefError((f'{len(libs)} libraries match {what}' if what else
                                    f'{len(libs)} libraries are in {cat.directory}')
                                   + '; narrow with PROD= or REL=')
            print(cat.contents(libs[0], browser=opt['BROWSER']))
            return 0
        if cmd == 'CHANGETEXT' and len(words) in (1, 2):
            sys.stdout.reconfigure(encoding='utf-8', errors='surrogateescape')
            cat = Catalog(opt['CAT'])
            if len(words) == 2:
                pairs = [[the_one(cat, w, opt) for w in words]]
            else:
                pairs = text_pairs(cat, words[0], opt)
            for old, new in pairs:
                out = cat.changetext(old, new, lines=opt['LINES'].upper() == 'YES')
                print('\n'.join(out) if out else
                      f'no changes from {label(old)} to {label(new)}')
            return 0
        if cmd == 'CHANGELEVEL' and len(words) in (3, 4):
            if len(words) == 3:
                words = [words[0], words[1], words[0], words[2]]
            rows = Catalog(opt['CAT']).changelevel(*words)
            print('\n'.join(show_changelevel(rows)) if rows else 'no changes')
            return 0
        if cmd == 'TRACK' and 1 <= len(words) <= 2:
            print('tracking ' + Catalog(opt['CAT']).track(*words))
            return 0
        if cmd == 'CHECK' and not words:
            cat = Catalog(opt['CAT'])
            if not cat.tracked():
                raise PdfxrefError('nothing is tracked in ' + cat.directory)
            rows, ok = cat.check()
            print('\n'.join(show_checks(rows)))
            return 0 if ok else 1
    except PdfxrefError as e:
        sys.stdout.flush()              # what was listed comes first
        print('pdfxref: ' + str(e), file=sys.stderr)
        return 1
    print(USAGE, file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
