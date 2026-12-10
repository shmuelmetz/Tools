"""pcre2lib -- Perl-compatible regular expressions for Python, by the PCRE2
library (https://www.pcre.org/), called directly through ctypes.

The counterpart of pcre2.cls (ooRexx): the same flags, the same matching,
and the same messages; positions here are 0-based, as is usual in Python.
Patterns and subjects are bytes (a str is encoded as UTF-8); with flag u
they are UTF-8.

    p = Pattern(pattern, flags='')
        flags: any of i (ignore case), m (^ and $ at line ends), s (. also
        matches a line feed), x (blanks and # comments in the pattern are
        ignored), n (plain parentheses do not capture), u (UTF-8; invalid
        UTF-8 in a subject never matches but is no error)
    p.match(subject, start=0)   the first match at or after start: a
                                Match, else None
    p.matches(subject)          every match, not overlapping: a list of Match
    p.lines(text)               the lines of text the pattern matches, each
                                matched alone (lines end at a line feed):
                                [(line number, position in the line, matched
                                bytes)], the first match in each line
    p.names                     named groups: {name: number}
    version()                   the PCRE2 library's version

    m.start, m.end, m.text      the match (m.text is bytes)
    m.group(g), m.span(g)       group g (0 is the match; a number or a
                                name): its bytes, or None if it did not
                                take part; span (start, end), or (-1, -1)
    m.groups                    the number of groups, the match not counted

The library: PCRE2_LIBRARY (its path), else libpcre2-8 found as the system
finds libraries (on Windows, libpcre2-8-0.dll on the PATH).

Exceptions (PCRE2Error, with the text):
    PCRE2 library not found: set PCRE2_LIBRARY to the path of libpcre2-8
    PCRE2_LIBRARY=path cannot be loaded: the system's message
    cannot compile pattern 'p': flag 'c' is not one of i m s x n u
    cannot compile pattern 'p': at offset n: PCRE2's message
    pattern 'p': matching failed: PCRE2's message   (a match or resource
                                                    limit, e.g.)
    pattern 'p': matching failed on line n: PCRE2's message      (lines)
    pattern 'p' has no group g                      (group, span)

Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).
"""

import ctypes
import ctypes.util
import os
import sys

__all__ = ['PCRE2Error', 'Pattern', 'Match', 'version']


class PCRE2Error(Exception):
    """A failure of this module; the text says what and where."""


# pcre2.h (8-bit library)
CASELESS, DOTALL, EXTENDED, MULTILINE = 0x00000008, 0x00000020, 0x00000080, 0x00000400
NO_AUTO_CAPTURE, UTF, MATCH_INVALID_UTF = 0x00002000, 0x00080000, 0x04000000
JIT_COMPLETE = 0x00000001
ERROR_NOMATCH = -1
INFO_NAMECOUNT, INFO_NAMEENTRYSIZE, INFO_NAMETABLE = 17, 18, 19
CONFIG_VERSION = 11
UNSET = ctypes.c_size_t(-1).value

FLAGS = {'i': CASELESS, 'm': MULTILINE, 's': DOTALL, 'x': EXTENDED,
         'n': NO_AUTO_CAPTURE, 'u': UTF | MATCH_INVALID_UTF}

_lib = None


