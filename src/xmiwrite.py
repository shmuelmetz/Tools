"""xmiwrite.py -- write a TSO XMIT (NETDATA) file of a partitioned data set.

Written by Claude (Opus 5.5), 2026-12-08, for Shmuel (Seymour J.) Metz.
The reverse of xmiread.py, whose layouts (numbered there) this follows.
The output is what TSO TRANSMIT writes for a PDS: an IEBCOPY unload
wrapped in NETDATA control records, as CBT Tape files are distributed.

usage: python xmiwrite.py source out.xmi [DSN=name] [FILE=n] [CP=nnn|file]
                          [LRECL=80] [BLKSIZE=3120] [RECFM=FB]
                          [FROM=node.user] [TO=node.user] [ID=userid]

  source  either
          - a directory of members, one file each, as xmiread writes
            them: member.txt is a text member (one line per record),
            member.bin a member of raw records (xmiread BIN=YES), for
            members such as object decks that hold bytes a text line
            cannot (CR, LF); $DIRLIST.txt and any other file are skipped.
            Each line is encoded with CP= and padded with blanks to
            LRECL; a line too long, or with a character the code page
            lacks, is reported and the member is not written.  Each
            member gets ISPF statistics (version 01.00, today's date,
            its line count, ID= as the user ID).  RECFM= F or FB only.
          - an AWS virtual tape with FILE=n: tape file n must be an
            IEBCOPY unload; its records are wrapped unchanged, so the
            directory, statistics and user data are kept as they are.
  DSN=    the data set name recorded in the file (INMDSNAM); RECEIVE
          offers it as the default name.  Default: the source's name.
  FROM=, TO=  origin and destination node.user (INMR01); default
          NODE.USER for both.  RECEIVE does not check them.

Return code 1 if any member was not written.

Layouts beyond xmiread.py's:
  A. Control records, as TSO TRANSMIT writes them for a PDS (checked
     against CBT Tape File 861):
       INMR01  INMLRECL 80, INMFNODE, INMFUID, INMTNODE, INMTUID,
               INMFTIME (yyyymmddhhmmss), INMNUMF 1
       INMR02  file 1, INMUTILN IEBCOPY, INMSIZE, INMDSORG X'0200' (PO),
               INMTYPE 0, INMLRECL, INMBLKSZ, INMRECFM, INMDIR, INMDSNAM
       INMR02  file 1, INMUTILN INMCOPY, INMSIZE, INMDSORG X'4000' (PS),
               INMLRECL 32756, INMBLKSZ 3120, INMRECFM X'4802'
       INMR03  INMSIZE, INMDSORG X'4000', INMLRECL 80, INMRECFM X'0001'
       data records (the unload), then INMR06.
     The segments (layout 1) fill 80-byte records; the last is padded
     with X'40'.
  B. The unload written from a directory: COPYR1 and COPYR2 for one
     extent of a 3390 starting at cylinder 1, track 0 (the device
     information is copied from CBT Tape File 861); the directory
     blocks, eleven to a record, with zero count fields as in that
     file; then each member's blocks, one to a record, ended by a
     block with DL=0.  Block addresses follow the 3390 track capacity
     (1729 cells of 34 bytes; a block takes 10 cells, plus 9 + key
     cells for a key, plus 9 + data cells), so the TTRs in the
     directory match the blocks.
"""
import datetime, os, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import xmiread as X                                 # noqa: E402

KEYS = {'INMDDNAM': 0x0001, 'INMDSNAM': 0x0002, 'INMDIR': 0x000C,
        'INMDSORG': 0x003C, 'INMLRECL': 0x0042, 'INMRECFM': 0x0049,
        'INMBLKSZ': 0x0030, 'INMTNODE': 0x1001, 'INMTUID': 0x1002,
        'INMFNODE': 0x1011, 'INMFUID': 0x1012, 'INMFTIME': 0x1024,
        'INMUTILN': 0x1028, 'INMSIZE': 0x102C, 'INMNUMF': 0x102F,
        'INMTYPE': 0x8012}

