"""xmiread.py -- extract a TSO XMIT (NETDATA) file to a directory.

Written by Claude (Opus 5.5), 2026-12-03, for Shmuel (Seymour J.) Metz.
Parallel version: xmiread.rex (ooRexx).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).

usage: python xmiread.py file outdir [CP=nnn|file]
                                     [SEQ=NO|YES|ISPF] [BIN=NO|YES]

  file  a TSO XMIT file, or an AWS virtual tape (the Hercules format; see
        layout 9).  A tape's files go to outdir/file1, file2, ... in tape
        order, and its labels are listed in outdir/$TAPE.txt.  A tape file
        that is an IEBCOPY unload is extracted as a PDS; any other is
        written as SEQ.txt (SEQ.bin with BIN=YES).  A file with no labels
        (an NL tape) is read as RECFM=U, one block per record.

  CP=   EBCDIC code page: a CCSID whose table (cpNNN.txt or cpNNN.ucm)
        is in the xmiread-codepages directory next to this program, or a
        path to a table file.  Default 037.  Supplied: 037 273 277 278 280
        284 285 297 500 871 (IBM's national Latin-1 EBCDIC code pages),
        1140-1149 (the same with the euro), 424 870 875 1025 1026 (Hebrew,
        Latin-2, Greek, Cyrillic, Turkish) and 1047 (z/OS UNIX); all are
        generated from ICU's mapping files by xmiread-codepages/mkcp.rex.
  SEQ=  NO (default): records are written as they are.
        YES: sequence numbers as TSO EDIT defines them -- the last 8
        columns of an F record, the first 8 after the RDW of a V record --
        are taken out of the record and shown on the left of the line,
        followed by a blank: all 8 digits.
        ISPF: the same, as ISPF defines them: the 6-digit line number,
        with the 2-digit change level discarded.
        A member is treated as numbered only if every record has 8 digits
        in that field; otherwise it is written as with SEQ=NO.  V records
        with A or M control are not split.
  BIN=  YES: write every member as NAME.bin (raw records, no RDWs);
        SEQ= does not apply.

Output
  NAME.txt      a text member, UTF-8, one record per line.  Trailing blanks
                are removed from F records and kept in V records.  ASA
                control (RECFM A) stays as the first character; machine
                control (RECFM M) is written as two hex digits and a blank.
  NAME.txt and  a RECFM=U member in WYLBUR edit format: the text, and its
  NAME.wylnum   WYLBUR line numbers (iiii.fff), one a line.
  NAME.bin      any other RECFM=U member, a load module (raw blocks), or
                any member with BIN=YES.
  $DIRLIST.txt  the data set attributes and every directory entry: SPF
                statistics, IEBUPDTX SSI and TIMES data, other user data in
                hex, and aliases with their main member.
  SEQ.txt       the records of a sequential (INMCOPY) data set.
  $TAPE.txt     for a tape: its VOL1 label and each file's HDR1 and HDR2
                labels.
Not handled: spanned records (VS, VBS) inside an XMIT file or a member.
Spanned records on a tape (an IEBCOPY unload is RECFM=VS) are joined.

=====================================================================
Record layouts.  Offsets are from 0, in bytes, in hex where marked X.

1. NETDATA segments -- z/OS TSO/E Customization, "Format of transmitted
   data":
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/tmdf.htm
     +0  length of the segment, including these 2 bytes (2-255)
     +1  flags: X'80' first segment of a record, X'40' last segment,
         X'20' control record, X'10' record number follows
     +2  data
   A logical record is the data of its segments, first through last.

2. Control records -- same manual, "Control record formats":
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/ikj2h2_Control_record_formats.htm
   Offsets here are within the logical record (segment header removed):
     +0  identifier, EBCDIC 'INMR01'..'INMR08'
     +6  INMR02 only: file number (4); its text units start at +10
     +6  other records: text units
   INMR01 header, INMR02 per-file utility record (one for each utility
   that processed the file: IEBCOPY for a PDS, then INMCOPY), INMR03 data
   control record (the file's data records follow it), INMR06 trailer.
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/inmr02.htm
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/ikj2h2_INMR03_--_data_control_record.htm

3. Text units -- "Text units and text unit pointer lists", "Types of text
   units":
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/tupls.htm
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.ikjb400/txunit.htm
     +0  key (2)    +2  number of length/data pairs (2)
     +4  length (2) +6  data, then the next length/data pair
   Keys used: X'003C' INMDSORG, X'0042' INMLRECL, X'0049' INMRECFM
   (first byte = DCB RECFM bits), X'1028' INMUTILN (utility name).

4. IEBCOPY unload control records -- z/OS DFSMSdfp Utilities, "Header
   records":
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.idau100/u1322.htm
   IBM's offsets include an 8-byte BDW and SDW that XMIT does not carry;
   the offsets below are IBM's minus 8.
   COPYR1:
     +0  flags: bits 0-1 B'00' PDS unload, B'01' PDSE unload
     +1  X'CA6D0F' (identifies COPYR1)
     +4  DS1DSORG (2)   +6  DS1BLKL (2)   +8  DS1LRECL (2)
     +A  DS1RECFM: X'80' F, X'40' V, X'C0' U, X'10' B, X'08' S,
         X'04' A, X'02' M
     +B  DS1KEYL  +C DS1OPTCD  +D DS1SMSFG  +E container block size (2)
     +10 device information from DEVTYPE with DEVTAB (20); within it,
         +A tracks per cylinder (2).  (Sub-layout from the DEVTYPE macro,
         z/OS DFSMSdfp Advanced Services; checked against 3390 data,
         which shows 15.)
     +24 number of header records (2); 0 means 2
   COPYR2:
     +0  last 16 bytes of the DEB basic section; +0 is DEBNMEXT, the
         number of extents
     +10 the first 16 DEB extent descriptions, 16 bytes each:
         +0 UCB address (4)  +4 BIN (2)  +6 start CC (2)  +8 start HH (2)
         +A end CC (2)  +C end HH (2)  +E tracks in the extent (2)
         (DEB DASD extent section, z/OS DFSMSdfp Advanced Services; no
         IBM page verified online, checked against the data.)

5. Unloaded blocks -- DFSMSdfp Utilities, "Member data records" (layout
   in its figures):
   https://www.ibm.com/docs/en/SSLTBW_2.2.0/com.ibm.zos.v2r2.idau100/u1327.htm
   Each data record after the header records holds one or more blocks:
     +0  F flags  +1 M extent number  +2 BB (2)  +4 CC (2)  +6 HH (2)
     +8  R  +9 KL key length  +A DL data length (2)
     +C  key (KL bytes), then data (DL bytes)
   The directory blocks come first; then each member's blocks, ended by a
   block with DL=0.  The TTR of a block is
     (tracks in extents 0..M-1 + CC*trk/cyl + HH - start CC*trk/cyl
      - start HH) * 256 + R

6. PDS directory blocks and entries -- z/OS DFSMS Using Data Sets, "PDS
   directory":
   https://www.ibm.com/docs/SSLTBW_2.1.0/com.ibm.zos.v2r1.idad400/pdsd.htm
   Block: key = last name in the block (8), data (256): +0 bytes used,
   counting these 2; then entries:
     +0  member name (8); X'FF'x8 ends the directory
     +8  TTR (3)
     +B  C: X'80' alias, X'60' number of user TTRs, X'1F' number of
         halfwords of user data
     +C  user data (0-62 bytes)

7. ISPF statistics in the user data.  No IBM manual page found; layout
   per IBM's sample REXX pdsdir.txt,
   https://public.dhe.ibm.com/eserver/zseries/zos/tools/pdsdir/pdsdir.txt
   and the xmi library's notes,
   https://xmi.readthedocs.io/en/stable/iebcopy.html
   30 bytes (15 halfwords), or 40 (20) with extended statistics:
     +0  version  +1 modification level  +2 flags (X'20' extended)
     +3  seconds (packed)  +4 created 0CYYDDDF  +8 changed 0CYYDDDF
         (C: 0 = 19xx, 1 = 20xx)
     +C  changed HHMM (packed)  +E size  +10 initial size
     +12 modified lines (2 each)  +14 user ID (8)
     +1C extended: size, initial size, modified lines (4 each)

8. IEBUPDTX user data -- IEBUPDOC, in CBT Tape File 957
   (https://www.cbttape.org/ftp/cbt/CBT957.zip), "System Status
   Information" and the TIMES option:
     4 bytes: SSI.  8 bytes: SSI, then TIMES as packed YYDDDHH+.
   The 8-byte order (SSI first) is inferred from the data.

9. AWS virtual tape (Hercules) -- Hercules documentation, "AWSTAPE
   format": https://sdl-hercules-390.github.io/html/hercload.html
   and the xmi library's notes, https://xmi.readthedocs.io/
   Each block, or each piece of a block, has a 6-byte header, little-
   endian unlike everything else here:
     +0  length of this piece (2)  +2 length of the previous piece (2)
     +4  flags: X'80' first piece of a block, X'40' tape mark,
         X'20' last piece of a block
     +5  flags (unused)
   then the piece's data.

10. IBM standard tape labels -- z/OS DFSMS Using Magnetic Tapes,
   "Standard data set label 1 (HDR1/EOV1/EOF1)" and "label 2
   (HDR2/EOV2/EOF2)":
   https://www.ibm.com/docs/en/zos/2.5.0?topic=labels-standard-data-set-label-1-hdr1eov1eof1
   https://www.ibm.com/docs/en/zos/2.5.0?topic=labels-standard-data-set-label-2-hdr2eov2eof2
   80-byte EBCDIC records in tape files of their own: VOL1 (+4 volume
   serial (6), +41 owner (10)); before each data file HDR1 and HDR2,
   after it EOF1 and EOF2.
   HDR1: +4 data set identifier, the last 17 characters of the name (17)
     +21 volume serial (6)  +27 volume sequence (4)  +31 file sequence (4)
     +41 creation date cYYDDD (6; c blank = 19xx, 0 = 20xx, 1 = 21xx)
     +54 block count (6)  +60 system code (13)
   HDR2: +4 RECFM F, V or U  +5 block length (5)  +10 record length (5)
     +17 job name (8), '/', step name (8)  +36 control character A, M or
     blank  +38 B blocked, S spanned, R both, or blank
   A V block starts with a 4-byte BDW; each record or segment with a
   4-byte SDW: +0 length, counting the SDW (2), +2 segment code in the
   low two bits: 0 whole record, 1 first, 2 last, 3 middle segment.
=====================================================================
"""
import codecs, datetime, os, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from toolutil import split_options                  # noqa: E402
import wylbur as W                                  # noqa: E402
# Lines end with the platform's line end, written explicitly (newline=''),
# so that a record holding an EBCDIC LF or CR byte is written as it is --
# the same bytes ooRexx LINEOUT writes.
NL = os.linesep
CPDIR = os.path.join(HERE, 'xmiread-codepages')