def _library():
    """The PCRE2 library, loaded once, its functions declared."""
    global _lib
    if _lib is not None:
        return _lib
    path = os.environ.get('PCRE2_LIBRARY', '')
    if path:
        try:
            lib = ctypes.CDLL(path)
        except OSError as e:
            raise PCRE2Error(f'PCRE2_LIBRARY={path} cannot be loaded: {e}') from None
    else:
        lib = None
        names = ['libpcre2-8-0.dll', 'libpcre2-8.dll'] if sys.platform == 'win32' else []
        found = ctypes.util.find_library('pcre2-8')
        if found:
            names.append(found)
        for n in names:
            try:
                lib = ctypes.CDLL(n)
                break
            except OSError:
                pass
        if lib is None:
            raise PCRE2Error('PCRE2 library not found: set PCRE2_LIBRARY to the path of libpcre2-8')
    P, S, U32 = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint32
    lib.pcre2_compile_8.restype = P
    lib.pcre2_compile_8.argtypes = [ctypes.c_char_p, S, U32, ctypes.POINTER(ctypes.c_int),
                                    ctypes.POINTER(S), P]
    lib.pcre2_jit_compile_8.argtypes = [P, U32]
    lib.pcre2_code_free_8.argtypes = [P]
    lib.pcre2_match_data_create_from_pattern_8.restype = P
    lib.pcre2_match_data_create_from_pattern_8.argtypes = [P, P]
    lib.pcre2_match_data_free_8.argtypes = [P]
    lib.pcre2_match_8.argtypes = [P, P, S, S, U32, P, P]
    lib.pcre2_get_ovector_count_8.restype = U32
    lib.pcre2_get_ovector_count_8.argtypes = [P]
    lib.pcre2_get_ovector_pointer_8.restype = ctypes.POINTER(S)
    lib.pcre2_get_ovector_pointer_8.argtypes = [P]
    lib.pcre2_get_error_message_8.argtypes = [ctypes.c_int, ctypes.c_char_p, S]
    lib.pcre2_pattern_info_8.argtypes = [P, U32, P]
    lib.pcre2_config_8.argtypes = [U32, P]
    _lib = lib
    return lib


def _error_text(code):
    """PCRE2's text for an error code."""
    buf = ctypes.create_string_buffer(256)
    if _library().pcre2_get_error_message_8(code, buf, 256) < 0:
        return f'PCRE2 error {code}'
    return buf.value.decode('utf-8', 'replace')


def version():
    """The PCRE2 library's version, e.g. '10.49 2026-10-24'."""
    buf = ctypes.create_string_buffer(64)
    if _library().pcre2_config_8(CONFIG_VERSION, buf) < 0:
        return 'unknown'
    return buf.value.decode('ascii', 'replace')


def _shown(b):
    """bytes as text for a message."""
    return b.decode('utf-8', 'surrogateescape')


