"""mktest.py -- build small XMIT files for testing xmiread.py and xmiread.rex.

Written by Claude (Opus 5.5), 2026-12-03.

usage: python mktest.py outdir

Writes VB255.XMI (RECFM=VB, LRECL=255: one ISPF-numbered member, one
unnumbered, one alias, records of 1 to 251 bytes), VBA245.XMI (a VBA
listing, LRECL=245) and FBA241.XMI (an FBA listing, LRECL=241, with
numbers in its last 8 columns) and NAMES.XMI (FB 80, member names that
test file naming).  Every member has ISPF statistics; one
has extended statistics; the data includes characters that differ
between code pages 037 and 1047 and characters outside ASCII.  The
layouts written are those documented at the top of xmiread.py.
"""
import os, struct, sys

def eb(s):
    return s.encode('cp037')

def netdata(recs):
    """[(is_control, bytes)] -> the segment stream (xmiread.py layout 1)."""
    out = bytearray()
    for ctl, r in recs:
        chunks = [r[i:i + 253] for i in range(0, len(r), 253)] or [b'']
        for i, c in enumerate(chunks):
            fl = (0x80 if i == 0 else 0) | (0x40 if i == len(chunks) - 1 else 0)
            out += bytes([len(c) + 2, fl | (0x20 if ctl else 0)]) + c
    return bytes(out)

def tu(key, *vals):
    """A text unit (layout 3)."""
    b = struct.pack('>HH', key, len(vals))
    for v in vals:
        b += struct.pack('>H', len(v)) + v
    return b

def packed_date(y, ddd):
    """0CYYDDDF."""
    return bytes.fromhex(f'0{(y - 1900) // 100}{y % 100:02d}{ddd:03d}f')

def ispf(vv, mm, size, init, mod, user, ext=False):
    """ISPF statistics (layout 7)."""
    st = bytes([vv, mm, 0x20 if ext else 0, 0x45]) + packed_date(2026, 337) \
        + packed_date(2026, 337) + bytes.fromhex('1234') \
        + struct.pack('>HHH', min(size, 65535), min(init, 65535), min(mod, 65535)) \
        + eb(user.ljust(8))
    if ext:
        st += struct.pack('>III', size, init, mod)   # +1C: 40 bytes in all
    else:
        st += bytes(2)                               # +1C: reserved, 30 in all
    return st