# ------------------------------------------------------------ code pages
# A code page table maps each EBCDIC byte to a Unicode code point.  Two
# formats are read, so a new code page is one file dropped into
# xmiread-codepages:
#   - unicode.org vendor mapping lines:  0xNN <white> 0xUUUU [# name]
#   - ICU .ucm lines:  <UXXXX> \xNN |f   (f = 0 round trip, 3 reverse
#     fallback; |1 lines map Unicode to EBCDIC only and are skipped)
# Bytes the table does not define decode to U+FFFD.

class XmireadError(Exception):
    """Raised by load_codepage when it finds no table for CP=; str(e) is

        no code page table for CP=spec (looked for path, path)

    The command prints it after 'xmiread: ' and ends with return code 1.
    Files that cannot be read or written raise OSError, passed through."""


def load_codepage(spec):
    """Return a 256-character decoding string for CP=spec.  Raises
    XmireadError if there is no table."""
    if any(ch in spec for ch in '/\\.'):
        paths = [spec]
    else:
        n = spec.lower()
        n = n[2:] if n.startswith('cp') else n
        n = (n.lstrip('0') or '0').rjust(3, '0')          # 37 -> 037
        paths = [os.path.join(CPDIR, f'cp{n}.txt'), os.path.join(CPDIR, f'cp{n}.ucm')]
    path = next((p for p in paths if os.path.exists(p)), None)
    if path is None:
        raise XmireadError(f'no code page table for CP={spec} (looked for {", ".join(paths)})')
    table = ['\ufffd'] * 256
    for ln in open(path, encoding='utf-8', errors='replace'):
        w = ln.split()
        if not w or w[0].startswith('#'):
            continue
        if w[0].lower().startswith('0x') and len(w) > 1 and w[1].lower().startswith('0x'):
            table[int(w[0], 16) & 0xFF] = chr(int(w[1], 16))       # unicode.org
        elif w[0].startswith('<U') and len(w) > 2 and w[2] in ('|0', '|3'):
            b = int(w[1][2:], 16)                                  # ICU: \xNN
            if table[b] == '\ufffd':
                table[b] = chr(int(w[0][2:-1], 16))
    return ''.join(table)

