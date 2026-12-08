/* xmiread.rex -- extract a TSO XMIT (NETDATA) file to a directory.

Written by Claude (Opus 5.5), 2026-12-03, for Shmuel (Seymour J.) Metz.
Parallel version: xmiread.py (Python).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).  Needs ooRexx 5.0 or later (.File, .MutableBuffer,
.DateTime, [] on stems and collections); not for OREXX or TSO/E REXX.

usage: rexx xmiread.rex file outdir [CP=nnn|file]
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
  NAME.bin      a RECFM=U member (raw blocks), or any member with BIN=YES.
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
(Rexx positions are 1-based: offset +n is position n+1.)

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
*/
  -- xmiwrite.rex and fdrread.rex load this file with ::requires for its
  -- public routines; then the program itself must not run.
  parse source . how .
  if how == 'REQUIRES' then return
  args = splitArgs(arg(1))
  opts = .directory~new
  opts['CP'] = '037'
  opts['SEQ'] = 'NO'
  opts['BIN'] = 'NO'
  pos = .array~new
  do a over args
    parse var a k '=' v
    if a~pos('=') > 0, opts~hasIndex(k~upper) then
      if k~upper == 'CP' then opts[k~upper] = v
      else opts[k~upper] = v~upper
    else pos~append(a)
  end
  if pos~items \= 2 | wordpos(opts['SEQ'], 'NO YES ISPF') = 0 |,
     wordpos(opts['BIN'], 'YES NO') = 0 then do
    .stderr~lineout('usage: rexx xmiread.rex file outdir [CP=nnn|file]')
    .stderr~lineout('                                    [SEQ=NO|YES|ISPF] [BIN=NO|YES]')
    exit 1
  end
  cp = loadCodepage(opts['CP'])            -- .nil: no table (message given)
  if cp == .nil then exit 1
  data = readFile(pos[1])                  -- .nil: cannot open (message given)
  if data == .nil then exit 1
  if isAws(data) then do
    if doTape(data, pos[2], cp, opts['BIN'] == 'YES', opts['SEQ']) > 0 then exit 1
    exit 0
  end
  fl = files(data, cp)
  failed = 0
  do n = 1 to fl~items
    if fl~items = 1 then od = pos[2]
    else od = pos[2] || .File~separator || 'file' || n
    recs = fl[n]['RECS']
    if recs~items = 0 then iterate
    if copyr1(recs[1]) \== .nil then
      failed = failed + doPds(recs, od, cp, opts['BIN'] == 'YES', opts['SEQ'])
    else call doSeq seqR1(fl[n]['ATTRS']), recs, od, cp, opts['BIN'] == 'YES', opts['SEQ']
  end
  if failed > 0 then exit 1
  exit 0

/* ------------------------------------------------------------ AWS tapes */

::routine isAws public        -- does b start as an AWS tape does (layout
  use arg b                   -- 9)?  In an XMIT file bytes 3-4 are EBCDIC
  if b~length < 6 then return .false        -- 'IN' of INMR01, never a zero
  ln = b~substr(1, 2)~reverse~c2d           -- previous length
  prev = b~substr(3, 2)~reverse~c2d
  fl = b~subchar(5)~c2d
  if prev \= 0 then return .false
  if bit(fl, 64) then return .true
  return bit(fl, 128) & ln > 0

::routine awsGroups public    -- the tape's blocks, grouped between tape
  use arg b                   -- marks (layout 9): an array of arrays
  groups = .array~new
  g = .array~new
  cur = .mutableBuffer~new
  i = 1
  do while i + 5 <= b~length
    ln = b~substr(i, 2)~reverse~c2d         -- little-endian
    fl = b~subchar(i + 4)~c2d
    i = i + 6
    if bit(fl, 64) then do                  -- tape mark
      groups~append(g)
      g = .array~new
      iterate
    end
    if bit(fl, 128) then cur = .mutableBuffer~new
    cur~append(sub(b, i, ln))
    i = i + ln
    if bit(fl, 32) then g~append(cur~string)
  end
  if g~items > 0 then groups~append(g)
  return groups

::routine tapeFiles public    -- a tape's labels (strings, in tape order)
  use arg b, cp               -- and data files: directories HDR1 and HDR2
  ids = .set~of('VOL', 'HDR', 'EOF', 'EOV', 'UVL', 'UHL', 'UTL')
  labels = .array~new         -- (.nil if none) and BLOCKS (layout 10)
  out = .array~new
  hdr1 = .nil
  hdr2 = .nil
  do g over awsGroups(b)
    if g~items = 0 then iterate             -- two tape marks: end of the tape
    isLabel = .true
    do x over g
      if x~length \= 80 then isLabel = .false
      else if \ids~hasIndex(decode(x~left(3), cp)) then isLabel = .false
      if \isLabel then leave
    end
    if isLabel then do
      do x over g
        t = decode(x, cp)
        labels~append(t)
        if t~left(4) == 'HDR1' then hdr1 = t
        else if t~left(4) == 'HDR2' then hdr2 = t
      end
      iterate
    end
    f = .directory~new
    f['HDR1'] = hdr1
    f['HDR2'] = hdr2
    f['BLOCKS'] = g
    out~append(f)
    hdr1 = .nil
    hdr2 = .nil
  end
  return .array~of(labels, out)

