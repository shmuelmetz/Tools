"""fdrread.py -- rebuild a disk volume from an FDR full-volume dump on an
AWS tape and extract its data sets.

Written by Claude (Opus 5.5), 2026-12-08, for Shmuel (Seymour J.) Metz.

Acknowledgement.  This program rests on the work of Gerhard Postpischil
ז״ל (1943-2019): the FDR dump format is taken from his @FDRREAD, and the
WYLBUR edit format from his WDCOM decompression routine in @SERVICE,
both in CBT Tape File 860 (https://www.cbttape.org/).  In memoriam:
https://edp.org/GerhardPostpischil/

FDR dump (@FDRREAD, 2013 version): block 1 is a 24-byte header (length
word, 'xTHATS ALL FOLKS', CCHH of the VTOC); the rest are track images,
several to a block: halfword block length (0 after the first in a
block), halfword track length + 4, then the track's records as count
(CC HH R KL DL), key, data -- R0 first.

Output: outdir/$FDRMAP.txt lists each data set (organization, RECFM,
LRECL, BLKSIZE, tracks); each data set goes to outdir/dsname/, a PDS as
member.txt files with $DIRLIST.txt, a sequential one as SEQ.txt.
RECFM=U data in WYLBUR edit format is decoded to member.txt, with the
WYLBUR line numbers in member.wylnum; other RECFM=U data (load modules)
is written raw as member.bin.  Not handled: ISPF statistics, VSAM.

usage: python fdrread.py tape.aws outdir
"""
import os, struct, sys, codecs

def eb(b):
    return b.decode('cp037')

def aws_blocks(d):
    p = 0; cur = b''; out = []
    while p + 6 <= len(d):
        ln = struct.unpack('<H', d[p:p + 2])[0]; fl = d[p + 4]; p += 6
        if fl & 0x40:
            out.append(None); continue
        if fl & 0x80:
            cur = b''
        cur += d[p:p + ln]; p += ln
        if fl & 0x20:
            out.append(cur)
    return out

def tracks_of(blocks):
    """{(cc, hh): [(r, key, data)]} from the FDR data blocks."""
    trk = {}
    bad = 0
    for b in blocks:
        p = 0
        while p + 4 <= len(b):
            l1, l2 = struct.unpack('>HH', b[p:p + 4])
            if l2 < 4:
                break
            t = b[p + 4:p + l2]
            p += l2
            q = 0
            recs = []
            cchh = None
            while q + 8 <= len(t):
                cc, hh, r, kl, dl = struct.unpack('>HHBBH', t[q:q + 8])
                if cchh is None:
                    cchh = (cc, hh)
                recs.append((r, t[q + 8:q + 8 + kl], t[q + 8 + kl:q + 8 + kl + dl], (cc, hh)))
                q += 8 + kl + dl
            if q != len(t):
                bad += 1
            if cchh is not None:
                trk.setdefault(cchh, []).extend(recs)
    return trk, bad

def wylbur(blocks):
    """Decode WYLBUR edit format blocks (per G. Postpischil's WDCOM in
    @SERVICE, CBT 860): halfword bytes used (high bit = NIH format), then
    lines: line number (4, x1000), length (1; 2 if NIH and X'08' flag),
    text as groups: byte bbbbnnnn = b blanks then n non-blank bytes.
    Returns [(number, text bytes)] or None if a block does not parse."""
    out = []
    for _, d in blocks:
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
            fl = d[p]
            num = struct.unpack('>I', bytes([fl & 0x07]) + d[p + 1:p + 4])[0]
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