def decode(b, cp):
    """EBCDIC bytes -> str through the 256-character table cp."""
    return codecs.charmap_decode(b, 'replace', cp)[0]

# ------------------------------------------------------------ NETDATA
def segments(b):
    """Yield (is_control, logical_record) from the segment stream (layout 1)."""
    i = 0
    cur = b''
    ctl = False
    while i + 2 <= len(b):
        ln, fl = b[i], b[i + 1]
        if ln < 2:                       # not a valid segment: stop
            break
        seg = b[i + 2:i + ln]
        i += ln
        if fl & 0x80:                    # first segment starts a record
            cur = b''
            ctl = bool(fl & 0x20)
        cur += seg
        if fl & 0x40:                    # last segment ends it
            yield ctl, cur

def textunits(rec, cp):
    """Text units of a control record (layout 3) -> {key: [data, ...]}."""
    tu = {}
    p = 10 if decode(rec[:6], cp) == 'INMR02' else 6     # layout 2
    while p + 4 <= len(rec):
        key, num = struct.unpack('>HH', rec[p:p + 4])
        p += 4
        vals = []
        for _ in range(num):
            ln = struct.unpack('>H', rec[p:p + 2])[0]
            vals.append(rec[p + 2:p + 2 + ln])
            p += 2 + ln
        tu.setdefault(key, vals)
    return tu