::routine labelR1 public      -- RECFM, LRECL and block size from an HDR2
  use arg hdr2                -- label (layout 10); no label (NL): RECFM=U
  r1 = .directory~new
  r1['RECFM'] = 192
  r1['LRECL'] = 0
  r1['BLKSIZE'] = 0
  if hdr2 == .nil then return r1
  c = hdr2~subchar(5)
  if c == 'F' then bits = 128
  else if c == 'V' then bits = 64
  else bits = 192
  c = hdr2~subchar(39)
  if c == 'B' then bits = bits + 16
  else if c == 'S' then bits = bits + 8
  else if c == 'R' then bits = bits + 24
  c = hdr2~subchar(37)
  if c == 'A' then bits = bits + 4
  else if c == 'M' then bits = bits + 2
  r1['RECFM'] = bits
  f = hdr2~substr(11, 5)
  if f~verify('0123456789') = 0 then r1['LRECL'] = f + 0
  f = hdr2~substr(6, 5)
  if f~verify('0123456789') = 0 then r1['BLKSIZE'] = f + 0
  return r1

::routine tapeRecords public  -- deblock a tape file; V segments are joined
  use arg blocks, r1          -- into whole records
  out = .array~new
  if r1['RECFM']~d2c(1)~bitAnd('C0'x) \== '40'x then do
    do blk over blocks
      do r over records(blk, r1)
        out~append(r)
      end
    end
    return out
  end
  part = .nil
  do blk over blocks
    p = 5                                   -- skip the BDW
    do while p + 3 <= blk~length
      ln = hw(blk, p)
      if ln < 4 then leave
      code = blk~subchar(p + 2)~c2d // 4
      seg = sub(blk, p + 4, ln - 4)
      p = p + ln
      if code = 0 then out~append(seg)      -- a whole record
      else if code = 1 then part = .mutableBuffer~new(seg)   -- first segment
      else if part \== .nil then do        -- middle or last
        part~append(seg)
        if code = 2 then do
          out~append(part~string)
          part = .nil
        end
      end
    end
  end
  return out

::routine cdate public        -- a label date cYYDDD -> 'yyyy-mm-dd';
  use arg f                   -- anything else as it is
  c = f~left(1)
  yy = f~substr(2, 2)
  ddd = f~substr(4, 3)
  if ' 012'~pos(c) = 0 | (yy || ddd)~verify('0123456789') > 0 then return f~strip
  if ddd < 1 | ddd > 366 then return f~strip
  if c == ' ' then year = 1900 + yy
  else year = 1900 + 100 * (c + 1) + yy
  return isoDate(year, ddd)

::routine doTape public
  use arg data, outdir, cp, binary, seq
  tf = tapeFiles(data, cp)
  labels = tf[1]
  tfiles = tf[2]
  sep = .File~separator
  .File~new(outdir)~makeDirs
  fn = outdir || sep || '$TAPE.txt'
  call SysFileDelete fn
  f = .stream~new(fn)
  f~open('write replace')
  vol = .nil
  do t over labels
    if t~left(4) == 'VOL1' then do
      vol = t
      leave
    end
  end
  if vol \== .nil then
    f~lineout('VOL1 volume='vol~substr(5, 6)~strip('T') 'owner='vol~substr(42, 10)~strip('T'))
  else f~lineout('no labels (NL)')
  do n = 1 to tfiles~items
    h1 = tfiles[n]['HDR1']
    h2 = tfiles[n]['HDR2']
    ln = 'file'n':'
    if h1 \== .nil then do
      fs = h1~substr(32, 4)
      if fs~verify('0123456789') = 0 then fs = fs + 0
      ln = ln h1~substr(5, 17)~strip 'file sequence' fs,
           'created' cdate(h1~substr(42, 6)) 'system' h1~substr(61, 13)~strip
    end
    if h2 \== .nil then do
      r1 = labelR1(h2)
      ln = ln 'RECFM='recfmStr(r1['RECFM']) 'LRECL='r1['LRECL'],
           'BLKSIZE='r1['BLKSIZE'] 'job/step' h2~substr(18, 17)~strip
    end
    f~lineout(ln 'blocks' tfiles[n]['BLOCKS']~items)
  end
  f~close
  failed = 0
  do n = 1 to tfiles~items
    od = outdir || sep || 'file' || n
    r1 = labelR1(tfiles[n]['HDR2'])
    recs = tapeRecords(tfiles[n]['BLOCKS'], r1)
    if recs~items = 0 then iterate
    if copyr1(recs[1]) \== .nil then
      failed = failed + doPds(recs, od, cp, binary, seq)
    else call doSeq r1, recs, od, cp, binary, seq
  end
  return failed

