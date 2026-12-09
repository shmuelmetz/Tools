"""toolutil.py -- routines shared by the tools: NAME=value options on the
command line, and the HTML entities the tools decode.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: toolutil.cls (ooRexx), which also has the routines
that Python's own library already provides (whole-file I/O, directories,
binary fields, UTF-8, sorting).

Import it with the program's own directory on sys.path:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import toolutil
(python -I does not put the script's directory on sys.path.)
"""
import re

ENTITIES = {'nbsp': ' ', 'quot': '"', 'amp': '&', 'lt': '<', 'gt': '>',
            'apos': "'"}


def split_options(args, opt):
    """Arguments NAME=value whose NAME (any case) is a key of opt set
    opt[NAME]; the other arguments are returned, in order."""
    words = []
    for a in args:
        name, eq, val = a.partition('=')
        if eq and name.upper() in opt:
            opt[name.upper()] = val
        else:
            words.append(a)
    return words


def unescape(s):
    """The HTML entities in ENTITIES and &#nnn; below 128; others stay."""
    def one(m):
        name = m.group(1)
        if name.startswith('#'):
            if name[1:].isdigit() and int(name[1:]) < 128:
                return chr(int(name[1:]))
            return m.group(0)
        return ENTITIES.get(name, m.group(0))
    return re.sub(r'&(#?[A-Za-z0-9]+);', one, s)