def main():
    tape, outdir = sys.argv[1], sys.argv[2]
    blocks = aws_blocks(open(tape, 'rb').read())
    # files between tape marks; the data file is the one after HDR1/HDR2
    files, g = [], []
    for b in blocks:
        if b is None:
            files.append(g); g = []
        else:
            g.append(b)
    data = [f for f in files if f and not all(len(x) == 80 and eb(x[:3]) in ('VOL', 'HDR', 'EOF') for x in f)]
    if not data:
        sys.exit('no data file')
    fb = data[0]
    head = fb[0]
    trk, bad = tracks_of(fb[1:-1] if len(fb[-1]) == 24 else fb[1:])
    if not trk:
        sys.exit('no track images found: not an FDR dump?')
    print('header:', eb(head[4:20]), head[20:24].hex())
    print(f'{len(trk)} tracks rebuilt, {bad} track images with leftover bytes')
    os.makedirs(outdir, exist_ok=True)
    # VTOC: key 44, data 96
    dscbs = []
    for (cc, hh), recs in sorted(trk.items()):
        for r, k, d, _ in recs:
            if len(k) == 44 and len(d) == 96:
                dscbs.append(((cc, hh, r), k + d))
    f4 = [x for a, x in dscbs if x[44] == 0xF4]
    trkcyl = struct.unpack('>H', f4[0][44 + 20:44 + 22])[0] if f4 else 19
    # DS4DEVSZ at +18 in the data part counted from the DSCB start (offset 62): cyls(2), trk/cyl(2)
    if f4:
        cyls, tpc = struct.unpack('>HH', f4[0][62:66])
        trkcyl = tpc
        print(f'F4: volume {cyls} cylinders, {tpc} tracks per cylinder')
    f3 = {a: x for a, x in dscbs if x[0:4] == b'\x03\x03\x03\x03'}
    mapf = open(os.path.join(outdir, '$FDRMAP.txt'), 'w', encoding='utf-8')
    for addr, x in dscbs:
        if x[44] != 0xF1:
            continue
        name = eb(x[:44]).rstrip()
        dsorg = x[82]; recfm = x[84]; blk, lrecl = struct.unpack('>HH', x[86:90])
        exts = [x[105 + 10 * i:115 + 10 * i] for i in range(3)]
        ptr = x[135:140]
        while ptr != b'\0' * 5:
            key = (struct.unpack('>H', ptr[:2])[0], struct.unpack('>H', ptr[2:4])[0], ptr[4])
            d3 = f3.get(key)
            if d3 is None:
                break
            exts += [d3[4 + 10 * i:14 + 10 * i] for i in range(4)] + [d3[45 + 10 * i:55 + 10 * i] for i in range(9)]
            ptr = d3[135:140]
        ranges = []
        for e in exts:
            if e[0] == 0:
                continue
            lc, lh, uc, uh = struct.unpack('>HHHH', e[2:10])
            ranges.append((lc, lh, uc, uh))
        tlist = []
        for lc, lh, uc, uh in ranges:
            t = lc * trkcyl + lh
            while t <= uc * trkcyl + uh:
                tlist.append(divmod(t, trkcyl)); t += 1
        missing = sum(1 for t in tlist if t not in trk)
        po = bool(dsorg & 0x02)
        rf = ('U' if recfm & 0xC0 == 0xC0 else 'F' if recfm & 0x80 else 'V' if recfm & 0x40 else '?') + \
             ''.join(c for bit, c in ((0x10, 'B'), (0x08, 'S'), (0x04, 'A'), (0x02, 'M')) if recfm & bit)
        mapf.write(f'{name:44} {"PO" if po else "PS" if dsorg & 0x40 else hex(dsorg)} RECFM={rf} LRECL={lrecl} BLKSIZE={blk} tracks={len(tlist)} missing={missing}\n')
        od = os.path.join(outdir, name)
        os.makedirs(od, exist_ok=True)

        def blocks_from(ti, r):
            """Data blocks from relative track ti, record r, to an EOF record."""
            out = []
            while ti < len(tlist):
                recs = [x for x in trk.get(tlist[ti], []) if x[0] >= r and x[0] > 0]
                for rr, k, d, _ in sorted(recs, key=lambda z: z[0]):
                    if len(d) == 0:
                        return out
                    out.append((k, d))
                ti += 1; r = 1
            return out

        def deblock(bl):
            lines = []
            for k, d in bl:
                if rf.startswith('F'):
                    L = lrecl or len(d)
                    lines += [d[i:i + L] for i in range(0, len(d), L)]
                elif rf.startswith('V'):
                    p = 4
                    while p + 4 <= len(d):
                        l = struct.unpack('>H', d[p:p + 2])[0]
                        if l < 4: break
                        lines.append(d[p + 4:p + l]); p += l
                else:
                    lines.append(d)
            return lines

        def write(path, lines):
            with open(path, 'w', encoding='utf-8', newline='') as f:
                for l in lines:
                    t = eb(l)
                    if rf.startswith('F'):
                        t = t.rstrip(' ')
                    f.write(t + os.linesep)

        def write_u(path, bl):
            """RECFM=U: WYLBUR edit format if it parses, else raw blocks."""
            w = wylbur(bl)
            if w is not None and w:
                with open(path + '.txt', 'w', encoding='utf-8', newline='') as f:
                    for num, t in w:
                        f.write(eb(t).rstrip(' ') + os.linesep)
                with open(path + '.wylnum', 'w', encoding='utf-8', newline='') as f:
                    for num, t in w:
                        f.write(f'{num // 1000}.{num % 1000:03d}' + os.linesep)
                return True
            with open(path + '.bin', 'wb') as f:
                for k, d in bl:
                    f.write(d)
            return False

        if not po:
            if rf[0] == 'U':
                write_u(os.path.join(od, 'SEQ'), blocks_from(0, 1))
            else:
                write(os.path.join(od, 'SEQ.txt'), deblock(blocks_from(0, 1)))
            continue
        # directory: key 8, data 256 blocks from the first track
        ents = []
        done = False
        for k, d in blocks_from(0, 1):
            if len(d) != 256:
                break
            used = struct.unpack('>H', d[:2])[0]; p = 2
            while p < used:
                n = d[p:p + 8]
                if n == b'\xff' * 8:
                    done = True; break
                ttr = d[p + 8:p + 11]; c = d[p + 11]
                ents.append((eb(n).rstrip(), struct.unpack('>H', ttr[:2])[0], ttr[2], bool(c & 0x80)))
                p += 12 + 2 * (c & 0x1F)
            if done:
                break
        with open(os.path.join(od, '$DIRLIST.txt'), 'w', encoding='utf-8', newline='') as f:
            for n, tt, r, al in ents:
                f.write(f'{n:8} TTR={tt:04X}{r:02X}{" alias" if al else ""}' + os.linesep)
        for n, tt, r, al in ents:
            if al or not n or '/' in n or '\\' in n:
                continue
            fn = n if rf[0] != 'U' else n
            if rf[0] == 'U':
                write_u(os.path.join(od, n), blocks_from(tt, r))
            else:
                write(os.path.join(od, n + '.txt'), deblock(blocks_from(tt, r)))
    mapf.close()

if __name__ == '__main__':
    main()