# COPYR1 device information and trailer for a 3390 (from CBT File 861)
DEV3390 = bytes.fromhex('3030200f00007ff80d0c000fe5a2000022500000'
                        '0002007d00bc000000800000be003b03db240000')
TRKCYL = 15
START_CC = 1

def enc(s, cpenc):
    return bytes(cpenc[c] for c in s)

def tu(key, *vals):
    """A text unit (xmiread layout 3)."""
    out = struct.pack('>HH', KEYS[key], len(vals))
    for v in vals:
        out += struct.pack('>H', len(v)) + v
    return out

def num(n, width):
    return n.to_bytes(width, 'big')

def netdata(control, data_recs, cpenc):
    """Segment the records (layout 1) into 80-byte card images."""
    out = bytearray()
    def put(rec, ctl):
        first = True
        while True:
            piece, rec = rec[:253], rec[253:]
            fl = (0x80 if first else 0) | (0x40 if not rec else 0) | (0x20 if ctl else 0)
            out.extend(bytes([len(piece) + 2, fl]) + piece)
            first = False
            if not rec:
                break
    for r in control[:-1]:
        put(r, True)
    for r in data_recs:
        put(r, False)
    put(control[-1], True)
    out.extend(b'\x40' * (-len(out) % 80))
    return bytes(out)

