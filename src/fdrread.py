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
WYLBUR line numbers in member.wylnum (wylbur.py); load modules (by their
directory entries) and other RECFM=U data are written raw as member.bin.  Not handled: ISPF statistics, VSAM.

usage: python fdrread.py tape.aws outdir
"""
import os, struct, sys, codecs

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wylbur as W                                  # noqa: E402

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

class FdrError(Exception):
    """Raised by volume when the tape is not an FDR dump; str(e) is one of

        name has no data file
        name has no track images: not an FDR dump?

    (name is volume's argument, the tape's path when the command calls it).

    The command prints it after 'fdrread: ' and ends with return code 1.
    Files that cannot be read or written raise OSError, passed through."""


def data_file(blocks):
    """The FDR data file of a tape (aws_blocks): the first file between
    tape marks that is not all labels (VOL, HDR, EOF); None if none."""
    files, g = [], []
    for b in blocks:
        if b is None:
            files.append(g); g = []
        else:
            g.append(b)
    for f in files:
        if f and not all(len(x) == 80 and eb(x[:3]) in ('VOL', 'HDR', 'EOF') for x in f):
            return f
    return None


def volume(data, name='the tape'):
    """Rebuild the volume from an FDR dump on a tape (its contents; name
    is the tape's name in messages).
    Returns a dict: label, vtoc (from the dump's header), trk (tracks_of),
    leftover (track images with leftover bytes), dscbs (vtoc), cyls and
    trkcyl (from the format-4 DSCB; None and 19 if there is none).
    Raises FdrError if it is not an FDR dump."""
    fb = data_file(aws_blocks(data))
    if fb is None:
        raise FdrError(f'{name} has no data file')
    head = fb[0]
    trk, bad = tracks_of(fb[1:-1] if len(fb[-1]) == 24 else fb[1:])
    if not trk:
        raise FdrError(f'{name} has no track images: not an FDR dump?')
    vol = dict(label=eb(head[4:20]), vtoc=head[20:24].hex(), trk=trk,
               leftover=bad, dscbs=vtoc(trk), cyls=None, trkcyl=19)
    f4 = [x for a, x in vol['dscbs'] if x[44] == 0xF4]
    if f4:
        # DS4DEVSZ: cylinders (2), tracks per cylinder (2) at offset 62
        vol['cyls'], vol['trkcyl'] = struct.unpack('>HH', f4[0][62:66])
    return vol


def vtoc(trk):
    """The DSCBs (key 44, data 96) of the tracks, in track order:
    [((cc, hh, r), key + data)]."""
    dscbs = []
    for (cc, hh), recs in sorted(trk.items()):
        for r, k, d, _ in recs:
            if len(k) == 44 and len(d) == 96:
                dscbs.append(((cc, hh, r), k + d))
    return dscbs


def data_sets(vol):
    """The data sets of a volume (from volume): a list of dicts name, org,
    po, recfm, lrecl, blksize, tracks ([(cc, hh)], in data set order) and
    missing (tracks not in the dump)."""
    f3 = {a: x for a, x in vol['dscbs'] if x[0:4] == b'\x03\x03\x03\x03'}
    out = []
    for addr, x in vol['dscbs']:
        if x[44] != 0xF1:
            continue
        dsorg = x[82]; recfm = x[84]; blk, lrecl = struct.unpack('>HH', x[86:90])
        po = bool(dsorg & 0x02)
        rf = ('U' if recfm & 0xC0 == 0xC0 else 'F' if recfm & 0x80 else 'V' if recfm & 0x40 else '?') + \
             ''.join(c for bit, c in ((0x10, 'B'), (0x08, 'S'), (0x04, 'A'), (0x02, 'M')) if recfm & bit)
        tlist = ds_tracks(x, f3, vol['trkcyl'])
        out.append(dict(name=eb(x[:44]).rstrip(), org='PO' if po else 'PS' if dsorg & 0x40 else hex(dsorg),
                        po=po, recfm=rf, lrecl=lrecl, blksize=blk, tracks=tlist,
                        missing=sum(1 for t in tlist if t not in vol['trk'])))
    return out


def ds_tracks(x, f3, trkcyl):
    """The tracks [(cc, hh)] of the extents of the format-1 DSCB x and its
    format-3 DSCBs (f3: {(cc, hh, r): DSCB})."""
    exts = [x[105 + 10 * i:115 + 10 * i] for i in range(3)]
    ptr = x[135:140]
    while ptr != b'\0' * 5:
        key = (struct.unpack('>H', ptr[:2])[0], struct.unpack('>H', ptr[2:4])[0], ptr[4])
        d3 = f3.get(key)
        if d3 is None:
            break
        exts += [d3[4 + 10 * i:14 + 10 * i] for i in range(4)] + [d3[45 + 10 * i:55 + 10 * i] for i in range(9)]
        ptr = d3[135:140]
    tlist = []
    for e in exts:
        if e[0] == 0:
            continue
        lc, lh, uc, uh = struct.unpack('>HHHH', e[2:10])
        t = lc * trkcyl + lh
        while t <= uc * trkcyl + uh:
            tlist.append(divmod(t, trkcyl)); t += 1
    return tlist


def map_line(ds):
    """A data set's line in $FDRMAP.txt."""
    return (f"{ds['name']:44} {ds['org']} RECFM={ds['recfm']} LRECL={ds['lrecl']} "
            f"BLKSIZE={ds['blksize']} tracks={len(ds['tracks'])} missing={ds['missing']}")


def pds_directory(trk, tlist):
    """The directory of a PDS (key 8, data 256 blocks from its first
    track): [(name, TT, R, alias?, user data, TTRs in it)]."""
    ents = []
    for k, d in blocks_from(trk, tlist, 0, 1):
        if len(d) != 256:
            break
        used = struct.unpack('>H', d[:2])[0]; p = 2
        while p < used:
            n = d[p:p + 8]
            if n == b'\xff' * 8:
                return ents
            ttr = d[p + 8:p + 11]; c = d[p + 11]
            ents.append((eb(n).rstrip(), struct.unpack('>H', ttr[:2])[0], ttr[2],
                         bool(c & 0x80), d[p + 12:p + 12 + 2 * (c & 0x1F)], (c >> 5) & 3))
            p += 12 + 2 * (c & 0x1F)
    return ents


# ------------------------------------------------------------ tracks and records

def blocks_from(trk, tlist, ti, r):
    """Data blocks [(key, data)] from relative track ti (0-based), record
    r, to an EOF record."""
    out = []
    while ti < len(tlist):
        recs = [x for x in trk.get(tlist[ti], []) if x[0] >= r and x[0] > 0]
        for rr, k, d, _ in sorted(recs, key=lambda z: z[0]):
            if len(d) == 0:
                return out
            out.append((k, d))
        ti += 1; r = 1
    return out


def deblock(bl, rf, lrecl):
    """Blocks -> logical records."""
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


def write_lines(path, lines, rf):
    """Records as text lines; F trailing blanks dropped."""
    with open(path, 'w', encoding='utf-8', newline='') as f:
        for l in lines:
            t = eb(l)
            if rf.startswith('F'):
                t = t.rstrip(' ')
            f.write(t + os.linesep)


def write_u(path, bl, entry=None):
    """RECFM=U: WYLBUR edit format (wylbur.text; entry is the directory
    entry's user data and TTR count, if a member) to path.txt with the
    line numbers in path.wylnum, else raw blocks to path.bin."""
    w = W.text([d for k, d in bl], entry)
    if w:
        W.write(path, w, eb)
        return True
    with open(path + '.bin', 'wb') as f:
        for k, d in bl:
            f.write(d)
    return False


# ------------------------------------------------------------ extracting

def extract_volume(vol, outdir):
    """Write each data set of the volume (from volume) to outdir/dsname,
    and the map to outdir/$FDRMAP.txt."""
    os.makedirs(outdir, exist_ok=True)
    with open(os.path.join(outdir, '$FDRMAP.txt'), 'w', encoding='utf-8') as mapf:
        for ds in data_sets(vol):
            mapf.write(map_line(ds) + '\n')
            extract_data_set(vol['trk'], ds, os.path.join(outdir, ds['name']))


def extract_data_set(trk, ds, od):
    """Write a data set (from data_sets) to the directory od: SEQ.txt, or
    the members and $DIRLIST.txt."""
    os.makedirs(od, exist_ok=True)
    rf, tlist = ds['recfm'], ds['tracks']
    if not ds['po']:
        if rf[0] == 'U':
            write_u(os.path.join(od, 'SEQ'), blocks_from(trk, tlist, 0, 1))
        else:
            write_lines(os.path.join(od, 'SEQ.txt'), deblock(blocks_from(trk, tlist, 0, 1), rf, ds['lrecl']), rf)
        return
    ents = pds_directory(trk, tlist)
    with open(os.path.join(od, '$DIRLIST.txt'), 'w', encoding='utf-8', newline='') as f:
        for n, tt, r, al, ud, nt in ents:
            f.write(f'{n:8} TTR={tt:04X}{r:02X}{" alias" if al else ""}' + os.linesep)
    for n, tt, r, al, ud, nt in ents:
        if al or not n or '/' in n or '\\' in n:
            continue
        if rf[0] == 'U':
            write_u(os.path.join(od, n), blocks_from(trk, tlist, tt, r), (ud, nt))
        else:
            write_lines(os.path.join(od, n + '.txt'), deblock(blocks_from(trk, tlist, tt, r), rf, ds['lrecl']), rf)


# ------------------------------------------------------------ main

def main(argv):
    """The command, and only a wrapper for volume and extract_volume."""
    if len(argv) < 2:
        sys.exit('usage: python fdrread.py tape.aws outdir')
    tape, outdir = argv[0], argv[1]
    try:
        data = open(tape, 'rb').read()
    except OSError:
        sys.exit(f'fdrread: cannot open {tape}')
    try:
        vol = volume(data, tape)
    except FdrError as e:
        sys.exit(f'fdrread: {e}')
    print('header:', vol['label'], vol['vtoc'])
    print(f"{len(vol['trk'])} tracks rebuilt, {vol['leftover']} track images with leftover bytes")
    if vol['cyls'] is not None:
        print(f"F4: volume {vol['cyls']} cylinders, {vol['trkcyl']} tracks per cylinder")
    extract_volume(vol, outdir)

if __name__ == '__main__':
    main(sys.argv[1:])
