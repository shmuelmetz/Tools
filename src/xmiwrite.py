"""xmiwrite.py -- write a TSO XMIT (NETDATA) file of a partitioned data set.

Written by Claude (Opus 5.5), 2026-12-08, for Shmuel (Seymour J.) Metz.
The reverse of xmiread.py, whose layouts (numbered there) this follows.
The output is what TSO TRANSMIT writes for a PDS: an IEBCOPY unload
wrapped in NETDATA control records, as CBT Tape files are distributed.

usage: python xmiwrite.py source out.xmi [DSN=name] [FILE=n] [ADD=dir]
                          [CP=nnn|file] [LRECL=80] [BLKSIZE=3120] [RECFM=FB]
                          [STATS=YES|NO] [FROM=node.user] [TO=node.user]
                          [ID=userid]

  source  either
          - a directory of members, one file each, as xmiread writes
            them: member.txt is a text member (one line per record),
            member.bin a member of raw records (xmiread BIN=YES), for
            members such as object decks that hold bytes a text line
            cannot (CR, LF).  In $DIRLIST.txt, each line that ends
            "alias of MAIN" (as xmiread writes them) makes the name it
            starts with an alias of member MAIN, with MAIN's directory
            user data; its other lines, and any other file, are skipped.
            Each line is encoded with CP= and padded with blanks to
            LRECL; a line too long, or with a character the code page
            lacks, is reported and the member is not written.  Each
            member gets ISPF statistics (version 01.00, today's date,
            its line count, ID= as the user ID), or none with STATS=NO.
            RECFM= F or FB only.
          - an XMIT file of a PDS (as xmiread reads), or an AWS virtual
            tape with FILE=n: the file (for an XMIT file, the one
            IEBCOPY unload in it, or file n of the transmission with
            FILE=n) must be an IEBCOPY unload; its records are wrapped
            unchanged, so the directory, statistics and user data are
            kept as they are.
  ADD=    with an XMIT file or a tape, a directory of members (as above)
          to add to its unload.  The unload is then rebuilt (layout B), keeping
          each original member's records and directory user data (ISPF
          statistics, IEBUPDTX SSI and TIMES ...) as they were; the added
          members get statistics as above, or none with STATS=NO.  The
          unload's RECFM must be F, FB, or U in WYLBUR edit format (no load
          modules), with no keys or notes.  Into a WYLBUR unload, each
          member.txt is encoded, numbered from member.wylnum if there is
          one, else 1, 2, 3 ..., in blocks up to the unload's BLKSIZE;
          .bin members are refused there.  The unload's
          aliases are kept, pointing to their members; the directory's
          $DIRLIST.txt can add more, as above.  An added member whose
          name is already in the unload is not written.
  DSN=    the data set name recorded in the file (INMDSNAM); RECEIVE
          offers it as the default name.  Default: for an XMIT file,
          the name it was sent with; else the source's name up to its
          first dot.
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
     file, the last record ending with the directory's end-of-file
     block (12 bytes of zeros); then each member's blocks, one to a
     record, ended by a block with DL=0.  Block addresses follow the 3390 track capacity
     (1729 cells of 34 bytes; a block takes 10 cells, plus 9 + key
     cells for a key, plus 9 + data cells), so the TTRs in the
     directory match the blocks.
"""
import datetime, os, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import xmiread as X                                 # noqa: E402
from toolutil import split_options                  # noqa: E402
import wylbur as W                                  # noqa: E402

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

class XmiwriteError(Exception):
    """Raised by xmit (through from_dir, from_tape and tape_members) when
    it cannot make the file; str(e) is one of

        src is not a directory, an XMIT file or an AWS tape
        src is an AWS tape, and FILE= is not given
        RECFM=x is not F or FB
        BLKSIZE=b is not a multiple of LRECL=l
        BLKSIZE=b is over 32760
        FILE=x is not a whole number
        path has no file n: its files are 1-k
        path holds no IEBCOPY unload
        path holds k unloads (files a, b), and FILE= is not given
        where is not an IEBCOPY unload
        ADD=: where has RECFM=r, not F, FB or U
        ADD=: member name in where is a load module
        ADD=: member name in where is not WYLBUR edit format
        ADD=: where has keys (KEYLEN=k)
        ADD=: member name in where has notes
        ADD=: alias name in where has TTR tttttt, and no member has
              that TTR
        the member at TTR tttttt in where is not in the directory
        the directory of where has j members, the unload m

    where names the unload: 'tape file n of path', 'file n of path' (an
    XMIT file with more than one file), or path.

    The command prints it after 'xmiwrite: ' and ends with return code 1.
    xmit also passes through XmireadError from xmiread, and OSError for
    a file that cannot be read; the command reports that as
    'xmiwrite: cannot open path'."""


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