def cells(kl, dl):
    """3390 cells one block occupies (layout B)."""
    c = 10
    if kl:
        c += 9 + -(-(kl + 6 * -(-(kl + 6) // 232)) // 34)
    return c + 9 + -(-(dl + 6 * -(-(dl + 6) // 232)) // 34)

class Track:
    """Hand out 3390 block addresses (CC, HH, R) and TTRs in order."""
    def __init__(self):
        self.trk, self.r, self.used = 0, 0, 0
    def place(self, kl, dl):
        c = cells(kl, dl)
        if self.used + c > 1729 or self.r == 255:
            self.trk, self.r, self.used = self.trk + 1, 0, 0
        self.r += 1
        self.used += c
        cc, hh = divmod(START_CC * TRKCYL + self.trk, TRKCYL)
        return cc, hh, self.r, (self.trk << 8) | self.r

def pdate(d):
    """Date -> packed 0CYYDDDF (xmiread layout 7)."""
    c = 1 if d.year >= 2000 else 0
    return bytes.fromhex(f'0{c}{d.year % 100:02d}{d.timetuple().tm_yday:03d}F')

def unload(members, recfm, lrecl, blksize, userid):
    """IEBCOPY unload records for [(name8, [records])], sorted."""
    now = datetime.datetime.now()
    trk = Track()
    # directory size: entries are 12 bytes + 30 of statistics
    nent = len(members) + 1
    per = 254 // 42
    ndir = -(-nent // per)
    dir_addr = [trk.place(8, 256) for _ in range(ndir)]
    data = []
    ents = []
    for name, recs in members:
        first = None
        for i in range(0, max(len(recs), 1), blksize // lrecl):
            blk = b''.join(recs[i:i + blksize // lrecl])
            if not blk:
                break
            cc, hh, r, ttr = trk.place(0, len(blk))
            first = first if first is not None else ttr
            data.append(struct.pack('>BBHHHBBH', 0, 0, 0, cc, hh, r, 0, len(blk)) + blk)
        cc, hh, r, ttr = trk.place(0, 0)
        first = first if first is not None else ttr
        data.append(struct.pack('>BBHHHBBH', 0, 0, 0, cc, hh, r, 0, 0))
        n = len(recs)
        stats = (bytes([1, 0, 0, int(f'{now.second:02d}', 16)]) + pdate(now) + pdate(now)
                 + bytes.fromhex(f'{now.hour:02d}{now.minute:02d}')
                 + struct.pack('>HHH', min(n, 65535), min(n, 65535), 0) + userid)
        ents.append(name + num(first, 3) + bytes([15]) + stats)
    ents.append(b'\xff' * 8 + bytes(4))            # a full entry, as IEBCOPY writes
    # directory blocks: key = last name in the block
    dblocks = []
    for i in range(ndir):
        chunk = ents[i * per:(i + 1) * per]
        body = b''.join(chunk)
        key = chunk[-1][:8] if chunk else b'\xff' * 8
        blk = (num(len(body) + 2, 2) + body).ljust(256, b'\0')
        dblocks.append(bytes(12)[:9] + bytes([8]) + num(256, 2) + key + blk)
    dirrecs = [b''.join(dblocks[i:i + 11]) for i in range(0, len(dblocks), 11)]
    ntrk = trk.trk + 1
    r1 = (bytes([0]) + bytes.fromhex('CA6D0F') + num(0x0200, 2) + num(blksize, 2)
          + num(lrecl, 2) + bytes([recfm, 0, 0, 0]) + num(3120, 2) + DEV3390)
    endcc, endhh = divmod(START_CC * TRKCYL + ntrk - 1, TRKCYL)
    r2 = (bytes.fromhex('01000000ff0000008f03b000048af0d8')
          + bytes(6) + struct.pack('>HHHHH', START_CC, 0, endcc, endhh, ntrk)).ljust(276, b'\0')
    return [r1, r2] + dirrecs + data, ndir

def control(cpenc, src, dsn, attrs, size):
    """The control records (layout A); the last one is INMR06."""
    fnode, _, fuid = src['FROM'].partition('.')
    tnode, _, tuid = src['TO'].partition('.')
    e = lambda s: enc(s.upper(), cpenc)
    r01 = (e('INMR01') + tu('INMLRECL', num(80, 2)) + tu('INMFNODE', e(fnode))
           + tu('INMFUID', e(fuid or 'USER')) + tu('INMTNODE', e(tnode))
           + tu('INMTUID', e(tuid or 'USER'))
           + tu('INMFTIME', e(datetime.datetime.now().strftime('%Y%m%d%H%M%S')))
           + tu('INMNUMF', num(1, 1)))
    r02a = (e('INMR02') + num(1, 4) + tu('INMUTILN', e('IEBCOPY'))
            + tu('INMSIZE', num(size, 4)) + tu('INMDSORG', num(0x0200, 2))
            + tu('INMTYPE', num(0, 1)) + tu('INMLRECL', num(attrs['lrecl'], 4))
            + tu('INMBLKSZ', num(attrs['blksize'], 4))
            + tu('INMRECFM', bytes([attrs['recfm'], 0]))
            + tu('INMDIR', num(attrs['dir'], 3))
            + tu('INMDSNAM', *[e(q) for q in dsn.split('.')]))
    r02b = (e('INMR02') + num(1, 4) + tu('INMUTILN', e('INMCOPY'))
            + tu('INMSIZE', num(size, 4)) + tu('INMDSORG', num(0x4000, 2))
            + tu('INMLRECL', num(32756, 4)) + tu('INMBLKSZ', num(3120, 4))
            + tu('INMRECFM', bytes.fromhex('4802')))
    r03 = (e('INMR03') + tu('INMSIZE', num(size, 4)) + tu('INMDSORG', num(0x4000, 2))
           + tu('INMLRECL', num(80, 2)) + tu('INMRECFM', bytes.fromhex('0001')))
    return [r01, r02a, r02b, r03, e('INMR06')]

def from_dir(path, opts, cpenc):
    lrecl, blksize = int(opts['LRECL']), int(opts['BLKSIZE'])
    recfm = {'F': 0x80, 'FB': 0x90}.get(opts['RECFM'].upper())
    if recfm is None or blksize % lrecl or blksize > 32760:
        sys.exit('xmiwrite: RECFM= must be F or FB, and BLKSIZE= a multiple of LRECL= up to 32760')
    if recfm == 0x80:
        blksize = lrecl
    members, failed, seen = [], 0, set()
    for fn in sorted(os.listdir(path)):
        if fn[-4:] not in ('.txt', '.bin') or fn == '$DIRLIST.txt':
            continue
        name = fn[:-4]
        why = None
        if name in seen:
            print(f'xmiwrite: member {name} not written: both {name}.txt and '
                  f'{name}.bin exist', file=sys.stderr)
            failed += 1
            continue
        seen.add(name)
        try:
            ename = enc(name, cpenc)
        except KeyError:
            ename, why = b'', 'its name has a character the code page lacks'
        if not why and not 1 <= len(ename) <= 8:
            why = 'its name is not 1-8 characters'
        recs = []
        if not why and fn.endswith('.bin'):        # raw records, as BIN=YES writes
            raw = open(os.path.join(path, fn), 'rb').read()
            if len(raw) % lrecl:
                why = f'its length is not a multiple of LRECL={lrecl}'
            recs = [raw[i:i + lrecl] for i in range(0, len(raw), lrecl)]
        elif not why:
            with open(os.path.join(path, fn), encoding='utf-8', newline='') as f:
                text = f.read()
                # only CR LF or LF end a line: splitlines() would also split
                # at U+0085, which is EBCDIC NL (X'15') inside a record
                lines = text.split('\n')
                if lines and lines[-1] == '':
                    lines.pop()
                for n, ln in enumerate((x[:-1] if x.endswith('\r') else x for x in lines), 1):
                    try:
                        b = enc(ln, cpenc)
                    except KeyError as k:
                        why = f'line {n} has {k.args[0]!r}, not in the code page'
                        break
                    if len(b) > lrecl:
                        why = f'line {n} is longer than LRECL={lrecl}'
                        break
                    recs.append(b.ljust(lrecl, enc(' ', cpenc)))
        if why:
            print(f'xmiwrite: member {name} not written: {why}', file=sys.stderr)
            failed += 1
            continue
        members.append((ename.ljust(8, enc(' ', cpenc)), recs))
    members.sort(key=lambda m: m[0])
    userid = enc(opts['ID'].upper()[:8], cpenc).ljust(10, enc(' ', cpenc))   # 8 + 2 blanks
    recs, ndir = unload(members, recfm, lrecl, blksize, userid)
    return recs, dict(recfm=recfm, lrecl=lrecl, blksize=blksize, dir=ndir), failed

def from_tape(path, opts, cp):
    data = open(path, 'rb').read()
    if not X.is_aws(data):
        sys.exit(f'xmiwrite: {path} is not an AWS tape')
    _, tf = X.tape_files(data, cp)
    n = int(opts['FILE'])
    if not 1 <= n <= len(tf):
        sys.exit(f'xmiwrite: the tape has files 1-{len(tf)}')
    h1, h2, blocks = tf[n - 1]
    recs = X.tape_records(blocks, X.label_r1(h2))
    r1 = X.copyr1(recs[0]) if recs else None
    if not r1:
        sys.exit(f'xmiwrite: tape file {n} is not an IEBCOPY unload')
    blks = X.blocks_of(recs[r1['hdrs']:])
    ndir = sum(1 for h, k, d in blks if len(k) == 8 and len(d) == 256)
    return recs, dict(recfm=r1['recfm'], lrecl=r1['lrecl'], blksize=r1['blksize'], dir=ndir), 0

def main(argv):
    opts = {'DSN': '', 'FILE': '', 'CP': '037', 'LRECL': '80', 'BLKSIZE': '3120',
            'RECFM': 'FB', 'FROM': 'NODE.USER', 'TO': 'NODE.USER', 'ID': ''}
    pos = []
    for a in argv:
        k, eq, v = a.partition('=')
        if eq and k.upper() in opts:
            opts[k.upper()] = v
        else:
            pos.append(a)
    if len(pos) != 2:
        sys.exit(__doc__.split('\n\n')[2])
    src, out = pos
    cp = X.load_codepage(opts['CP'])
    cpenc = {ch: i for i, ch in enumerate(cp) if ch != '�'}
    if os.path.isdir(src):
        recs, attrs, failed = from_dir(src, opts, cpenc)
    elif opts['FILE']:
        recs, attrs, failed = from_tape(src, opts, cp)
    else:
        sys.exit('xmiwrite: the source must be a directory, or a tape with FILE=n')
    dsn = opts['DSN'] or os.path.basename(os.path.normpath(src)).split('.')[0]
    size = sum(len(r) for r in recs)
    ctl = control(cpenc, opts, dsn, attrs, size)
    with open(out, 'wb') as f:
        f.write(netdata(ctl, recs, cpenc))
    sys.exit(1 if failed else 0)

if __name__ == '__main__':
    main(sys.argv[1:])
