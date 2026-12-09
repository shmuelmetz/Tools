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
"""
import sys, re, os, glob, subprocess

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toolutil import split_options, unescape  # noqa: E402

# A form code: 1-2 capital letters, 2-3 digits, 4 digits, 1-2 digits, as a
# whole word (SA22-7832-14, S550-0435-07, GI13-5664-00).
FORM = re.compile(r'\b([A-Z]{1,2}\d{2,3}-\d{4}-\d{1,2})\b')
BASE_FORM = re.compile(r'^[A-Za-z]{1,2}\d{2,3}-\d{4}$')
WS = re.compile(r'[ \t\r\n\f\v]+')
HEADER = 'file\tform\ttitle\tsection\tpresent\tform_source'


class PdfxrefError(Exception):
    """An error for the caller to report.  The library raises it with
    one of these texts (k, root, path and the like stand for the actual
    values):

        no catalog: CAT= is not given, and PDFXREF is not set
                                                  (Catalog, when made)
        BUILD kind k is not TOC or FOLDER         (build)
        no 1.READ_ME_FIRST*TOC.htm in root        (build, kind TOC)
        cannot open path                          (a TOC page or library file)

    The command adds these, where what is the words asked for, with
    PROD= and REL= if given:

        no libraries in catdir                    (LIST)
        no manual matches what                    (QUERY, OPEN)
        k manuals match what; narrow with PROD=, REL= or a full form code
                                                  (OPEN; the manuals are
                                                  listed first)

    The command prints the text after 'pdfxref: ' and ends with return
    code 1."""


# ------------------------------------------------------------------ BUILD

def cell_text(c):
    """Text of one <td>: tags removed, entities decoded, blanks collapsed."""
    return WS.sub(' ', unescape(re.sub(r'<[^>]+>', '', c))).strip(' ')


def toc_rows(text):
    """[section, title, form, file] for each PDF the TOC lists, in order."""
    rows, section = [], ''
    for r in re.findall(r'<tr.*?</tr>', text, re.S | re.I):
        c = [cell_text(x) for x in re.findall(r'<td.*?</td>', r, re.S | re.I)]
        c = c[1:4] if len(c) >= 4 else c
        if len(c) < 3:
            continue
        title, form, fname = c
        if form == 'Order number':          # a section's heading row
            section = title
        elif fname.lower().endswith('.pdf'):
            rows.append([section, title, form, fname])
    return rows


def run(cmd):
    """stdout of a command as lines ([] if it cannot be run)."""
    try:
        out = subprocess.run(cmd, capture_output=True, text=True,
                             encoding='utf-8', errors='replace').stdout
    except OSError:
        return []
    return out.split('\n')


def pdf_title(path):
    for line in run(['pdfinfo', path]):
        if line.startswith('Title:'):
            return line[6:].strip(' \t\r')
    return ''


def pdf_form(path):
    """The first form code in the first four pages, or ''."""
    for line in run(['pdftotext', '-l', '4', path, '-']):
        m = FORM.search(line)
        if m:
            return m.group(1)
    return ''


def loose_row(root, rel, section):
    """The row of a PDF that no TOC describes."""
    path = os.path.join(root, *rel.split('/'))
    m = FORM.search(rel.split('/')[-1].replace('_', ' '))
    form = m.group(1) if m else pdf_form(path)
    src = 'file name' if m else ('front matter' if form else '')
    return [rel, form, pdf_title(path), section, 'yes', src]


def pdfs_under(root, deep):
    """Relative paths (with /) of the PDFs in root, or under it if deep."""
    pat = os.path.join(root, '**', '*.pdf') if deep else os.path.join(root, '*.pdf')
    return [os.path.relpath(p, root).replace(os.sep, '/')
            for p in glob.glob(pat, recursive=deep) if os.path.isfile(p)]


def build_toc(root):
    """Rows for an indexed PDF package."""
    toc = sorted(glob.glob(os.path.join(root, '1.READ_ME_FIRST*TOC.htm')))
    if not toc:
        raise PdfxrefError('no 1.READ_ME_FIRST*TOC.htm in ' + root)
    try:
        text = open(toc[0], 'rb').read().decode('cp1252', 'replace')
    except OSError:
        raise PdfxrefError('cannot open ' + toc[0]) from None
    rows = toc_rows(text)
    present = set(pdfs_under(root, False))
    listed = {r[3] for r in rows}
    out = [[n, f, t, s, 'yes' if n in present else 'MISSING', 'TOC']
           for s, t, f, n in rows]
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
                lib.rows.append(c)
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
        return path, lib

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
            return r[4] == 'yes' and (f == k or f.startswith(k + '-') or
                                      n == k or n.rpartition('/')[2] == k)
        hits = hits_of(self.libraries(prod, rel), test)
        if hits and BASE_FORM.match(key):
            top = max(edition(h[3][1]) for h in hits)
            hits = [h for h in hits if edition(h[3][1]) == top]
        return sorted(hits, key=lambda h: (h[0].lower(), h[1].lower(),
                                           h[3][0].lower()))

    def open(self, hit, viewer=''):
        """Start the viewer on a hit's file; the file's path."""
        path = full_path(hit)
        launch(path, viewer)
        return path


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
    """product, release, form, file and title in columns."""
    cols = [[h[0], h[1], h[3][1], h[3][0]] for h in hits]
    w = [max(len(c[i]) for c in cols) for i in range(4)]
    return [('  '.join(c[i].ljust(w[i]) for i in range(4)) + '  ' + h[3][2])
            .rstrip(' ') for c, h in zip(cols, hits)]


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
         '       python pdfxref.py OPEN [CAT=catdir] [PROD=p] [REL=r] [VIEWER=cmd] key')


def main(argv):
    opt = {'CAT': os.environ.get('PDFXREF', ''), 'PROD': '', 'REL': '',
           'VIEWER': os.environ.get('PDFXREF_VIEWER', '')}
    words = split_options(argv[2:], opt)
    cmd = argv[1].upper() if len(argv) > 1 else ''
    try:
        if cmd == 'BUILD' and len(words) == 4:
            path, lib = Catalog(opt['CAT']).build(*words)
            print('%s: %d rows; %d listed but missing; %d present but not in TOC'
                  % ((path,) + lib.counts()))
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
            hits = cat.select(words[0], prod=opt['PROD'], rel=opt['REL'])
            if not hits:
                raise PdfxrefError('no manual matches ' + wanted(words, opt))
            if len(hits) > 1:
                print('\n'.join(show(hits)))
                raise PdfxrefError(f'{len(hits)} manuals match {wanted(words, opt)}; '
                                   'narrow with PROD=, REL= or a full form code')
            print(cat.open(hits[0], viewer=opt['VIEWER']))
            return 0
    except PdfxrefError as e:
        sys.stdout.flush()              # what was listed comes first
        print('pdfxref: ' + str(e), file=sys.stderr)
        return 1
    print(USAGE, file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