INMDSORG, INMLRECL, INMRECFM, INMUTILN = 0x003C, 0x0042, 0x0049, 0x1028

def files(b, cp):
    """Split the transmission into its files: [(attrs, [data records])].

    attrs merges the text units of the INMR02 records and the INMR03
    record that precede the file's data."""
    out = []
    pending = {}
    cur = None
    for ctl, rec in segments(b):
        if ctl:
            name = decode(rec[:6], cp)
            if name in ('INMR02', 'INMR03'):
                for k, v in textunits(rec, cp).items():
                    pending.setdefault(k, v)
            if name == 'INMR03':         # data records of a new file follow
                cur = (pending, [])
                out.append(cur)
                pending = {}
        elif cur is not None:
            cur[1].append(rec)
    return out

def tu_num(v):
    return int.from_bytes(v[0], 'big') if v else 0

# ------------------------------------------------------------ AWS tapes
def is_aws(b):
    """True if b starts as an AWS tape does (layout 9).  In an XMIT file
    bytes 2-3 are EBCDIC 'IN' of INMR01, never a zero previous length."""
    if len(b) < 6:
        return False
    ln, prev = struct.unpack('<HH', b[:4])
    return prev == 0 and bool(b[4] & 0x40 or (b[4] & 0x80 and ln > 0))

def aws_blocks(b):
    """Yield the tape's blocks, and None for each tape mark (layout 9)."""
    i = 0
    cur = b''
    while i + 6 <= len(b):
        ln = struct.unpack('<H', b[i:i + 2])[0]
        fl = b[i + 4]
        i += 6
        if fl & 0x40:
            yield None
            continue
        if fl & 0x80:
            cur = b''
        cur += b[i:i + ln]
        i += ln
        if fl & 0x20:
            yield cur

LABELS = ('VOL', 'HDR', 'EOF', 'EOV', 'UVL', 'UHL', 'UTL')

def tape_files(b, cp):
    """Split a tape into its labels (list of str, in tape order) and its
    data files: [(HDR1 or None, HDR2 or None, [blocks])] (layout 10)."""
    groups, g = [], []
    for blk in aws_blocks(b):
        if blk is None:
            groups.append(g)
            g = []
        else:
            g.append(blk)
    if g:
        groups.append(g)
    labels, out = [], []
    hdr1 = hdr2 = None
    for g in groups:
        if not g:                      # two tape marks: end of the tape
            continue
        if all(len(x) == 80 and decode(x[:3], cp) in LABELS for x in g):
            for x in g:
                t = decode(x, cp)
                labels.append(t)
                if t[:4] == 'HDR1':
                    hdr1 = t
                elif t[:4] == 'HDR2':
                    hdr2 = t
            continue
        out.append((hdr1, hdr2, g))
        hdr1 = hdr2 = None
    return labels, out

def label_r1(hdr2):
    """RECFM, LRECL and block size from an HDR2 label (layout 10); with
    no label (NL), RECFM=U."""
    if hdr2 is None:
        return dict(recfm=0xC0, lrecl=0, blksize=0)
    bits = {'F': 0x80, 'V': 0x40}.get(hdr2[4], 0xC0)
    bits |= {'B': 0x10, 'S': 0x08, 'R': 0x18}.get(hdr2[38], 0)
    bits |= {'A': 0x04, 'M': 0x02}.get(hdr2[36], 0)
    def num(f):
        return int(f) if f.isdigit() else 0
    return dict(recfm=bits, lrecl=num(hdr2[10:15]), blksize=num(hdr2[5:10]))

def tape_records(blocks, r1):
    """Deblock a tape file; V segments are joined into whole records."""
    if r1['recfm'] & 0xC0 != 0x40:
        return [r for blk in blocks for r in records(blk, r1)]
    out, part = [], None
    for blk in blocks:
        p = 4                                      # skip the BDW
        while p + 4 <= len(blk):
            ln = struct.unpack('>H', blk[p:p + 2])[0]
            if ln < 4:
                break
            code = blk[p + 2] & 0x03
            seg = blk[p + 4:p + ln]
            p += ln
            if code == 0:                          # a whole record
                out.append(seg)
            elif code == 1:                        # first segment
                part = seg
            elif part is not None:                 # middle or last
                part += seg
                if code == 2:
                    out.append(part)
                    part = None
    return out

def cdate(f):
    """A label date cYYDDD -> 'yyyy-mm-dd'; anything else as it is."""
    c, yy, ddd = f[0], f[1:3], f[3:6]
    if c not in ' 012' or not (yy + ddd).isdigit() or not 1 <= int(ddd) <= 366:
        return f.strip()
    year = 1900 + (0 if c == ' ' else 100 * (int(c) + 1)) + int(yy)
    d = datetime.date(year, 1, 1) + datetime.timedelta(int(ddd) - 1)
    return f'{d:%Y-%m-%d}'

