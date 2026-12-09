"""wylbur.py -- WYLBUR edit format (RECFM=U) blocks: decode them to
numbered lines, and encode numbered lines into blocks.

Written by Claude (Opus 5.5), 2026-12-09, for Seymour J. Metz (Shmuel),
from the decoder first written for fdrread.py.  Parallel version:
wylbur.cls (ooRexx).  The layout follows G. Postpischil's WDCOM and
compression routines in @SERVICE (CBT Tape File 860):

  A block: a halfword, the bytes used (the block included); its high bit
  on marks NIH format.  Then the lines, none split across blocks:

    +0  4  line number (below); in NIH format the high five bits of the
           first byte are line flags: X'08' a 2-byte length, X'10' the
           text stored raw (not compressed)
    +4  1  length of the stored text (2 bytes with the NIH X'08' flag)
    +5     the stored text: groups of a byte bbbbnnnn, then n non-blank
           bytes; the group stands for b blanks, then those n bytes

  The line number has two forms.  As a fullword (WDCOM's default) it is
  the number times 1000: 1.000 is 1000, 12.345 is 12345.  As a halfword
  pair it is the integer part (up to 9999), then the thousandths (below
  1000): 1.000 is X'00010000'.  A member's numbers are read as halfword
  pairs if every one of them has thousandths below 1000 and some has an
  integer part; else as fullwords.  The two readings agree for numbers
  below 1000 (0.001 to 0.999).

The encoder writes the old (not NIH) format, with the number form asked
for, lines up to MAXLEN (232) bytes, and blocks up to a limit, the data
set's BLKSIZE (DCBBLKSI) when adding to one.  WYLBUR's own blocks may be
shorter: in the PDSs with BLKSIZE=3665 of two FDR dumps they are at most
3156 bytes.  Encoded with a limit of 3156, the 268 WYLBUR members of
those dumps come out the same bytes they were read from.

In a PDS directory, a load module's entry has 11 to 23 halfwords of
user data with at least one TTR in it (as @SERVICE tests for link-edit
entries; load_module); WYLBUR leaves its members' user data
empty, and the tools decode any other RECFM=U member that parses.

Python 3.8 or later.  Import it as a module (import wylbur); it has no
command.  decode returns None for blocks that are not WYLBUR edit format;
encode raises WylburError (below) for a line it cannot store.
"""
import os, struct

MAXLEN = 232                   # WYLRECLN in @SERVICE: the longest line


class WylburError(Exception):
    """Raised by encode for a line it cannot store; str(e) is one of

        line n has k bytes, more than 232
        line number x is not above the one before it, y
        line number x is over 9999.999     (halfword form)
        line number x is over 99999.999    (fullword form)

    where n counts the lines from 1."""


def load_module(ud, ttrs):
    """True if a directory entry with user data ud (bytes) holding ttrs
    TTRs is a load module's: 11 to 23 halfwords, at least one TTR (the
    link-edit test of @SERVICE)."""
    return 11 <= len(ud) // 2 <= 23 and ttrs >= 1


def decode(blocks):
    """WYLBUR edit format blocks (their data, bytes) -> [(raw number,
    text bytes)], or None if a block does not parse.  numbers() turns
    the raw numbers into thousandths."""
    out = []
    for d in blocks:
        if len(d) < 2:
            return None
        used = struct.unpack('>H', d[:2])[0]
        nih = bool(used & 0x8000)
        used &= 0x7FFF
        if used > len(d) or used < 2:
            return None
        p = 2
        while p < used:
            if p + 5 > used:
                return None
            fl = d[p] if nih else 0                # NIH line flags
            num = struct.unpack('>I', bytes([d[p] & 0x07 if nih else d[p]])
                                + d[p + 1:p + 4])[0]
            if nih and fl & 0x08:
                ln = struct.unpack('>H', d[p + 4:p + 6])[0]; t = p + 6
            else:
                ln = d[p + 4]; t = p + 5
            if t + ln > used:
                return None
            txt = d[t:t + ln]
            p = t + ln
            if nih and fl & 0x10:                  # raw (uncompressed) line
                out.append((num, txt)); continue
            line = bytearray(); q = 0
            while q < len(txt):
                c = txt[q]; nb = c & 15
                line += b'\x40' * (c >> 4) + txt[q + 1:q + 1 + nb]
                q += 1 + nb
            if q != len(txt):
                return None
            out.append((num, bytes(line)))
    return out