def pds(recfm, lrecl, blksize, members, aliases):
    """members: [(name, [record bytes], stats)]; aliases: {alias: main}.
    Returns the XMIT file for an IEBCOPY unload of that PDS."""
    trkcyl = 15
    # COPYR1 (layout 4)
    dva = b'\x30\x30\x20\x0f' + struct.pack('>I', 32760) + struct.pack('>HHH', 3339, trkcyl, 58786) + bytes(6)
    r1 = bytes([0]) + b'\xca\x6d\x0f' + struct.pack('>HHHBBBBH', 0x0200, blksize, lrecl, recfm, 0, 0, 0, blksize) \
        + dva + struct.pack('>H', 2) + bytes(18)
    # COPYR2: one extent, cylinder 0, tracks 0-14
    r2 = bytes([1]) + bytes(15) + bytes(4) + struct.pack('>HHHHHH', 0, 0, 0, 0, 14, 15) + bytes(15 * 16) + bytes(4)

    def block(cc, hh, r, key, data):
        return bytes([0, 0]) + struct.pack('>HHHBBH', 0, cc, hh, r, len(key), len(data)) + key + data

    # member data: member i starts on track i+1, record 1
    ttr = {}
    data_recs = []
    for i, (name, recs, _) in enumerate(members):
        trk = i + 1
        r = 1
        ttr[name] = (trk << 8) | 1
        blk = bytearray()
        def flush():
            nonlocal blk, r
            if blk:
                body = (struct.pack('>HH', len(blk) + 4, 0) + bytes(blk)
                        if recfm & 0x40 else bytes(blk))
                data_recs.append(block(0, trk, r, b'', body))
                r += 1
                blk = bytearray()
        for rec in recs:
            item = struct.pack('>HH', len(rec) + 4, 0) + rec if recfm & 0x40 else rec
            limit = blksize - (4 if recfm & 0x40 else 0)
            if len(blk) + len(item) > limit:
                flush()
            blk += item
        flush()
        data_recs.append(block(0, trk, r, b'', b''))         # EOF
    # directory (layout 6): one block is enough here
    ents = []
    for name, _, st in members:
        ents.append((name, ttr[name], 0, st))
    for a, m in aliases.items():
        st = next(s for n, _, s in members if n == m)
        ents.append((a, ttr[m], 0x80, st))
    ents.sort()
    d = bytearray()
    for name, t, fl, st in ents:
        d += eb(name.ljust(8)) + t.to_bytes(3, 'big') + bytes([fl | (len(st) // 2)]) + st
    d += b'\xff' * 8 + bytes(4)
    d = struct.pack('>H', len(d) + 2) + d
    d = bytes(d).ljust(256, b'\x00')
    dirblk = block(0, 0, 1, b'\xff' * 8, d)
    eofdir = block(0, 0, 2, b'', b'')
    unload = [r1, r2, dirblk + eofdir] + data_recs
    # NETDATA control records (layout 2)
    INMR01 = eb('INMR01') + tu(0x0042, struct.pack('>H', 80))
    INMR02a = eb('INMR02') + struct.pack('>I', 1) + tu(0x1028, eb('IEBCOPY')) \
        + tu(0x003C, b'\x02\x00') + tu(0x0049, bytes([recfm, 0])) + tu(0x0042, struct.pack('>H', lrecl))
    INMR02b = eb('INMR02') + struct.pack('>I', 1) + tu(0x1028, eb('INMCOPY')) \
        + tu(0x003C, b'\x40\x00') + tu(0x0049, b'\x00\x01') + tu(0x0042, struct.pack('>H', 32756))
    INMR03 = eb('INMR03') + tu(0x003C, b'\x40\x00') + tu(0x0049, b'\x00\x01')
    INMR06 = eb('INMR06')
    return netdata([(True, INMR01), (True, INMR02a), (True, INMR02b), (True, INMR03)]
                   + [(False, u) for u in unload] + [(True, INMR06)])

def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    special = '¬ [x] ^ ¢ Ý ¨ café §'   # not, brackets, caret, cent...
    # VB 255: numbered member (columns 1-8), unnumbered member, alias
    num = [eb(f'{(i + 1) * 100:08d}') + eb(t) for i, t in enumerate(
        ['/* REXX */', 'say "' + special + '"', 'x = ' + 'A' * 230 + ';', ''])]
    plain = [eb('* plain record'), eb('B' * 251), eb(' '), eb('  trailing blanks kept   ')]
    vb = pds(0x50, 255, 6233, [('NUMBERED', num, ispf(1, 3, 4, 2, 2, 'SMETZ')),
                               ('PLAIN', plain, ispf(2, 0, 4, 4, 0, 'GERHARD', ext=True))],
             {'ALIAS1': 'PLAIN'})
    open(os.path.join(outdir, 'VB255.XMI'), 'wb').write(vb)
    # VBA 245 listing
    lst = [eb('1' + 'PAGE 1'.center(132)), eb(' ' + 'line'.ljust(240, '.')),
           eb('0' + special), eb('-' + 'triple space'), eb('+' + '____')]
    vba = pds(0x54, 245, 27998, [('LISTING', lst, ispf(1, 1, 5, 5, 0, 'SMETZ'))], {})
    open(os.path.join(outdir, 'VBA245.XMI'), 'wb').write(vba)
    # FBA 241 listing with numbers in its last 8 columns
    fba = [eb(('1' + 'TITLE').ljust(233) + f'{n:08d}') for n in (100, 200)] \
        + [eb((' ' + special).ljust(233) + '00000300')]
    fb = pds(0x94, 241, 27965, [('FBALIST', fba, ispf(1, 0, 3, 3, 0, 'SMETZ'))], {})
    open(os.path.join(outdir, 'FBA241.XMI'), 'wb').write(fb)
    # member names that test file naming: $A #A @A collide under CP=277
    # (Å Æ Ø are not file-name problems, but $A #A @A must stay distinct),
    # CON is a Windows device name, $DIRLIST is the listing's own name
    names = ['$A', '#A', '@A', 'CON', '$DIRLIST', 'OK']
    nm = pds(0x90, 80, 3120, [(n, [eb(f'member {n}'.ljust(80))], ispf(1, 0, 1, 1, 0, 'SMETZ'))
                              for n in names], {})
    open(os.path.join(outdir, 'NAMES.XMI'), 'wb').write(nm)
    print('wrote VB255.XMI VBA245.XMI FBA241.XMI NAMES.XMI in', outdir)

if __name__ == '__main__':
    main(sys.argv[1])