def do_tape(data, outdir, cp, binary, seq):
    labels, tf = tape_files(data, cp)
    os.makedirs(outdir, exist_ok=True)
    with open(os.path.join(outdir, '$TAPE.txt'), 'w', encoding='utf-8',
              newline='') as f:
        vol = [t for t in labels if t[:4] == 'VOL1']
        if vol:
            f.write(f'VOL1 volume={vol[0][4:10].rstrip()} '
                    f'owner={vol[0][41:51].rstrip()}' + NL)
        else:
            f.write('no labels (NL)' + NL)
        for n, (h1, h2, blocks) in enumerate(tf, 1):
            ln = f'file{n}:'
            if h1:
                ln += (f' {h1[4:21].strip()} file sequence {int(h1[31:35]) if h1[31:35].isdigit() else h1[31:35]}'
                       f' created {cdate(h1[41:47])} system {h1[60:73].strip()}')
            if h2:
                r1 = label_r1(h2)
                ln += (f' RECFM={recfm_str(r1["recfm"])} LRECL={r1["lrecl"]}'
                       f' BLKSIZE={r1["blksize"]} job/step {h2[17:34].strip()}')
            f.write(ln + f' blocks {len(blocks)}' + NL)
    failed = 0
    for n, (h1, h2, blocks) in enumerate(tf, 1):
        od = os.path.join(outdir, f'file{n}')
        r1 = label_r1(h2)
        recs = tape_records(blocks, r1)
        if recs and copyr1(recs[0]):
            failed += do_pds(recs, od, cp, binary, seq)
        elif recs:
            do_seq(r1, recs, od, cp, binary, seq)
    return failed

# ------------------------------------------------------------ IEBCOPY
def recfm_str(r):
    """DS1RECFM bits (layout 4) -> 'FB', 'VBA', 'U', ..."""
    s = 'U' if r & 0xC0 == 0xC0 else 'F' if r & 0x80 else 'V' if r & 0x40 else '?'
    for bit, ch in ((0x10, 'B'), (0x08, 'S'), (0x04, 'A'), (0x02, 'M')):
        if r & bit:
            s += ch
    return s

def copyr1(rec):
    """Parse COPYR1 (layout 4); None if rec is not one."""
    if len(rec) < 38 or rec[1:4] != b'\xca\x6d\x0f':
        return None
    dsorg, blksize, lrecl = struct.unpack('>HHH', rec[4:10])
    return dict(pdse=(rec[0] & 0xC0) == 0x40, dsorg=dsorg, blksize=blksize,
                lrecl=lrecl, recfm=rec[10], keyl=rec[11],
                trkcyl=struct.unpack('>H', rec[26:28])[0],
                hdrs=struct.unpack('>H', rec[36:38])[0] or 2)

def extents(rec2):
    """DEB extents from COPYR2 (layout 4): [(start CC, start HH, tracks)]."""
    ext = []
    for e in range(rec2[0]):                       # DEBNMEXT
        x = rec2[16 + 16 * e:32 + 16 * e]
        if len(x) < 16:
            break
        scc, shh, _ecc, _ehh, ntrk = struct.unpack('>HHHHH', x[6:16])
        ext.append((scc, shh, ntrk))
    return ext

def blocks_of(recs):
    """Unload data records -> [(prefix12, key, data)] (layout 5)."""
    out = []
    for r in recs:
        j = 0
        while j + 12 <= len(r):
            kl = r[j + 9]
            dl = struct.unpack('>H', r[j + 10:j + 12])[0]
            out.append((r[j:j + 12], r[j + 12:j + 12 + kl],
                        r[j + 12 + kl:j + 12 + kl + dl]))
            j += 12 + kl + dl
    return out

def directory(blocks, cp):
    """Directory entries (layout 6) and the index of the block after them."""
    ents = []
    k = 0
    while k < len(blocks):
        _, _, d = blocks[k]
        k += 1
        if len(d) < 2:
            continue
        used = struct.unpack('>H', d[:2])[0]
        p = 2
        while p + 12 <= used:
            nm = d[p:p + 8]
            if nm == b'\xff' * 8:                  # end of directory
                return ents, k
            c = d[p + 11]
            ln = (c & 0x1F) * 2
            ents.append(dict(name=decode(nm, cp).rstrip(' '),
                             ebcdic=nm,
                             ttr=int.from_bytes(d[p + 8:p + 11], 'big'),
                             alias=bool(c & 0x80), notes=(c >> 5) & 3,
                             ud=d[p + 12:p + 12 + ln]))
            p += 12 + ln
    return ents, k

# ------------------------------------------------------------ user data
def packed(bb):
    """Packed decimal bytes -> digit string, sign nibble dropped."""
    s = bb.hex()
    return s[:-1] if s and s[-1] in 'abcdef' else s