def form(raws):
    """'H' if the raw numbers are halfword pairs, else 'F' (see above)."""
    if raws and all(r & 0xFFFF < 1000 and r >> 16 <= 9999 for r in raws) \
            and any(r >> 16 for r in raws):
        return 'H'
    return 'F'


def numbers(raws):
    """The raw numbers of a member, in thousandths."""
    if form(raws) == 'H':
        return [(r >> 16) * 1000 + (r & 0xFFFF) for r in raws]
    return list(raws)


def text(blocks, entry=None):
    """A RECFM=U member or data set (its blocks) as WYLBUR lines:
    [(thousandths, EBCDIC text)], or None if it is not WYLBUR edit
    format: a load module by its directory entry (ud, ttrs), or blocks
    that do not parse."""
    if entry is not None and load_module(*entry):
        return None
    w = decode(blocks)
    if not w:
        return None
    return list(zip(numbers([n for n, _ in w]), [t for _, t in w]))


def write(path, lines, to_text):
    """Write WYLBUR lines [(thousandths, EBCDIC text)] to path.txt (UTF-8
    through to_text, trailing blanks dropped) and their numbers to
    path.wylnum, one 'iiii.fff' a line, the platform's line ends."""
    with open(path + '.txt', 'w', encoding='utf-8', newline='') as f:
        for num, t in lines:
            f.write(to_text(t).rstrip(' ') + os.linesep)
    with open(path + '.wylnum', 'w', encoding='utf-8', newline='') as f:
        for num, t in lines:
            f.write(show(num) + os.linesep)


def show(n):
    """Thousandths -> 'iiii.fff' as WYLBUR shows a line number."""
    return f'{n // 1000}.{n % 1000:03d}'


def parse(s):
    """'iiii.fff' (or 'iiii') -> thousandths, or None."""
    i, _, f = s.strip().partition('.')
    if not i.isdigit() or not (f == '' or (f.isdigit() and len(f) <= 3)):
        return None
    return int(i) * 1000 + int(f.ljust(3, '0') or 0)


def compress(text):
    """EBCDIC line -> stored text (groups bbbbnnnn), trailing blanks dropped."""
    text = text.rstrip(b'\x40')
    out = bytearray(); p = 0
    while p < len(text):
        b = 0
        while p < len(text) and text[p] == 0x40 and b < 15:
            b += 1; p += 1
        q = p
        while q < len(text) and text[q] != 0x40 and q - p < 15:
            q += 1
        out.append(b << 4 | (q - p)); out += text[p:q]
        p = q
    return bytes(out)


def encode(lines, limit, numform='F'):
    """[(thousandths, EBCDIC text)] -> blocks (bytes) of at most limit
    bytes, numbers in form numform ('F' or 'H').  Raises WylburError."""
    blocks, cur, prev = [], bytearray(), -1
    for n, (num, text) in enumerate(lines, 1):
        k = len(text.rstrip(b'\x40'))
        if k > MAXLEN:
            raise WylburError(f'line {n} has {k} bytes, more than {MAXLEN}')
        if num <= prev:
            raise WylburError(f'line number {show(num)} is not above the one '
                              f'before it, {show(prev)}')
        if numform == 'H':
            if num > 9999999:
                raise WylburError(f'line number {show(num)} is over 9999.999')
            raw = (num // 1000) << 16 | num % 1000
        else:
            if num > 99999999:
                raise WylburError(f'line number {show(num)} is over 99999.999')
            raw = num
        prev = num
        st = compress(text)
        rec = struct.pack('>I', raw) + bytes([len(st)]) + st
        if cur and 2 + len(cur) + len(rec) > limit:
            blocks.append(struct.pack('>H', 2 + len(cur)) + bytes(cur))
            cur = bytearray()
        cur += rec
    if cur:
        blocks.append(struct.pack('>H', 2 + len(cur)) + bytes(cur))
    return blocks
