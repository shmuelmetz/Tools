"""zosxref.py -- cross-reference of an IBM z/OS indexed PDF package:
file name, form code (order number), title and section; and a query.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: zosxref.rex (ooRexx).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).

usage: python zosxref.py BUILD package_dir out.tsv
       python zosxref.py QUERY [FILE=xref.tsv] term ...

BUILD reads the package's 1.READ_ME_FIRST_*_TOC.htm (section, title,
order number and file name of each PDF) and checks it against the PDFs
present.  A PDF the TOC does not list gets its title from the PDF's
Title (pdfinfo) and its form code from its file name or, failing that,
from the first one in its first four pages (pdftotext); pdfinfo and
pdftotext are from Poppler and must be on the PATH.  out.tsv is UTF-8,
tab-separated, one row per file, sorted by file name, with the columns
  file  form  title  section  present  form_source
present is yes or MISSING (listed in the TOC, not in the package);
form_source is TOC, file name or front matter.

QUERY lists the rows in which every term occurs, ignoring case, in the
file name, form code or title, sorted by title: form, file and title in
columns.  A form code without its suffix (SA22-7832) finds every
edition.  FILE= defaults to the environment variable ZOSXREF.
Exit code 1 if nothing matches.
"""
import sys, re, os, glob, subprocess

# A form code: 1-2 capital letters, 2-3 digits, 4 digits, 1-2 digits, as a
# whole word (SA22-7832-14, S550-0435-07, GI13-5664-00).
FORM = re.compile(r'\b([A-Z]{1,2}\d{2,3}-\d{4}-\d{1,2})\b')
WS = re.compile(r'[ \t\r\n\f\v]+')
ENTITIES = {'nbsp': ' ', 'quot': '"', 'amp': '&', 'lt': '<', 'gt': '>',
            'apos': "'"}


def unescape(s):
    """The named entities in ENTITIES and &#nnn; below 128; others stay."""
    def one(m):
        name = m.group(1)
        if name.startswith('#'):
            if name[1:].isdigit() and int(name[1:]) < 128:
                return chr(int(name[1:]))
            return m.group(0)
        return ENTITIES.get(name, m.group(0))
    return re.sub(r'&(#?[A-Za-z0-9]+);', one, s)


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


def build(pkg):
    """The cross-reference rows for package directory pkg."""
    toc = sorted(glob.glob(os.path.join(pkg, '1.READ_ME_FIRST*TOC.htm')))
    if not toc:
        sys.exit('zosxref: no 1.READ_ME_FIRST*TOC.htm in ' + pkg)
    text = open(toc[0], 'rb').read().decode('cp1252', 'replace')
    rows = toc_rows(text)
    present = {os.path.basename(p) for p in glob.glob(os.path.join(pkg, '*.pdf'))}
    listed = {r[3] for r in rows}
    out = [[n, f, t, s, 'yes' if n in present else 'MISSING', 'TOC']
           for s, t, f, n in rows]
    for n in sorted(present - listed):
        path = os.path.join(pkg, n)
        m = FORM.search(n.replace('_', ' '))
        form = m.group(1) if m else pdf_form(path)
        src = 'file name' if m else ('front matter' if form else '')
        out.append([n, form, pdf_title(path), '(not in TOC)', 'yes', src])
    return sorted(out, key=lambda r: r[0].lower())


def write_tsv(rows, path):
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write('file\tform\ttitle\tsection\tpresent\tform_source\n')
        for r in rows:
            f.write('\t'.join(x.replace('\t', ' ') for x in r) + '\n')


def read_tsv(path):
    """Rows of a cross-reference (header skipped); exits if unreadable."""
    try:
        with open(path, encoding='utf-8', newline='') as f:
            lines = f.read().split('\n')
    except OSError:
        print('zosxref: cannot open ' + path, file=sys.stderr)
        sys.exit(1)
    return [l.split('\t') for l in lines[1:] if l]


def query(rows, terms):
    """Rows in which every term occurs in file, form or title, by title."""
    terms = [t.lower() for t in terms]
    hits = [r for r in rows
            if all(t in '\t'.join(r[:3]).lower() for t in terms)]
    return sorted(hits, key=lambda r: (r[2].lower(), r[0].lower()))


def show(hits):
    """form, file and title in columns."""
    wf = max(len(r[1]) for r in hits)
    wn = max(len(r[0]) for r in hits)
    return [(r[1].ljust(wf) + '  ' + r[0].ljust(wn) + '  ' + r[2]).rstrip(' ')
            for r in hits]


def usage():
    sys.exit('usage: python zosxref.py BUILD package_dir out.tsv\n'
             '       python zosxref.py QUERY [FILE=xref.tsv] term ...')


def main(argv):
    if len(argv) < 2:
        usage()
    cmd = argv[1].upper()
    if cmd == 'BUILD' and len(argv) == 4:
        rows = build(argv[2])
        write_tsv(rows, argv[3])
        miss = sum(r[4] == 'MISSING' for r in rows)
        extra = sum(r[3] == '(not in TOC)' for r in rows)
        print(f'{len(rows)} rows; {miss} listed but missing; '
              f'{extra} present but not in TOC')
        return 0
    if cmd == 'QUERY':
        path, terms = os.environ.get('ZOSXREF', ''), []
        for a in argv[2:]:
            if a.upper().startswith('FILE='):
                path = a[5:]
            else:
                terms.append(a)
        if not terms or not path:
            usage()
        hits = query(read_tsv(path), terms)
        if not hits:
            print('zosxref: no match', file=sys.stderr)
            return 1
        for line in show(hits):
            print(line)
        return 0
    usage()


if __name__ == '__main__':
    sys.exit(main(sys.argv))