def julian(bb):
    """0CYYDDDF (layout 7) -> date, or None if not a valid date."""
    s = packed(bb).rjust(6, '0')
    try:
        c, yy, ddd = int(s[-6]), int(s[-5:-3]), int(s[-3:])
        if not 1 <= ddd <= 366:
            return None
        return datetime.date(1900 + 100 * c + yy, 1, 1) + datetime.timedelta(ddd - 1)
    except ValueError:
        return None

def spfstats(ud, cp):
    """ISPF statistics (layout 7) -> dict, or None if ud is not that."""
    if len(ud) not in (30, 40):
        return None
    cre, chg = julian(ud[4:8]), julian(ud[8:12])
    if cre is None or chg is None:
        return None
    hhmm = packed(ud[12:14]).rjust(4, '0')
    sec = packed(ud[3:4]).rjust(2, '0')
    size, init, mod = (struct.unpack('>III', ud[28:40])  # extended statistics
                       if ud[2] & 0x20 and len(ud) == 40
                       else struct.unpack('>HHH', ud[14:20]))
    return dict(vv=ud[0], mm=ud[1], created=cre, changed=chg,
                time=f'{hhmm[:2]}:{hhmm[2:]}:{sec}', size=size, init=init,
                mod=mod, user=decode(ud[20:28], cp).strip(' '))

def updtx(ud):
    """IEBUPDTX SSI and TIMES (layout 8) -> text, or None."""
    if len(ud) == 4:
        return f'SSI={ud.hex().upper()}'
    if len(ud) == 8:
        t = ud[4:].hex()                           # YYDDDHHs
        if t[-1] in 'cf' and t[:-1].isdigit():
            yy, ddd, hh = int(t[0:2]), int(t[2:5]), int(t[5:7])
            if 1 <= ddd <= 366 and hh < 24:
                # TIMES has no century digit: years 60-99 are 19xx.
                year = 1900 + yy + (100 if yy < 60 else 0)
                d = datetime.date(year, 1, 1) + datetime.timedelta(ddd - 1)
                return f'SSI={ud[:4].hex().upper()} TIMES={d:%Y-%m-%d} {hh:02d}h'
    return None

# ------------------------------------------------------------ records
def records(block, r1):
    """Deblock one physical block into logical records."""
    fmt = r1['recfm']
    if fmt & 0xC0 == 0xC0:                         # U: the block is the record
        return [block]
    if fmt & 0x80:                                 # F: fixed slices
        L = r1['lrecl'] or len(block)
        return [block[x:x + L] for x in range(0, len(block), L)]
    out = []                                # V: skip the BDW, then
    p = 4
    while p + 4 <= len(block):                     # RDW-prefixed records
        ln = struct.unpack('>H', block[p:p + 2])[0]
        if ln < 4:
            break
        out.append(block[p + 4:p + ln])
        p += ln
    return out

def split_seq(recs, r1, seq):
    """SEQ=YES or ISPF: take the sequence field out of each record.

    The field is the last 8 columns of an F record and the first 8 bytes
    after the RDW of a V record (TSO EDIT and ISPF standard numbering);
    records here no longer carry their RDWs, so for V it is r[:8].  SEQ=YES keeps all 8
    digits, as TSO EDIT numbers lines; SEQ=ISPF keeps the first 6, ISPF's
    line number, and discards the 2-digit change level.  A member is
    treated as numbered only if every record has 8 digits there; otherwise
    (and for SEQ=NO, and V records with A or M control) it is returned
    unchanged with no numbers.  Returns (numbers or None, records)."""
    fmt = r1['recfm']
    def digits(f):
        return len(f) == 8 and all(0xF0 <= x <= 0xF9 for x in f)
    if seq == 'NO' or not recs:
        return None, recs
    if fmt & 0x80:                                 # F: last 8 columns
        fields = [r[-8:] for r in recs]
        rest = [r[:-8] for r in recs]
    elif fmt & 0x40 and not fmt & 0x06:            # V without A/M: first 8 after RDW
        fields = [r[:8] for r in recs]
        rest = [r[8:] for r in recs]
    else:
        return None, recs
    if not all(digits(f) for f in fields):
        return None, recs
    keep = 8 if seq == 'YES' else 6
    # EBCDIC digits X'F0'-X'F9' -> '0'-'9' (the same in every supplied code page)
    nums = [''.join(chr(x - 0xF0 + 0x30) for x in f[:keep]) for f in fields]
    return nums, rest

def write_text(path, recs, r1, cp, seq):
    """Write records as UTF-8 lines; with SEQ=YES or ISPF, each line starts
    with its sequence number and a blank."""
    nums, recs = split_seq(recs, r1, seq)
    with open(path, 'w', encoding='utf-8', newline='') as f:
        for i, r in enumerate(recs):
            pre = nums[i] + ' ' if nums else ''
            f.write(pre + line(r, r1, cp) + NL)