/* ------------------------------------------------------------ helpers */

::routine splitArgs public    -- command line -> words; "..." may hold blanks
  use arg s
  out = .array~new
  s = s~strip
  do while s \== ''
    if s~left(1) == '"' then parse var s '"' w '"' s
    else parse var s w s
    out~append(w)
    s = s~strip
  end
  return out

::routine readFile public     -- the whole file as one string
  use arg path
  s = .stream~new(path)
  if s~open('read') \== 'READY:' then do
    .stderr~lineout('xmiread: cannot open' path)
    return .nil                            -- EXIT here would end only this routine
  end
  data = s~charin(1, s~chars)
  s~close
  return data

::routine writeBin public     -- write strings to a binary file
  use arg path, items
  call SysFileDelete path
  s = .stream~new(path)
  s~open('write replace')
  do it over items
    s~charout(it)
  end
  s~close

::routine sub public          -- substr that never pads (like a Python slice)
  use arg s, start, len = (-1)
  avail = s~length - start + 1
  if avail <= 0 then return ''
  if len < 0 | len > avail then len = avail
  return s~substr(start, len)

::routine hw public           -- big-endian binary field -> number
  use arg s, start, len = 2
  return sub(s, start, len)~c2d

::routine bit public          -- is any bit of mask on in byte value n?
  use arg n, mask
  return n~d2c(1)~bitAnd(mask~d2c(1)) \== '00'x

::routine lpad public         -- pad on the right, never truncate; the width
  use arg s, w                -- is in characters (s is UTF-8)
  n = w - utf8Len(s)
  if n <= 0 then return s
  return s || ''~left(n)

::routine rpad public         -- pad on the left, never truncate; the width
  use arg s, w                -- is in characters (s is UTF-8)
  n = w - utf8Len(s)
  if n <= 0 then return s
  return ''~left(n) || s

::routine utf8Len public      -- characters in a UTF-8 string: bytes that
  use arg s                   -- are not continuation bytes (X'80'-X'BF')
  n = 0
  do i = 1 to s~length
    if s~subchar(i) << '80'x | s~subchar(i) >> 'BF'x then n = n + 1
  end
  return n

/* ------------------------------------------------------------ code pages
   A code page table maps each EBCDIC byte to a Unicode code point.  Two
   formats are read, so a new code page is one file dropped into
   xmiread-codepages:
     - unicode.org vendor mapping lines:  0xNN <white> 0xUUUU [# name]
     - ICU .ucm lines:  <UXXXX> \xNN |f   (f = 0 round trip, 3 reverse
       fallback; |1 lines map Unicode to EBCDIC only and are skipped)
   Bytes the table does not define decode to U+FFFD.
   The result is a directory: UTF8 (array of 256 UTF-8 strings), and the
   translate tables ASCIIIN/ASCIIOUT for the bytes that map to ASCII, so
   that decode can use TRANSLATE for most of a record. */

::routine loadCodepage public
  use arg spec
  here = .File~new(.context~package~name)~parent
  if spec~verify('/\.', 'M') > 0 then paths = .array~of(spec)
  else do
    n = spec~lower
    if n~abbrev('cp') then n = n~substr(3)
    n = n~strip('L', '0')
    if n == '' then n = '0'
    if n~length < 3 then n = n~right(3, '0')                    -- 37 -> 037
    dir = here || .File~separator || 'xmiread-codepages' || .File~separator
    paths = .array~of(dir'cp'n'.txt', dir'cp'n'.ucm')
  end
  path = .nil
  do p over paths
    if .File~new(p)~exists then do; path = p; leave; end
  end
  if path == .nil then do
    .stderr~lineout('xmiread: no code page table for CP='spec '(looked for' paths~makeString('L', ', ')')')
    return .nil
  end
  tab = .array~new(256)~fill(65533)                  -- U+FFFD
  set = .array~new(256)~fill(0)
  s = .stream~new(path)
  s~open('read')
  do while s~lines > 0
    parse value s~linein with w1 w2 w3 .
    if w1 == '' | w1~left(1) == '#' then iterate
    if w1~lower~abbrev('0x') & w2~lower~abbrev('0x') then do       -- unicode.org
      b = w1~substr(3)~x2d // 256
      tab[b + 1] = w2~substr(3)~x2d
      set[b + 1] = 1
    end
    else if w1~abbrev('<U') & (w3 == '|0' | w3 == '|3') then do    -- ICU
      b = w2~substr(3)~x2d
      if set[b + 1] = 0 then do
        tab[b + 1] = w1~substr(3, w1~length - 3)~x2d
        set[b + 1] = 1
      end
    end
  end
  s~close
  cp = .directory~new
  cp['UTF8'] = .array~new(256)
  ain = .mutableBuffer~new
  aout = .mutableBuffer~new
  do b = 0 to 255
    cp['UTF8'][b + 1] = utf8(tab[b + 1])
    if tab[b + 1] < 128 then do
      ain~append(b~d2c(1))
      aout~append(tab[b + 1]~d2c(1))
    end
  end
  cp['ASCIIIN'] = ain~string
  cp['ASCIIOUT'] = aout~string
  return cp