class Pattern:
    """A compiled pattern; see the module documentation."""

    def __init__(self, pattern, flags=''):
        lib = _library()
        if isinstance(pattern, str):
            pattern = pattern.encode('utf-8', 'surrogateescape')
        self.pattern, self.flags = pattern, flags
        self._code = None
        options = 0
        for f in flags:
            if f == ' ':
                continue
            if f.lower() not in FLAGS:
                raise PCRE2Error(f"cannot compile pattern '{_shown(pattern)}': "
                                 f"flag '{f}' is not one of i m s x n u")
            options |= FLAGS[f.lower()]
        err, off = ctypes.c_int(), ctypes.c_size_t()
        code = lib.pcre2_compile_8(pattern, len(pattern), options, ctypes.byref(err),
                                   ctypes.byref(off), None)
        if not code:
            raise PCRE2Error(f"cannot compile pattern '{_shown(pattern)}': "
                             f'at offset {off.value}: {_error_text(err.value)}')
        lib.pcre2_jit_compile_8(code, JIT_COMPLETE)   # where JIT is available
        self._code = code
        self._lib = lib
        self._names = None

    def __del__(self):
        if getattr(self, '_code', None):
            self._lib.pcre2_code_free_8(self._code)
            self._code = None

    def _failed(self, what):
        raise PCRE2Error(f"pattern '{_shown(self.pattern)}': {what}")

    @property
    def names(self):
        if self._names is None:
            count, size, table = ctypes.c_uint32(), ctypes.c_uint32(), ctypes.c_void_p()
            self._lib.pcre2_pattern_info_8(self._code, INFO_NAMECOUNT, ctypes.byref(count))
            self._lib.pcre2_pattern_info_8(self._code, INFO_NAMEENTRYSIZE, ctypes.byref(size))
            self._lib.pcre2_pattern_info_8(self._code, INFO_NAMETABLE, ctypes.byref(table))
            names = {}
            for i in range(count.value):
                e = ctypes.string_at(table.value + i * size.value, size.value)
                names[e[2:].split(b'\0', 1)[0].decode('utf-8', 'surrogateescape')] = (e[0] << 8) | e[1]
            self._names = names
        return dict(self._names)

    def match(self, subject, start=0):
        if isinstance(subject, str):
            subject = subject.encode('utf-8', 'surrogateescape')
        if start < 0 or start > len(subject):
            return None
        lib = self._lib
        md = lib.pcre2_match_data_create_from_pattern_8(self._code, None)
        try:
            rc = lib.pcre2_match_8(self._code, subject, len(subject), start, 0, md, None)
            if rc == ERROR_NOMATCH:
                return None
            if rc < 0:
                self._failed('matching failed: ' + _error_text(rc))
            n = lib.pcre2_get_ovector_count_8(md)
            ov = lib.pcre2_get_ovector_pointer_8(md)
            spans = [(-1, -1) if ov[2 * g] == UNSET else (ov[2 * g], ov[2 * g + 1])
                     for g in range(n)]
        finally:
            lib.pcre2_match_data_free_8(md)
        return Match(self, subject, spans)

    def matches(self, subject):
        if isinstance(subject, str):
            subject = subject.encode('utf-8', 'surrogateescape')
        out, start = [], 0
        utf = 'u' in self.flags.lower()
        while start <= len(subject):
            m = self.match(subject, start)
            if m is None:
                break
            out.append(m)
            if m.end > m.start:
                start = m.end
            else:                 # an empty match: go on after the character
                start = m.start + 1   # it is at (in UTF-8 mode, the whole of it)
                while utf and start < len(subject) and 0x80 <= subject[start] < 0xC0:
                    start += 1
        return out

    def lines(self, text):
        if isinstance(text, str):
            text = text.encode('utf-8', 'surrogateescape')
        lib = self._lib
        buf = ctypes.c_char_p(text)
        base = ctypes.cast(buf, ctypes.c_void_p).value
        md = lib.pcre2_match_data_create_from_pattern_8(self._code, None)
        ov = lib.pcre2_get_ovector_pointer_8(md)
        match, code = lib.pcre2_match_8, self._code
        out, at, line, n = [], 0, 0, len(text)
        try:
            while at < n:
                end = text.find(b'\n', at)
                if end < 0:
                    end = n
                line += 1
                rc = match(code, base + at, end - at, 0, 0, md, None)
                if rc >= 0:
                    out.append((line, ov[0], text[at + ov[0]:at + ov[1]]))
                elif rc != ERROR_NOMATCH:
                    self._failed(f'matching failed on line {line}: {_error_text(rc)}')
                at = end + 1
        finally:
            lib.pcre2_match_data_free_8(md)
            del buf
        return out


class Match:
    """A match; see the module documentation."""

    def __init__(self, pattern, string, spans):
        self.pattern, self.string, self._spans = pattern, string, spans

    start = property(lambda self: self._spans[0][0])
    end = property(lambda self: self._spans[0][1])
    text = property(lambda self: self.string[self._spans[0][0]:self._spans[0][1]])
    groups = property(lambda self: len(self._spans) - 1)

    def _index(self, g):
        if isinstance(g, str):
            names = self.pattern.names
            if g not in names:
                raise PCRE2Error(f"pattern '{_shown(self.pattern.pattern)}' has no group {g}")
            g = names[g]
        if not 0 <= g < len(self._spans):
            raise PCRE2Error(f"pattern '{_shown(self.pattern.pattern)}' has no group {g}")
        return g

    def span(self, g=0):
        return self._spans[self._index(g)]

    def group(self, g=0):
        a, b = self.span(g)
        return None if a < 0 else self.string[a:b]