def line(rec, r1, cp):
    """One record as a line of text (without the line end)."""
    fmt = r1['recfm']
    t = (f'{rec[0]:02X} ' + decode(rec[1:], cp)    # machine control byte
         if fmt & 0x02 and rec
         else decode(rec, cp))
    return t.rstrip(' ') if fmt & 0x80 else t

# Member names become file names unchanged: no character is replaced or
# dropped, so a file name always says which member it holds.  A name that
# cannot be a file name here as it is -- or whose file would be the same
# file as another member's, or as $DIRLIST.txt -- is reported and its
# member is not written.  Windows rules apply only on Windows (path
# separator \): the characters < > : " / \ | ? *, a final period, and the
# device names CON PRN AUX NUL COM1-9 LPT1-9; elsewhere only / is refused.
# Windows ignores case in file names, so there a name is compared with
# its ASCII letters upper-cased.
WINDOWS = os.sep == '\\'
BADCH = '<>:"/\\|?*' if WINDOWS else '/'
DEVICES = ['CON', 'PRN', 'AUX', 'NUL'] + [f'{d}{i}' for d in ('COM', 'LPT') for i in range(1, 10)]

def aupper(s):
    """s with its ASCII letters upper-cased (as Rexx UPPER does)."""
    return ''.join(c.upper() if c < '\x80' else c for c in s)

def file_name(name):
    """None if the member name can be a file name as it is; else why not."""
    if not name:
        return 'the name is blank'
    for i, ch in enumerate(name, 1):
        if ch == '\ufffd':
            return f'the code page has no character for byte {i} of the name'
        if ord(ch) < 0x20 or 0x7F <= ord(ch) <= 0x9F:
            return f'it holds the control character U+{ord(ch):04X}'
        if ch in BADCH:
            return f'it holds {ch}, which a file name here cannot'
    if WINDOWS and name.endswith('.'):
        return 'it ends in ., which Windows drops from a file name'
    if WINDOWS and aupper(name.split('.')[0]) in DEVICES:
        return f"Windows reserves the file name {name.split('.')[0]}"
    return None

# ------------------------------------------------------------ PDS
def do_pds(recs, outdir, cp, binary, seq):
    r1 = copyr1(recs[0])
    ext = extents(recs[1])
    blocks = blocks_of(recs[r1['hdrs']:])
    ents, k = directory(blocks, cp)
    tc = r1['trkcyl']

    def ttr_of(h):                                 # layout 5
        m = h[1]
        cc, hh = struct.unpack('>HH', h[4:8])
        r = h[8]
        if m >= len(ext) or not tc:
            return None
        scc, shh, _ = ext[m]
        trk = sum(e[2] for e in ext[:m]) + (cc * tc + hh) - (scc * tc + shh)
        return (trk << 8) | r

    # Skip the EOF after the directory, but not the EOF of an empty
    # member (a member with no data is just its EOF block).
    ttrs = {e['ttr'] for e in ents}
    data = blocks[k:]
    while data and len(data[0][2]) == 0 and ttr_of(data[0][0]) not in ttrs:
        data = data[1:]

    # Group the blocks into members; each member ends with a DL=0 block.
    members = []
    cur = None
    for h, _, d in data:
        if cur is None:
            cur = [ttr_of(h), []]
        if len(d) == 0:
            members.append(cur)
            cur = None
        else:
            cur[1].append(d)
    if cur and cur[1]:
        members.append(cur)

    byttr = {}
    for e in ents:
        byttr.setdefault(e['ttr'], []).append(e)
    method = 'TTR'
    if not all(m[0] in byttr for m in members):
        # A PDSE unload need not carry real TTRs: fall back to pairing the
        # members with the directory's TTRs in ascending order.
        method = 'TTR order (fallback)'
        order = sorted(byttr)
        for i, m in enumerate(members):
            m[0] = order[i] if i < len(order) else None

    os.makedirs(outdir, exist_ok=True)
    is_u = r1['recfm'] & 0xC0 == 0xC0
    written = 0
    failed = 0
    fold = aupper if WINDOWS else (lambda x: x)
    taken = {fold('$DIRLIST'): 'the member list $DIRLIST.txt'}
    for ttr, blks in members:
        names = byttr.get(ttr)
        if not names:
            continue
        main = next((e for e in names if not e['alias']), names[0])
        name = decode(main['ebcdic'], cp).rstrip(' ')
        why = file_name(name)
        if why is None and fold(name) in taken:
            why = f'its file would be the same as that of {taken[fold(name)]}'
        if why:
            print(f"xmiread: member {name} (X'{main['ebcdic'].hex().upper()}') "
                  f"not written: {why}", file=sys.stderr)
            failed += 1
            continue
        taken[fold(name)] = 'member ' + name
        fn = os.path.join(outdir, name)
        w = None if binary or not is_u else W.text(blks, (main['ud'], main['notes']))
        if w:
            W.write(fn, w, lambda t: decode(t, cp))
        elif is_u:
            with open(fn + '.bin', 'wb') as f:
                for b in blks:
                    f.write(b)
        else:
            recs_m = [r for b in blks for r in records(b, r1)]
            if binary:                             # raw records; SEQ= ignored
                with open(fn + '.bin', 'wb') as f:
                    for r in recs_m:
                        f.write(r)
            else:
                write_text(fn + '.txt', recs_m, r1, cp, seq)
        written += 1

    with open(os.path.join(outdir, '$DIRLIST.txt'), 'w', encoding='utf-8', newline='') as f:
        f.write(f"RECFM={recfm_str(r1['recfm'])} LRECL={r1['lrecl']} "
                f"BLKSIZE={r1['blksize']} {'PDSE' if r1['pdse'] else 'PDS'}  "
                f"{len(ents)} entries, {written} members written, "
                + (f"{failed} not written (see the messages), " if failed else '')
                + f"matched by {method}{NL}{NL}")
        f.write(f"{'Name':8} {'VV.MM':5} {'Created':10} {'Changed':10} "
                f"{'Time':8} {'Size':>6} {'Init':>6} {'Mod':>6} ID{NL}")
        mainname = {e['ttr']: e['name'] for e in ents if not e['alias']}
        for e in ents:
            st = None if is_u or e['notes'] else spfstats(e['ud'], cp)
            if st:
                f.write(f"{e['name']:8} {st['vv']:02d}.{st['mm']:02d} "
                        f"{st['created']:%Y-%m-%d} {st['changed']:%Y-%m-%d} "
                        f"{st['time']:8} {st['size']:6} {st['init']:6} "
                        f"{st['mod']:6} {st['user']}")
            else:
                ux = None if is_u or e['notes'] else updtx(e['ud'])
                f.write(f"{e['name']:8}")
                if ux:
                    f.write(f" {ux}")
                elif e['ud']:
                    f.write(f" user data {e['ud'].hex().upper()}")
            if e['alias']:
                f.write(f"  alias of {mainname.get(e['ttr'], '?')}")
            f.write(NL)
    print(f"{outdir}: RECFM={recfm_str(r1['recfm'])} LRECL={r1['lrecl']} "
          f"{len(ents)} entries, {written} written, matched by {method}")
    return failed