::routine utf8 public         -- code point -> UTF-8 string
  use arg c
  if c < 128 then return c~d2c(1)
  if c < 2048 then return (192 + c % 64)~d2c(1) || (128 + c // 64)~d2c(1)
  if c < 65536 then
    return (224 + c % 4096)~d2c(1) || (128 + c % 64 // 64)~d2c(1) || (128 + c // 64)~d2c(1)
  return (240 + c % 262144)~d2c(1) || (128 + c % 4096 // 64)~d2c(1) ||,
         (128 + c % 64 // 64)~d2c(1) || (128 + c // 64)~d2c(1)

::routine decode public       -- EBCDIC bytes -> UTF-8 through table cp
  use arg b, cp
  ain = cp['ASCIIIN']
  aout = cp['ASCIIOUT']
  if b~verify(ain) = 0 then return b~translate(aout, ain)          -- fast path
  out = .mutableBuffer~new
  p = 1
  do while p <= b~length
    q = b~verify(ain, 'N', p)                         -- next non-ASCII byte
    if q = 0 then do
      out~append(b~substr(p)~translate(aout, ain))
      leave
    end
    if q > p then out~append(b~substr(p, q - p)~translate(aout, ain))
    out~append(cp['UTF8'][b~subchar(q)~c2d + 1])
    p = q + 1
  end
  return out~string

/* ------------------------------------------------------------ NETDATA */

::routine files public        -- the transmission's files: array of
  use arg b, cp               -- directories ATTRS (text units) and RECS
  out = .array~new
  pending = .directory~new
  cur = .nil
  i = 1
  rec = .mutableBuffer~new
  ctl = .false
  do while i + 1 <= b~length                          -- layout 1
    ln = b~subchar(i)~c2d
    fl = b~subchar(i + 1)~c2d
    if ln < 2 then leave                              -- not a valid segment
    seg = sub(b, i + 2, ln - 2)
    i = i + ln
    if bit(fl, 128) then do                           -- first segment
      rec = .mutableBuffer~new
      ctl = bit(fl, 32)
    end
    rec~append(seg)
    if \bit(fl, 64) then iterate                      -- not the last one yet
    r = rec~string
    if ctl then do
      name = decode(r~left(6), cp)
      if name == 'INMR02' | name == 'INMR03' then do
        tu = textunits(r, cp)
        do k over tu
          if \pending~hasIndex(k) then pending[k] = tu[k]
        end
      end
      if name == 'INMR03' then do                     -- data records follow
        cur = .directory~new
        cur['ATTRS'] = pending
        cur['RECS'] = .array~new
        out~append(cur)
        pending = .directory~new
      end
    end
    else if cur \== .nil then cur['RECS']~append(r)
  end
  return out

::routine textunits public    -- text units (layout 3): key -> array of data
  use arg rec, cp
  tu = .directory~new
  if decode(rec~left(6), cp) == 'INMR02' then p = 11  -- layout 2
  else p = 7
  do while p + 3 <= rec~length
    key = hw(rec, p)
    num = hw(rec, p + 2)
    p = p + 4
    vals = .array~new
    do num
      ln = hw(rec, p)
      vals~append(sub(rec, p + 2, ln))
      p = p + 2 + ln
    end
    if \tu~hasIndex(key) then tu[key] = vals
  end
  return tu

/* ------------------------------------------------------------ IEBCOPY */

::routine recfmStr public     -- DS1RECFM bits (layout 4) -> 'FB', 'VBA', ...
  use arg r
  rb = r~d2c(1)
  select
    when rb~bitAnd('C0'x) == 'C0'x then s = 'U'
    when bit(r, 128) then s = 'F'
    when bit(r, 64) then s = 'V'
    otherwise s = '?'
  end
  if bit(r, 16) then s = s'B'
  if bit(r, 8)  then s = s'S'
  if bit(r, 4)  then s = s'A'
  if bit(r, 2)  then s = s'M'
  return s

::routine copyr1 public       -- parse COPYR1 (layout 4); .nil if not one
  use arg rec
  if rec~length < 38 | rec~substr(2, 3) \== 'CA6D0F'x then return .nil
  r1 = .directory~new
  r1['PDSE']    = rec~left(1)~bitAnd('C0'x) == '40'x
  r1['DSORG']   = hw(rec, 5)
  r1['BLKSIZE'] = hw(rec, 7)
  r1['LRECL']   = hw(rec, 9)
  r1['RECFM']   = rec~subchar(11)~c2d
  r1['TRKCYL']  = hw(rec, 27)
  r1['HDRS']    = hw(rec, 37)
  if r1['HDRS'] = 0 then r1['HDRS'] = 2
  return r1

::routine extents public      -- DEB extents (layout 4): array of arrays
  use arg rec2                -- (start CC, start HH, tracks)
  ext = .array~new
  do e = 0 to rec2~subchar(1)~c2d - 1                 -- DEBNMEXT
    x = sub(rec2, 17 + 16 * e, 16)
    if x~length < 16 then leave
    ext~append(.array~of(hw(x, 7), hw(x, 9), hw(x, 15)))
  end
  return ext

::routine blocksOf public     -- unload records -> array of (prefix, key, data)
  use arg recs                -- (layout 5)
  out = .array~new
  do r over recs
    j = 1
    do while j + 11 <= r~length
      kl = r~subchar(j + 9)~c2d
      dl = hw(r, j + 10)
      out~append(.array~of(r~substr(j, 12), sub(r, j + 12, kl), sub(r, j + 12 + kl, dl)))
      j = j + 12 + kl + dl
    end
  end
  return out

::routine directory public    -- directory entries (layout 6) and the index
  use arg blocks, cp          -- of the first block after them
  ents = .array~new
  k = 1
  do while k <= blocks~items
    d = blocks[k][3]
    k = k + 1
    if d~length < 2 then iterate
    used = hw(d, 1)
    p = 3
    do while (p - 1) + 12 <= used
      nm = sub(d, p, 8)
      if nm == 'FF'x~copies(8) then return .array~of(ents, k)       -- end
      c = d~subchar(p + 11)~c2d
      ln = (c // 32) * 2
      e = .directory~new
      e['NAME']   = decode(nm, cp)~strip('T', ' ')
      e['EBCDIC'] = nm
      e['TTR']    = sub(d, p + 8, 3)~c2d
      e['ALIAS']  = bit(c, 128)
      e['NOTES']  = c % 32 // 4
      e['UD']     = sub(d, p + 12, ln)
      ents~append(e)
      p = p + 12 + ln
    end
  end
  return .array~of(ents, k)

/* ------------------------------------------------------------ user data */

::routine packed public       -- packed decimal -> digits, sign dropped
  use arg bb
  s = bb~c2x
  if s \== '' & 'ABCDEF'~pos(s~right(1)) > 0 then s = s~left(s~length - 1)
  return s

::routine isoDate public      -- year, day of year -> 'yyyy-mm-dd'
  use arg year, ddd
  d = .DateTime~new(year, 1, 1)~addDays(ddd - 1)~standardDate
  return d~left(4)'-'d~substr(5, 2)'-'d~right(2)

::routine julian public       -- 0CYYDDDF (layout 7) -> 'yyyy-mm-dd', or .nil
  use arg bb
  s = packed(bb)
  if s~length < 6 then s = s~right(6, '0')
  s = s~right(6)
  if \s~datatype('W') | s~verify('0123456789') > 0 then return .nil
  c = s~left(1)
  yy = s~substr(2, 2)
  ddd = s~right(3)
  if ddd < 1 | ddd > 366 then return .nil
  return isoDate(1900 + 100 * c + yy, ddd)

::routine spfstats public     -- ISPF statistics (layout 7) -> directory or .nil
  use arg ud, cp
  if ud~length \= 30 & ud~length \= 40 then return .nil
  cre = julian(ud~substr(5, 4))
  chg = julian(ud~substr(9, 4))
  if cre == .nil | chg == .nil then return .nil
  hhmm = packed(ud~substr(13, 2))
  if hhmm~length < 4 then hhmm = hhmm~right(4, '0')
  sec = packed(ud~substr(4, 1))
  if sec~length < 2 then sec = sec~right(2, '0')
  st = .directory~new
  st['VV'] = ud~subchar(1)~c2d
  st['MM'] = ud~subchar(2)~c2d
  st['CREATED'] = cre
  st['CHANGED'] = chg
  st['TIME'] = hhmm~left(2)':'hhmm~substr(3)':'sec
  st['SIZE'] = hw(ud, 15)
  st['INIT'] = hw(ud, 17)
  st['MOD'] = hw(ud, 19)
  if bit(ud~subchar(3)~c2d, 32) & ud~length = 40 then do     -- extended
    st['SIZE'] = hw(ud, 29, 4)
    st['INIT'] = hw(ud, 33, 4)
    st['MOD'] = hw(ud, 37, 4)
  end
  st['USER'] = decode(ud~substr(21, 8), cp)~strip('B', ' ')
  return st

::routine updtx public        -- IEBUPDTX SSI and TIMES (layout 8), or .nil
  use arg ud
  if ud~length = 4 then return 'SSI='ud~c2x
  if ud~length = 8 then do
    t = ud~substr(5)~c2x                                     -- YYDDDHHs
    if 'CF'~pos(t~right(1)) > 0 & t~left(7)~verify('0123456789') = 0 then do
      yy = t~left(2)
      ddd = t~substr(3, 3)
      hh = t~substr(6, 2)
      if ddd >= 1 & ddd <= 366 & hh < 24 then do
        year = 1900 + yy                  -- no century digit: 60-99 are 19xx
        if yy < 60 then year = year + 100
        return 'SSI='ud~left(4)~c2x 'TIMES='isoDate(year, ddd) hh~right(2, '0')'h'
      end
    end
  end
  return .nil

/* ------------------------------------------------------------ records */

::routine records public      -- deblock one physical block
  use arg block, r1
  fmt = r1['RECFM']
  out = .array~new
  if fmt~d2c(1)~bitAnd('C0'x) == 'C0'x then return .array~of(block)   -- U
  if bit(fmt, 128) then do                                         -- F
    L = r1['LRECL']
    if L = 0 then L = block~length
    do x = 1 to block~length by L
      out~append(sub(block, x, L))
    end
    return out
  end
  p = 5                                          -- V: skip the BDW, then
  do while p + 3 <= block~length                 -- RDW-prefixed records
    ln = hw(block, p)
    if ln < 4 then leave
    out~append(sub(block, p + 4, ln - 4))
    p = p + ln
  end
  return out

::routine splitSeq public     -- SEQ=YES or ISPF: take the sequence field
  use arg recs, r1, seq       -- out of each record
  -- The field is the last 8 columns of an F record and the first 8 bytes
  -- after the RDW of a V record (TSO EDIT and ISPF standard numbering);
  -- records here no longer carry their RDWs, so for V it is the first 8.
  -- Returns an array: the numbers (.nil if the member is not numbered:
  -- some record lacks 8 digits there, or V with A/M control) and the
  -- records without the field.  YES keeps all 8 digits; ISPF keeps the
  -- 6-digit line number and discards the 2-digit change level.
  fmt = r1['RECFM']
  digits = xrange('F0'x, 'F9'x)
  if seq == 'NO' | recs~items = 0 then return .array~of(.nil, recs)
  if bit(fmt, 128) then isF = 1                                    -- F
  else if bit(fmt, 64) & \bit(fmt, 6) then isF = 0                -- V, no A/M
  else return .array~of(.nil, recs)
  do r over recs
    if r~length < 8 then return .array~of(.nil, recs)
    if isF then f = r~right(8); else f = r~left(8)
    if f~verify(digits) > 0 then return .array~of(.nil, recs)
  end
  keep = 8
  if seq == 'ISPF' then keep = 6
  nums = .array~new
  rest = .array~new
  do r over recs
    if isF then do; f = r~right(8); rest~append(r~left(r~length - 8)); end
    else do; f = r~left(8); rest~append(r~substr(9)); end
    -- EBCDIC digits X'F0'-X'F9' -> '0'-'9' (the same in every supplied code page)
    nums~append(f~left(keep)~translate('0123456789', digits))
  end
  return .array~of(nums, rest)

::routine writeText public    -- a member as text; with SEQ=YES or ISPF a
  use arg fn, recs, r1, cp, seq   -- numbered member's lines start with
  sr = splitSeq(recs, r1, seq)    -- the number and a blank
  nums = sr[1]
  recs = sr[2]
  call SysFileDelete fn
  s = .stream~new(fn)
  s~open('write replace')
  do i = 1 to recs~items
    if nums == .nil then pre = ''; else pre = nums[i]' '
    s~lineout(pre || line(recs[i], r1, cp))
  end
  s~close
  return

::routine line public         -- one record as a line of text
  use arg rec, r1, cp
  fmt = r1['RECFM']
  if bit(fmt, 2) & rec \== '' then t = rec~left(1)~c2x' 'decode(rec~substr(2), cp)
  else t = decode(rec, cp)
  if bit(fmt, 128) then t = t~strip('T', ' ')
  return t

/* Member names become file names unchanged: no character is replaced or
   dropped, so a file name always says which member it holds.  A name that
   cannot be a file name here as it is -- or whose file would be the same
   file as another member's, or as $DIRLIST.txt -- is reported and its
   member is not written.  Windows rules apply only on Windows (path
   separator \): the characters < > : " / \ | ? *, a final period, and the
   device names CON PRN AUX NUL COM1-9 LPT1-9; elsewhere only / is refused.
   Windows ignores case in file names, so there a name is compared with
   its ASCII letters upper-cased. */

::routine fileName public     -- '' if the member name (UTF-8) can be a file
  use arg name                -- name as it is; else why not
  windows = .File~separator == '\'
  if windows then badch = '<>:"/\|?*'
  else badch = '/'
  if name == '' then return 'the name is blank'
  do i = 1 to name~length
    ch = name~subchar(i)
    if name~substr(i, 3) == 'EFBFBD'x then
      return 'the code page has no character for a byte of the name'
    if ch << '20'x | ch == '7F'x then
      return 'it holds the control character U+'ch~c2x~right(4, '0')
    if ch == 'C2'x & name~subchar(i + 1) >>= '80'x & name~subchar(i + 1) <<= '9F'x then
      return 'it holds the control character U+'name~subchar(i + 1)~c2x~right(4, '0')
    if badch~pos(ch) > 0 then return 'it holds' ch', which a file name here cannot'
  end
  if windows then do
    devices = 'CON PRN AUX NUL COM1 COM2 COM3 COM4 COM5 COM6 COM7 COM8 COM9',
              'LPT1 LPT2 LPT3 LPT4 LPT5 LPT6 LPT7 LPT8 LPT9'
    parse value name~upper with stem '.'
    if name~right(1) == '.' | wordpos(stem, devices) > 0 then
      return 'Windows reserves that file name'
  end
  return ''

/* ------------------------------------------------------------ PDS */

::routine doPds public
  use arg recs, outdir, cp, binary, seq
  sep = .File~separator
  r1 = copyr1(recs[1])
  ext = extents(recs[2])
  rest = .array~new
  do i = r1['HDRS'] + 1 to recs~items; rest~append(recs[i]); end
  blocks = blocksOf(rest)
  res = directory(blocks, cp)
  ents = res[1]
  k = res[2]
  tc = r1['TRKCYL']
  -- Skip the EOF after the directory, but not the EOF of an empty member
  -- (a member with no data is just its EOF block).
  ttrs = .set~new
  do e over ents; ttrs~put(e['TTR']); end
  do while k <= blocks~items
    if blocks[k][3]~length \= 0 then leave
    t = ttrOf(blocks[k][1], ext, tc)
    if t \== .nil, ttrs~hasIndex(t) then leave
    k = k + 1
  end

  -- Group the blocks into members; each member ends with a DL=0 block.
  members = .array~new
  cur = .nil
  do i = k to blocks~items
    h = blocks[i][1]
    d = blocks[i][3]
    if cur == .nil then cur = .array~of(ttrOf(h, ext, tc), .array~new)
    if d~length = 0 then do; members~append(cur); cur = .nil; end
    else cur[2]~append(d)
  end
  if cur \== .nil, cur[2]~items > 0 then members~append(cur)

  byttr = .directory~new
  do e over ents
    if \byttr~hasIndex(e['TTR']) then byttr[e['TTR']] = .array~new
    byttr[e['TTR']]~append(e)
  end
  method = 'TTR'
  do m over members
    if m[1] == .nil | \byttr~hasIndex(m[1]) then do
      -- A PDSE unload need not carry real TTRs: fall back to pairing the
      -- members with the directory's TTRs in ascending order.
      method = 'TTR order (fallback)'
      order = byttr~allIndexes~sortWith(.NumericComparator~new)
      do i = 1 to members~items
        if i <= order~items then members[i][1] = order[i]
        else members[i][1] = .nil
      end
      leave
    end
  end

  .File~new(outdir)~makeDirs
  isU = r1['RECFM']~d2c(1)~bitAnd('C0'x) == 'C0'x
  written = 0
  failed = 0
  windows = sep == '\'
  taken = .directory~new
  taken[fold('$DIRLIST', windows)] = 'the member list $DIRLIST.txt'
  do m over members
    if m[1] == .nil | \byttr~hasIndex(m[1]) then iterate
    names = byttr[m[1]]
    main = names[1]
    do e over names
      if \e['ALIAS'] then do; main = e; leave; end
    end
    name = decode(main['EBCDIC'], cp)~strip('T', ' ')
    why = fileName(name)
    if why == '' & taken~hasIndex(fold(name, windows)) then
      why = 'its file would be the same as that of' taken[fold(name, windows)]
    if why \== '' then do
      .stderr~lineout('xmiread: member' name "(X'"main['EBCDIC']~c2x"') not written:" why)
      failed = failed + 1
      iterate
    end
    fsname = name
    if windows then fsname = acpName(name)
    if fsname == .nil then do
      .stderr~lineout('xmiread: member' name "(X'"main['EBCDIC']~c2x"') not written:",
                      'the Windows active code page has no character for part of the name')
      failed = failed + 1
      iterate
    end
    taken[fold(name, windows)] = 'member' name
    fn = outdir || sep || fsname
    if isU then call writeBin fn'.bin', m[2]
    else do
      rm = .array~new
      do b over m[2]
        do r over records(b, r1); rm~append(r); end
      end
      if binary then call writeBin fn'.bin', rm
      else call writeText fn'.txt', rm, r1, cp, seq
    end
    written = written + 1
  end

  notw = ''
  if failed > 0 then notw = '' failed 'not written (see the messages),'
  if r1['PDSE'] then kind = 'PDSE'; else kind = 'PDS'
  call SysFileDelete outdir || sep || '$DIRLIST.txt'
  f = .stream~new(outdir || sep || '$DIRLIST.txt')
  f~open('write replace')
  f~lineout('RECFM='recfmStr(r1['RECFM']) 'LRECL='r1['LRECL'] 'BLKSIZE='r1['BLKSIZE'],
            kind' ' ents~items 'entries,' written 'members written,' || notw 'matched by' method)
  f~lineout('')
  f~lineout(lpad('Name', 8) lpad('VV.MM', 5) lpad('Created', 10) lpad('Changed', 10),
            lpad('Time', 8) rpad('Size', 6) rpad('Init', 6) rpad('Mod', 6) 'ID')
  mainname = .directory~new
  do e over ents
    if \e['ALIAS'] then mainname[e['TTR']] = e['NAME']
  end
  do e over ents
    st = .nil
    if \isU & e['NOTES'] = 0 then st = spfstats(e['UD'], cp)
    if st \== .nil then
      t = lpad(e['NAME'], 8) st['VV']~right(2, '0')'.'st['MM']~right(2, '0'),
          st['CREATED'] st['CHANGED'] lpad(st['TIME'], 8),
          rpad(st['SIZE'], 6) rpad(st['INIT'], 6) rpad(st['MOD'], 6) st['USER']
    else do
      ux = .nil
      if \isU & e['NOTES'] = 0 then ux = updtx(e['UD'])
      t = lpad(e['NAME'], 8)
      if ux \== .nil then t = t ux
      else if e['UD'] \== '' then t = t 'user data' e['UD']~c2x
    end
    if e['ALIAS'] then do
      if mainname~hasIndex(e['TTR']) then t = t'  alias of' mainname[e['TTR']]
      else t = t'  alias of ?'
    end
    f~lineout(t)
  end
  f~close
  say outdir': RECFM='recfmStr(r1['RECFM']) 'LRECL='r1['LRECL'],
      ents~items 'entries,' written 'written, matched by' method
  return failed

::routine acpName public      -- Windows: the name (UTF-8) in the active code
  use arg name                -- page, or .nil if that code page cannot hold it
  -- ooRexx on Windows hands file names to Windows in the active code page
  -- (8-bit; Windows-1252 here), not UTF-8: UTF-8 bytes would be written
  -- garbled (ÅA.txt as Ã…A.txt).  So the name is converted to the active
  -- code page and back; unless it comes back unchanged (a character the
  -- code page lacks becomes ?, and Windows may substitute a "best fit",
  -- e.g. A for Ā), the member is not written.
  if SysToUnicode(name, 'UTF8', , 'w.') \= 0 then return .nil
  if SysFromUnicode(w.!TEXT, 'ACP', , , 'a.') \= 0 then return .nil
  if SysToUnicode(a.!TEXT, 'ACP', , 'b.') \= 0 then return .nil
  if SysFromUnicode(b.!TEXT, 'UTF8', , , 'u.') \= 0 then return .nil
  if u.!TEXT \== name then return .nil
  return a.!TEXT

::routine fold public         -- a name as Windows compares file names:
  use arg name, windows       -- ASCII letters upper-cased; elsewhere as is
  if windows then return name~upper
  return name

::routine ttrOf public        -- TTR of a block (layout 5), or .nil
  use arg h, ext, tc
  m = h~subchar(2)~c2d
  cc = hw(h, 5)
  hh = hw(h, 7)
  r = h~subchar(9)~c2d
  if m >= ext~items | tc = 0 then return .nil
  trk = 0
  do i = 1 to m; trk = trk + ext[i][3]; end
  trk = trk + (cc * tc + hh) - (ext[m + 1][1] * tc + ext[m + 1][2])
  return trk * 256 + r

/* ------------------------------------------------------------ sequential */

::routine seqR1 public        -- RECFM and LRECL of a sequential XMIT
  use arg attrs               -- file, from its text units
  r1 = .directory~new
  r1['RECFM'] = 128
  if attrs~hasIndex(73) then do                        -- X'0049' INMRECFM
    v = attrs[73]
    if v~items > 0, v[1] \== '' then r1['RECFM'] = v[1]~subchar(1)~c2d
  end
  r1['LRECL'] = 0
  if attrs~hasIndex(66) then r1['LRECL'] = attrs[66][1]~c2d   -- X'0042'
  return r1

::routine doSeq public
  use arg r1, recs, outdir, cp, binary, seq
  .File~new(outdir)~makeDirs
  if binary then call writeBin outdir || .File~separator || 'SEQ.bin', recs
  else call writeText outdir || .File~separator || 'SEQ.txt', recs, r1, cp, seq
  say outdir': sequential,' recs~items 'records'
  return