def unload(members, recfm, lrecl, blksize, userid, aliases=()):
    """IEBCOPY unload records for [(name8, [records], user data)], sorted.
    User data None means ISPF statistics made now (layout B).  aliases:
    [(alias8, main8, user data)], each main one of the members; user
    data None means the main member's."""
    now = datetime.datetime.now()
    trk = Track()
    def stats(n):
        return (bytes([1, 0, 0, int(f'{now.second:02d}', 16)]) + pdate(now) + pdate(now)
                + bytes.fromhex(f'{now.hour:02d}{now.minute:02d}')
                + struct.pack('>HHH', min(n, 65535), min(n, 65535), 0) + userid)
    uds = [stats(len(recs)) if ud is None else ud for _, recs, ud in members]
    mud = {m[0]: ud for m, ud in zip(members, uds)}
    # the directory: members and aliases in name order; an alias entry
    # has the X'80' bit and its main member's TTR
    entries = sorted([(m[0], None, ud) for m, ud in zip(members, uds)]
                     + [(a, m, mud[m] if ud is None else ud) for a, m, ud in aliases],
                     key=lambda e: e[0])
    # directory blocks hold up to 254 bytes of entries (12 + user data
    # each), the end entry included; the sizes do not depend on the TTRs
    groups, cur, used = [], [], 0
    for i, ud in enumerate([e[2] for e in entries] + [b'']):
        size = 12 + len(ud)
        if used + size > 254:
            groups.append(cur)
            cur, used = [], 0
        cur.append(i)
        used += size
    groups.append(cur)
    ndir = len(groups)
    dir_addr = [trk.place(8, 256) for _ in range(ndir)]
    data = []
    ttrs = {}
    per = 1 if recfm & 0xC0 == 0xC0 else blksize // lrecl     # RECFM=U: blocks
    for name, recs, _ in members:
        first = None
        for i in range(0, max(len(recs), 1), per):
            blk = b''.join(recs[i:i + per])
            if not blk:
                break
            cc, hh, r, ttr = trk.place(0, len(blk))
            first = first if first is not None else ttr
            data.append(struct.pack('>BBHHHBBH', 0, 0, 0, cc, hh, r, 0, len(blk)) + blk)
        cc, hh, r, ttr = trk.place(0, 0)
        first = first if first is not None else ttr
        data.append(struct.pack('>BBHHHBBH', 0, 0, 0, cc, hh, r, 0, 0))
        ttrs[name] = first
    ents = [name + num(ttrs[main or name], 3)
            + bytes([(0x80 if main else 0) | len(ud) // 2]) + ud
            for name, main, ud in entries]
    ents.append(b'\xff' * 8 + bytes(4))            # a full entry, as IEBCOPY writes
    # directory blocks: key = last name in the block
    dblocks = []
    for g in groups:
        chunk = [ents[i] for i in g]
        body = b''.join(chunk)
        key = chunk[-1][:8] if chunk else b'\xff' * 8
        blk = (num(len(body) + 2, 2) + body).ljust(256, b'\0')
        dblocks.append(bytes(12)[:9] + bytes([8]) + num(256, 2) + key + blk)
    dirrecs = [b''.join(dblocks[i:i + 11]) for i in range(0, len(dblocks), 11)]
    dirrecs[-1] += bytes(12)          # the directory's EOF: a zero prefix, DL=0,
                                      # at the end of the last directory record
                                      # (as in CBT Tape Files 860 and 861)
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

def read_dir(path, lrecl, cpenc, stats, wyl=None):
    """Members of a directory: [(name8, [records], user data)], failures.
    User data None asks unload() for ISPF statistics; b'' is none.  With
    wyl, a dict LIMIT and FORM (for wylbur.encode), the members are for
    a WYLBUR edit format (RECFM=U) unload: each member.txt is encoded,
    numbered from member.wylnum if there is one (as xmiread and fdrread
    write it), else 1, 2, 3 ...; its records are the blocks, and its user
    data is none, as WYLBUR writes them."""
    ud = None if stats and not wyl else b''
    members, failed = [], 0
    fns = [fn for fn in sorted(os.listdir(path))
           if fn[-4:] in ('.txt', '.bin') and fn != '$DIRLIST.txt']
    stems = [fn[:-4] for fn in fns]
    both = {s for s in stems if stems.count(s) > 1}
    for s in sorted(both):
        print(f'xmiwrite: member {s} not written: both {s}.txt and '
              f'{s}.bin exist', file=sys.stderr)
        failed += 1
    for fn in fns:
        name = fn[:-4]
        why = None
        if name in both:
            continue
        try:
            ename = enc(name, cpenc)
        except KeyError as k:
            ename, why = b'', f'its name has {k.args[0]!r}, not in the code page'
        if not why and not 1 <= len(ename) <= 8:
            why = f'its name has {len(ename)} characters'
        recs = []
        if not why and fn.endswith('.bin') and wyl:
            why = 'its .bin file has no block boundaries, which RECFM=U needs'
        elif not why and fn.endswith('.bin'):      # raw records, as BIN=YES writes
            raw = open(os.path.join(path, fn), 'rb').read()
            if len(raw) % lrecl:
                why = f'its length, {len(raw)}, is not a multiple of LRECL={lrecl}'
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
                    if wyl:
                        recs.append(b)
                        continue
                    if len(b) > lrecl:
                        why = f'line {n} has {len(b)} bytes, more than LRECL={lrecl}'
                        break
                    recs.append(b.ljust(lrecl, enc(' ', cpenc)))
            if not why and wyl:
                recs, why = wylbur_blocks(os.path.join(path, name), recs, wyl)
        if why:
            print(f'xmiwrite: member {name} not written: {why}', file=sys.stderr)
            failed += 1
            continue
        members.append((ename.ljust(8, enc(' ', cpenc)), recs, ud))
    return members, failed

def wylbur_blocks(stem, lines, wyl):
    """WYLBUR blocks for a member's lines (EBCDIC), numbered from
    stem.wylnum if there is one: (blocks, None), or ([], why not)."""
    nums = [1000 * i for i in range(1, len(lines) + 1)]
    if os.path.isfile(stem + '.wylnum'):
        with open(stem + '.wylnum', encoding='utf-8') as f:
            got = [ln.strip() for ln in f if ln.strip()]
        base = os.path.basename(stem)
        if len(got) != len(lines):
            return [], (f'{base}.wylnum has {len(got)} numbers, '
                        f'{base}.txt {len(lines)} lines')
        nums = [W.parse(s) for s in got]
        if None in nums:
            i = nums.index(None)
            return [], f'line {i + 1} of {base}.wylnum, {got[i]!r}, is not a line number'
    try:
        return W.encode(list(zip(nums, lines)), wyl['LIMIT'], wyl['FORM']), None
    except W.WylburError as e:
        return [], str(e)

def read_aliases(path, cpenc):
    """The aliases in a directory's $DIRLIST.txt, as xmiread writes it:
    each line that ends "  alias of MAIN" makes its first word an alias
    of MAIN.  [(alias8, main8, None)], failures."""
    fn = os.path.join(path, '$DIRLIST.txt')
    if not os.path.isfile(fn):
        return [], 0
    out, failed = [], 0
    blank = enc(' ', cpenc)
    with open(fn, encoding='utf-8') as f:
        for ln in f:
            ln = ln.rstrip('\r\n')
            if '  alias of ' not in ln or not ln.split():
                continue
            name = ln.split()[0]
            main = ln.rsplit('  alias of ', 1)[1].strip()
            why = None
            if main == '?':
                why = '$DIRLIST.txt gives its member as ?'
            else:
                for what, s in (('its name', name), (f'its member {main}', main)):
                    try:
                        b = enc(s, cpenc)
                    except KeyError as k:
                        why = f'{what} has {k.args[0]!r}, not in the code page'
                        break
                    if not 1 <= len(b) <= 8:
                        why = f'{what} has {len(b)} characters'
                        break
            if why:
                print(f'xmiwrite: alias {name} not written: {why}', file=sys.stderr)
                failed += 1
                continue
            ea, em = enc(name, cpenc), enc(main, cpenc)
            out.append((ea.ljust(8, blank), em.ljust(8, blank), None))
    return out, failed

def check_aliases(aliases, members, cp):
    """The aliases whose main member is written and whose name is not a
    member's or another alias's; failures."""
    names = {m[0] for m in members}
    out, failed, seen = [], 0, set()
    show = lambda b: X.decode(b, cp).rstrip(' ')
    for a, m, ud in aliases:
        why = None
        if m not in names:
            why = f'its member {show(m)} is not written'
        elif a in names:
            why = 'a member has the same name'
        elif a in seen:
            why = 'another alias has the same name'
        if why:
            print(f'xmiwrite: alias {show(a)} not written: {why}', file=sys.stderr)
            failed += 1
            continue
        seen.add(a)
        out.append((a, m, ud))
    return out, failed

def from_dir(path, opts, cpenc, cp):
    lrecl, blksize = int(opts['LRECL']), int(opts['BLKSIZE'])
    recfm = {'F': 0x80, 'FB': 0x90}.get(opts['RECFM'].upper())
    if recfm is None:
        raise XmiwriteError(f"RECFM={opts['RECFM']} is not F or FB")
    if blksize % lrecl:
        raise XmiwriteError(f'BLKSIZE={blksize} is not a multiple of LRECL={lrecl}')
    if blksize > 32760:
        raise XmiwriteError(f'BLKSIZE={blksize} is over 32760')
    if recfm == 0x80:
        blksize = lrecl
    members, failed = read_dir(path, lrecl, cpenc, opts['STATS'].upper() != 'NO')
    members.sort(key=lambda m: m[0])
    aliases, f1 = read_aliases(path, cpenc)
    aliases, f2 = check_aliases(aliases, members, cp)
    failed += f1 + f2
    userid = enc(opts['ID'].upper()[:8], cpenc).ljust(10, enc(' ', cpenc))   # 8 + 2 blanks
    recs, ndir = unload(members, recfm, lrecl, blksize, userid, aliases)
    return recs, dict(recfm=recfm, lrecl=lrecl, blksize=blksize, dir=ndir), failed

def tape_members(recs, r1, cp, where):
    """The members of an F/FB unload: [(name8, [records], user data)],
    and its aliases: [(alias8, main8, user data)].  where names the
    unload in messages, e.g. 'tape file 1 of x.aws'."""
    ext = X.extents(recs[1])
    blocks = X.blocks_of(recs[r1['hdrs']:])
    ents, k = X.directory(blocks, '\0' * 256)
    tc = r1['trkcyl']

    def ttr_of(h):                                 # as in xmiread's do_pds
        m = h[1]
        cc, hh = struct.unpack('>HH', h[4:8])
        scc, shh, _ = ext[m]
        trk = sum(e[2] for e in ext[:m]) + (cc * tc + hh) - (scc * tc + shh)
        return (trk << 8) | h[8]

    def name(e):
        return X.decode(e['ebcdic'], cp).rstrip(' ')

    is_u = r1['recfm'] & 0xC0 == 0xC0
    for e in ents:
        if is_u and not e['alias'] and W.load_module(e['ud'], e['notes']):
            raise XmiwriteError(f'ADD=: member {name(e)} in {where} is a load module')
        if e['notes']:
            raise XmiwriteError(f'ADD=: member {name(e)} in {where} has notes')
    byttr = {e['ttr']: e for e in ents if not e['alias']}
    aliases = []
    for e in ents:
        if e['alias']:
            if e['ttr'] not in byttr:
                raise XmiwriteError(f"ADD=: alias {name(e)} in {where} has TTR "
                                    f"{e['ttr']:06X}, and no member has that TTR")
            aliases.append((e['ebcdic'], byttr[e['ttr']]['ebcdic'], e['ud']))
    data = blocks[k:]
    # skip the EOF after the directory, but not an empty member's EOF
    while data and len(data[0][2]) == 0 and ttr_of(data[0][0]) not in byttr:
        data = data[1:]
    L = r1['lrecl']
    out, cur = [], None
    for h, _, d in data:
        if cur is None:
            cur = [ttr_of(h), []]
        if len(d) == 0:
            e = byttr.get(cur[0])
            if e is None:
                raise XmiwriteError(f'the member at TTR {cur[0]:06X} in {where} is not in the directory')
            recs_m = (cur[1] if is_u else
                      [b[i:i + L] for b in cur[1] for i in range(0, len(b), L)])
            out.append((e['ebcdic'], recs_m, e['ud']))
            cur = None
        else:
            cur[1].append(d)
    if len(out) != len(byttr):
        raise XmiwriteError(f'the directory of {where} has {len(byttr)} members, the unload {len(out)}')
    return out, aliases

def file_number(opts, count, path):
    """FILE= as a number from 1 to count (the files in path)."""
    try:
        n = int(opts['FILE'])
    except ValueError:
        raise XmiwriteError(f"FILE={opts['FILE']} is not a whole number") from None
    if not 1 <= n <= count:
        raise XmiwriteError(f'{path} has no file {n}: its files are 1-{count}')
    return n

def from_tape(data, path, opts, cp):
    """The unload in tape file FILE= of an AWS tape (its contents data,
    from path): see from_unload."""
    _, tf = X.tape_files(data, cp)
    n = file_number(opts, len(tf), path)
    h1, h2, blocks = tf[n - 1]
    return from_unload(X.tape_records(blocks, X.label_r1(h2)),
                       f'tape file {n} of {path}', opts, cp)

def from_xmitfile(data, path, opts, cp):
    """The unload in an XMIT file (its contents data, from path): file
    FILE= of the transmission, or the only unload in it.  See
    from_unload; also returns the data set name sent, or ''."""
    fl = X.files(data, cp)
    if opts['FILE']:
        n = file_number(opts, len(fl), path)
    else:
        pds = [i + 1 for i, (a, r) in enumerate(fl) if r and X.copyr1(r[0])]
        if not pds:
            raise XmiwriteError(f'{path} holds no IEBCOPY unload')
        if len(pds) > 1:
            raise XmiwriteError(f"{path} holds {len(pds)} unloads (files "
                                f"{', '.join(map(str, pds))}), and FILE= is not given")
        n = pds[0]
    attrs, recs = fl[n - 1]
    where = path if len(fl) == 1 else f'file {n} of {path}'
    dsn = '.'.join(X.decode(q, cp) for q in attrs.get(KEYS['INMDSNAM'], []))
    return from_unload(recs, where, opts, cp) + (dsn,)

def wylbur_of(members, r1, where, cp):
    """For ADD= to a RECFM=U unload: its members must be WYLBUR edit
    format.  Returns wylbur.encode's block limit (the unload's BLKSIZE,
    DCBBLKSI) and number form (halfword pairs if a member uses them), as
    a dict LIMIT, FORM."""
    form = 'F'
    for name, blocks, _ in members:
        w = W.decode(blocks)
        if w is None:
            raise XmiwriteError(f"ADD=: member {X.decode(name, cp).rstrip(' ')} "
                                f'in {where} is not WYLBUR edit format')
        if W.form([n for n, _ in w]) == 'H':
            form = 'H'
    return dict(LIMIT=r1['blksize'], FORM=form)

def from_unload(recs, where, opts, cp):
    """An IEBCOPY unload's records, with ADD='s members and aliases
    added if ADD= is given; where names the unload in messages (e.g.
    'tape file 1 of x.aws').  Returns (records, attributes, members not
    written)."""
    r1 = X.copyr1(recs[0]) if recs else None
    if not r1:
        raise XmiwriteError(f'{where} is not an IEBCOPY unload')
    if opts['ADD']:
        is_u = r1['recfm'] & 0xC0 == 0xC0
        if r1['recfm'] & 0xC0 != 0x80 and not is_u:
            raise XmiwriteError(f"ADD=: {where} has RECFM={X.recfm_str(r1['recfm'])}, not F, FB or U")
        if r1['keyl']:
            raise XmiwriteError(f"ADD=: {where} has keys (KEYLEN={r1['keyl']})")
        cpenc = {ch: i for i, ch in enumerate(cp) if ch != '�'}
        members, aliases = tape_members(recs, r1, cp, where)
        wyl = None
        if is_u:
            wyl = wylbur_of(members, r1, where, cp)
        added, failed = read_dir(opts['ADD'], r1['lrecl'], cpenc,
                                 opts['STATS'].upper() != 'NO', wyl)
        have = {m[0] for m in members} | {a[0] for a in aliases}
        for m in added:
            if m[0] in have:
                print(f"xmiwrite: member {X.decode(m[0], cp).rstrip(' ')} not written: "
                      'the unload already has it', file=sys.stderr)
                failed += 1
            else:
                members.append(m)
        members.sort(key=lambda m: m[0])
        new, f1 = read_aliases(opts['ADD'], cpenc)
        aliases, f2 = check_aliases(aliases + new, members, cp)
        failed += f1 + f2
        userid = enc(opts['ID'].upper()[:8], cpenc).ljust(10, enc(' ', cpenc))
        blksize = r1['blksize'] if r1['recfm'] & 0x10 or is_u else r1['lrecl']
        recs, ndir = unload(members, r1['recfm'], r1['lrecl'], blksize, userid, aliases)
        return recs, dict(recfm=r1['recfm'], lrecl=r1['lrecl'], blksize=blksize,
                          dir=ndir), failed
    blks = X.blocks_of(recs[r1['hdrs']:])
    ndir = sum(1 for h, k, d in blks if len(k) == 8 and len(d) == 256)
    return recs, dict(recfm=r1['recfm'], lrecl=r1['lrecl'], blksize=r1['blksize'], dir=ndir), 0

def xmit(src, opts, cp):
    """The XMIT file (bytes) for source src: a directory, an XMIT file
    of a PDS, or an AWS tape with opts['FILE']; opts holds the command's
    NAME= options.  The data set name is DSN=, else the one an XMIT
    source was sent with, else src's file name up to its first dot.  Returns (file,
    number of members not written).  Raises XmiwriteError if it cannot
    make the file."""
    cpenc = {ch: i for i, ch in enumerate(cp) if ch != '�'}
    sent = ''
    if os.path.isdir(src):
        recs, attrs, failed = from_dir(src, opts, cpenc, cp)
    else:
        data = open(src, 'rb').read()
        if X.is_aws(data):
            if not opts['FILE']:
                raise XmiwriteError(f'{src} is an AWS tape, and FILE= is not given')
            recs, attrs, failed = from_tape(data, src, opts, cp)
        elif X.decode(data[2:8], cp) == 'INMR01':
            recs, attrs, failed, sent = from_xmitfile(data, src, opts, cp)
        else:
            raise XmiwriteError(f'{src} is not a directory, an XMIT file or an AWS tape')
    dsn = (opts['DSN'] or sent
           or os.path.basename(os.path.normpath(src)).split('.')[0])
    size = sum(len(r) for r in recs)
    ctl = control(cpenc, opts, dsn, attrs, size)
    return netdata(ctl, recs, cpenc), failed

def main(argv):
    """The command, and only a wrapper for xmit."""
    opts = {'DSN': '', 'FILE': '', 'ADD': '', 'STATS': 'YES', 'CP': '037',
            'LRECL': '80', 'BLKSIZE': '3120', 'RECFM': 'FB', 'FROM': 'NODE.USER', 'TO': 'NODE.USER', 'ID': ''}
    pos = split_options(argv, opts)
    if len(pos) != 2:
        sys.exit(__doc__.split('\n\n')[2])
    src, out = pos
    try:
        cp = X.load_codepage(opts['CP'])
        data, failed = xmit(src, opts, cp)
    except X.XmireadError as e:
        sys.exit(f'xmiread: {e}')
    except XmiwriteError as e:
        sys.exit(f'xmiwrite: {e}')
    except OSError as e:
        sys.exit(f'xmiwrite: cannot open {e.filename}')
    try:
        with open(out, 'wb') as f:
            f.write(data)
    except OSError:
        sys.exit(f'xmiwrite: cannot open {out}')
    sys.exit(1 if failed else 0)

if __name__ == '__main__':
    main(sys.argv[1:])