# ------------------------------------------------------------ sequential
def seq_r1(attrs):
    """RECFM and LRECL of a sequential XMIT file, from its text units."""
    rf = attrs.get(INMRECFM)
    return dict(recfm=rf[0][0] if rf and rf[0] else 0x80,
                lrecl=tu_num(attrs.get(INMLRECL, [])))

def do_seq(r1, recs, outdir, cp, binary, seq):
    os.makedirs(outdir, exist_ok=True)
    w = None if binary or r1['recfm'] & 0xC0 != 0xC0 else W.text(recs)
    if w:
        W.write(os.path.join(outdir, 'SEQ'), w, lambda t: decode(t, cp))
    elif binary:
        with open(os.path.join(outdir, 'SEQ.bin'), 'wb') as f:
            for r in recs:
                f.write(r)
    else:
        write_text(os.path.join(outdir, 'SEQ.txt'), recs, r1, cp, seq)
    print(f"{outdir}: sequential, {len(recs)} records")

# ------------------------------------------------------------ XMIT files
def extract(data, outdir, cp, binary, seq):
    """An XMIT file or an AWS tape (its contents) -> files in outdir;
    returns the number of members not written."""
    if is_aws(data):
        return do_tape(data, outdir, cp, binary, seq)
    fl = files(data, cp)
    failed = 0
    for n, (attrs, recs) in enumerate(fl):
        od = outdir if len(fl) == 1 else os.path.join(outdir, f'file{n + 1}')
        if recs and copyr1(recs[0]):
            failed += do_pds(recs, od, cp, binary, seq)
        elif recs:
            do_seq(seq_r1(attrs), recs, od, cp, binary, seq)
    return failed

# ------------------------------------------------------------ main
def main(argv):
    """The command, and only a wrapper for extract."""
    opts = {'CP': '037', 'SEQ': 'NO', 'BIN': 'NO'}
    pos = split_options(argv, opts)
    opts['SEQ'] = opts['SEQ'].upper()
    opts['BIN'] = opts['BIN'].upper()
    if len(pos) != 2 or opts['SEQ'] not in ('NO', 'YES', 'ISPF') or opts['BIN'] not in ('YES', 'NO'):
        sys.exit(__doc__.split('\n\n')[2])
    path, outdir = pos
    try:
        cp = load_codepage(opts['CP'])
    except XmireadError as e:
        sys.exit(f'xmiread: {e}')
    try:
        data = open(path, 'rb').read()
    except OSError:
        sys.exit(f'xmiread: cannot open {path}')
    sys.exit(1 if extract(data, outdir, cp, opts['BIN'] == 'YES', opts['SEQ'])
             else 0)

if __name__ == '__main__':
    main(sys.argv[1:])
