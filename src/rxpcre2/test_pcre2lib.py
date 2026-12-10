"""test_pcre2lib.py -- tests of pcre2lib.py, the same cases as
test-pcre2.rex (positions 0-based here).  Says each failure and ends with
a count; exit 1 if any failed.

Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from pcre2lib import Pattern, PCRE2Error, version  # noqa: E402

fails = 0


def check(what, got, want):
    global fails
    if got != want:
        print(f'FAIL {what}: got {got!r}, want {want!r}')
        fails += 1


def expect(pattern, flags, text):
    try:
        Pattern(pattern, flags)
        got = ''
    except PCRE2Error as e:
        got = str(e)
    check('error ' + text, got, text)


def expect_group(text):
    try:
        Pattern('(a)').match(b'a').group(int(g) if (g := text.split()[-1]).isdigit() else g)
        got = ''
    except PCRE2Error as e:
        got = str(e)
    check('error ' + text, got, text)


print('PCRE2', version())

p = Pattern(r'(?<=CMS )Pipelines\b', 'i')
m = p.match(b'What Is CMS pipelines?')
check('lookbehind', (m.start, m.end - m.start, m.text), (12, 9, b'pipelines'))
check('no match', p.match(b'CMS Pipelinesx'), None)

p = Pattern(r'(?<form>[A-Z]{2}\d{2})-(\d{4})(-(\d+))?')
m = p.match(b'see SC24-6252 and GC20-0001-03')
check('groups', (m.text, m.groups, m.group('form'), m.group(2), m.group(4), m.span(3)),
      (b'SC24-6252', 4, b'SC24', b'6252', None, (-1, -1)))
check('start', p.match(b'see SC24-6252 and GC20-0001-03', 5).text, b'GC20-0001-03')
check('names', p.names, {'form': 1})
check('matches', [m.text for m in p.matches(b'SC24-6252 GC20-0001-03 x')],
      [b'SC24-6252', b'GC20-0001-03'])

check('empty matches', [(m.start, m.end - m.start) for m in Pattern('x*').matches(b'axb')],
      [(0, 0), (1, 1), (2, 0), (3, 0)])
check('empty matches, UTF-8', [m.start for m in Pattern('', 'u').matches(b'a\xc3\xa9b')],
      [0, 1, 3, 4])

check('caseless UTF-8', Pattern(b'CAF\xc3\x89', 'iu').match(b'un caf\xc3\xa9').start, 3)
check('invalid UTF-8', Pattern('b', 'u').match(b'a\xffb').start, 2)

check('lines', Pattern(r'DMS\d{4}E', 'i').lines(b'x\nmsg DMS1292E and dms1137e\n\nDMS0001E'),
      [(2, 4, b'DMS1292E'), (4, 0, b'DMS0001E')])
check('lines, final line feed', len(Pattern('^$').lines(b'a\n\n')), 1)

expect('a(', '', "cannot compile pattern 'a(': at offset 2: missing closing parenthesis")
expect('a', 'iq', "cannot compile pattern 'a': flag 'q' is not one of i m s x n u")
expect_group("pattern '(a)' has no group 2")
expect_group("pattern '(a)' has no group zz")

print(fails, 'failed')
sys.exit(fails > 0)
