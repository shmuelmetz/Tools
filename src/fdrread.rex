/* fdrread.rex -- rebuild a disk volume from an FDR full-volume dump on an
   AWS tape and extract its data sets.

Written by Claude (Opus 5.5), 2026-12-08, for Seymour J. Metz (Shmuel).
The ooRexx version of fdrread.py; the two write the same files.  The
routines that read the AWS tape and decode EBCDIC come from xmiread.rex,
which must be in the same directory.  Needs ooRexx 5 (no classic REXX).

Acknowledgement.  This program rests on the work of Gerhard Postpischil
z"l (1943-2019): the FDR dump format is taken from his @FDRREAD, and the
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

usage: rexx fdrread.rex tape.aws outdir
*/
  -- Loaded with ::requires, only the public routines are wanted; then
  -- the program itself must not run.
  parse source . how .
  if how == 'REQUIRES' then return
  parse arg tape outdir .
  if outdir == '' then do
    .stderr~lineout('usage: rexx fdrread.rex tape.aws outdir')
    exit 1
  end
  cp = loadCodepage('037')
  if cp == .nil then exit 1
  data = readFile(tape)
  if data == .nil then exit 1
  -- the files between tape marks; the data file is the first that is
  -- not all labels (VOL, HDR, EOF)
  fb = .nil
  do g over awsGroups(data)
    if g~items = 0 then iterate
    labels = .true
    do x over g
      if x~length \= 80 then labels = .false
      else if wordpos(decode(x~left(3), cp), 'VOL HDR EOF') = 0 then labels = .false
      if \labels then leave
    end
    if \labels then do; fb = g; leave; end
  end
  if fb == .nil then do
    .stderr~lineout('no data file')
    exit 1
  end
  head = fb[1]
  tb = .array~new
  last = fb~items
  if fb[last]~length = 24 then last = last - 1
  do i = 2 to last; tb~append(fb[i]); end
  res = tracksOf(tb)
  trk = res[1]
  if trk~items = 0 then do
    .stderr~lineout('no track images found: not an FDR dump?')
    exit 1
  end
  say 'header:' decode(head~substr(5, 16), cp) head~substr(21, 4)~c2x~lower
  say trk~items 'tracks rebuilt,' res[2] 'track images with leftover bytes'
  call mkdirs outdir
  sep = .File~separator

  -- the VTOC: key 44, data 96
  dscbs = .array~new
  do t over sortTracks(trk)
    do rec over trk[t]
      if rec[2]~length = 44 & rec[3]~length = 96 then
        dscbs~append(.array~of(t rec[1], rec[2] || rec[3]))
    end
  end
  trkcyl = 19
  f4 = .nil
  do d over dscbs
    if d[2]~subchar(45)~c2d = 244 then do; f4 = d[2]; leave; end
  end
  if f4 \== .nil then do
    cyls = hw(f4, 63)
    trkcyl = hw(f4, 65)
    say 'F4: volume' cyls 'cylinders,' trkcyl 'tracks per cylinder'
  end
  f3 = .directory~new
  do d over dscbs
    if d[2]~left(4) == '03030303'x then f3[d[1]] = d[2]
  end
  map = .array~new
  do d over dscbs
    x = d[2]
    if x~subchar(45)~c2d \= 241 then iterate
    name = decode(x~left(44), cp)~strip('T')
    dsorg = x~subchar(83)~c2d
    recfm = x~subchar(85)~c2d
    blk = hw(x, 87)
    lrecl = hw(x, 89)
    exts = .array~new
    do i = 0 to 2; exts~append(x~substr(106 + 10 * i, 10)); end
    ptr = x~substr(136, 5)
    do while ptr \== '00'x~copies(5)
      key = hw(ptr, 1) hw(ptr, 3) ptr~subchar(5)~c2d
      if \f3~hasIndex(key) then leave
      d3 = f3[key]
      do i = 0 to 3; exts~append(d3~substr(5 + 10 * i, 10)); end
      do i = 0 to 8; exts~append(d3~substr(46 + 10 * i, 10)); end
      ptr = d3~substr(136, 5)
    end
    tlist = .array~new
    do e over exts
      if e~left(1) == '00'x then iterate
      t = hw(e, 3) * trkcyl + hw(e, 5)
      do while t <= hw(e, 7) * trkcyl + hw(e, 9)
        tlist~append(t % trkcyl t // trkcyl)
        t = t + 1
      end
    end
    missing = 0
    do t over tlist
      if \trk~hasIndex(t) then missing = missing + 1
    end
    po = bit(dsorg, 2)
    rb = recfm~d2c(1)
    select
      when rb~bitAnd('C0'x) == 'C0'x then rf = 'U'
      when bit(recfm, 128) then rf = 'F'
      when bit(recfm, 64) then rf = 'V'
      otherwise rf = '?'
    end
    if bit(recfm, 16) then rf = rf'B'
    if bit(recfm, 8) then rf = rf'S'
    if bit(recfm, 4) then rf = rf'A'
    if bit(recfm, 2) then rf = rf'M'
    if po then org = 'PO'
    else if bit(dsorg, 64) then org = 'PS'
    else org = '0x' || dsorg~d2x~lower~strip('L', '0')
    if org == '0x' then org = '0x0'
    map~append(lpad(name, 44) org 'RECFM='rf 'LRECL='lrecl,
               'BLKSIZE='blk 'tracks='tlist~items 'missing='missing)
    fs = fsName(name)
    if fs == .nil then do
      .stderr~lineout('fdrread:' name 'not written: the Windows active code page has no character for part of the name')
      iterate
    end
    od = outdir || sep || fs
    call mkdirs od
    if \po then do
      if rf~left(1) == 'U' then call writeU od || sep || 'SEQ', blocksFrom(trk, tlist, 1, 1), cp
      else call writeLines od || sep || 'SEQ.txt', deblock(blocksFrom(trk, tlist, 1, 1), rf, lrecl), rf, cp
      iterate
    end
    -- the directory: key 8, data 256 blocks from the first track
    ents = .array~new
    done = .false
    do b over blocksFrom(trk, tlist, 1, 1)
      dd = b[2]
      if dd~length \= 256 then leave
      used = hw(dd, 1)
      p = 3
      do while p - 1 < used
        n = dd~substr(p, 8)
        if n == 'FF'x~copies(8) then do; done = .true; leave; end
        c = dd~subchar(p + 11)~c2d
        ents~append(.array~of(decode(n, cp)~strip('T'), hw(dd, p + 8), dd~subchar(p + 10)~c2d, bit(c, 128)))
        p = p + 12 + 2 * (c // 32)
      end
      if done then leave
    end
    lines = .array~new
    do e over ents
      s = lpad(e[1], 8) 'TTR='e[2]~d2x~right(4, 0) || e[3]~d2x~right(2, 0)
      if e[4] then s = s 'alias'
      lines~append(s)
    end
    call putLines od || sep || '$DIRLIST.txt', lines
    do e over ents
      if e[4] | e[1] == '' | e[1]~pos('/') > 0 | e[1]~pos('\') > 0 then iterate
      fs = fsName(e[1])
      if fs == .nil then do
        .stderr~lineout('fdrread: member' e[1] 'of' name 'not written: the Windows active code page has no character for part of the name')
        iterate
      end
      if rf~left(1) == 'U' then call writeU od || sep || fs, blocksFrom(trk, tlist, e[2] + 1, e[3]), cp
      else call writeLines od || sep || fs'.txt', deblock(blocksFrom(trk, tlist, e[2] + 1, e[3]), rf, lrecl), rf, cp
    end
  end
  call putLines outdir || sep || '$FDRMAP.txt', map
  exit 0

::requires 'xmiread.rex'

::routine mkdirs public       -- make a directory and its parents
  use arg path
  if SysIsFileDirectory(path) then return
  parent = .File~new(path)~parent
  if parent \== .nil, parent \== '', parent \== path then call mkdirs parent
  call SysMkDir path

::routine fsName public       -- a name (UTF-8) as a file name: on Windows in
  use arg name                -- the active code page (see acpName in
  parse source os .           -- xmiread.rex), .nil if it cannot be
  if os~upper~abbrev('WINDOWS') then return acpName(name)
  return name

::routine putLines public     -- write lines (UTF-8) with the platform's
  use arg path, lines         -- line ends
  call SysFileDelete path
  s = .stream~new(path)
  s~open('write replace')
  s~arrayOut(lines)
  s~close

::routine tracksOf public     -- the tracks of the FDR data blocks: a
  use arg blocks              -- directory 'cc hh' -> array of (r, key,
  trk = .directory~new        -- data), and the number of bad images
  bad = 0
  do b over blocks
    p = 1
    do while p + 3 <= b~length
      l2 = hw(b, p + 2)
      if l2 < 4 then leave
      t = sub(b, p + 4, l2 - 4)
      p = p + l2
      q = 1
      recs = .array~new
      cchh = .nil
      do while q + 7 <= t~length
        cc = hw(t, q); hh = hw(t, q + 2); r = t~subchar(q + 4)~c2d
        kl = t~subchar(q + 5)~c2d; dl = hw(t, q + 6)
        if cchh == .nil then cchh = cc hh
        recs~append(.array~of(r, sub(t, q + 8, kl), sub(t, q + 8 + kl, dl)))
        q = q + 8 + kl + dl
      end
      if q - 1 \= t~length then bad = bad + 1
      if cchh \== .nil then do
        if \trk~hasIndex(cchh) then trk[cchh] = .array~new
        do rec over recs; trk[cchh]~append(rec); end
      end
    end
  end
  return .array~of(trk, bad)

::routine sortTracks public   -- the track keys 'cc hh' in track order
  use arg trk
  keys = .array~new
  do k over trk~allIndexes
    parse var k cc hh
    keys~append(cc~right(5, 0) hh~right(5, 0) k)
  end
  out = .array~new
  do k over keys~sort; out~append(k~subword(3)); end
  return out

::routine blocksFrom public   -- data blocks from relative track ti (1-based),
  use arg trk, tlist, ti, r   -- record r, to an EOF record: (key, data)
  out = .array~new
  do while ti <= tlist~items
    recs = .array~new
    if trk~hasIndex(tlist[ti]) then do rec over trk[tlist[ti]]
      if rec[1] >= r & rec[1] > 0 then recs~append(rec)
    end
    -- in record-number order (stable: equal numbers keep their order)
    sorted = .array~new
    do n = 1 to 255
      do rec over recs
        if rec[1] = n then sorted~append(rec)
      end
    end
    do rec over sorted
      if rec[3]~length = 0 then return out
      out~append(.array~of(rec[2], rec[3]))
    end
    ti = ti + 1
    r = 1
  end
  return out

::routine deblock public      -- blocks -> logical records
  use arg bl, rf, lrecl
  lines = .array~new
  do b over bl
    d = b[2]
    if rf~left(1) == 'F' then do
      L = lrecl
      if L = 0 then L = d~length
      do i = 1 to d~length by L; lines~append(sub(d, i, L)); end
    end
    else if rf~left(1) == 'V' then do
      p = 5
      do while p + 3 <= d~length
        l = hw(d, p)
        if l < 4 then leave
        lines~append(sub(d, p + 4, l - 4))
        p = p + l
      end
    end
    else lines~append(d)
  end
  return lines

::routine writeLines public   -- records as text lines; F trailing blanks
  use arg path, recs, rf, cp  -- dropped
  out = .array~new
  do l over recs
    t = decode(l, cp)
    if rf~left(1) == 'F' then t = t~strip('T', ' ')
    out~append(t)
  end
  call putLines path, out

::routine writeU public       -- RECFM=U: WYLBUR edit format if it parses,
  use arg path, bl, cp        -- else raw blocks
  w = wylbur(bl)
  if w \== .nil, w~items > 0 then do
    txt = .array~new
    nums = .array~new
    do x over w
      txt~append(decode(x[2], cp)~strip('T', ' '))
      nums~append(x[1] % 1000 || '.' || (x[1] // 1000)~right(3, 0))
    end
    call putLines path'.txt', txt
    call putLines path'.wylnum', nums
    return .true
  end
  raw = .array~new
  do b over bl; raw~append(b[2]); end
  call writeBin path'.bin', raw
  return .false

::routine wylbur public       -- decode WYLBUR edit format blocks (per G.
  use arg blocks              -- Postpischil's WDCOM in @SERVICE, CBT 860):
  out = .array~new            -- halfword bytes used (high bit = NIH
  do b over blocks            -- format), then lines: line number (4,
    d = b[2]                  -- x1000), length (1; 2 if NIH and X'08'
    if d~length < 2 then return .nil       -- flag), text as groups: byte
    used = hw(d, 1)                        -- bbbbnnnn = b blanks then n
    nih = used >= 32768                    -- non-blank bytes.  Returns
    if nih then used = used - 32768        -- (number, text) pairs, or
    if used > d~length | used < 2 then return .nil   -- .nil if a block
    p = 3                                  -- does not parse
    do while p - 1 < used
      if p + 4 > used then return .nil
      fl = d~subchar(p)~c2d
      num = ((fl // 8)~d2c(1) || d~substr(p + 1, 3))~c2d
      if nih & bit(fl, 8) then do
        ln = hw(d, p + 4); t = p + 6
      end
      else do
        ln = d~subchar(p + 4)~c2d; t = p + 5
      end
      if t - 1 + ln > used then return .nil
      txt = sub(d, t, ln)
      p = t + ln
      if nih & bit(fl, 16) then do         -- raw (uncompressed) line
        out~append(.array~of(num, txt))
        iterate
      end
      line = .mutableBuffer~new
      q = 1
      do while q <= txt~length
        c = txt~subchar(q)~c2d
        nb = c // 16
        line~append('40'x~copies(c % 16) || sub(txt, q + 1, nb))
        q = q + 1 + nb
      end
      if q - 1 \= txt~length then return .nil
      out~append(.array~of(num, line~string))
    end
  end
  return out
