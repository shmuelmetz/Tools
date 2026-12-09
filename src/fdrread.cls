/* fdrread.cls -- the fdrread package: rebuild a disk volume from an FDR full-volume dump on an
   AWS tape and extract its data sets.

Written by Claude (Opus 5.5), 2026-12-08, for Seymour J. Metz (Shmuel).
Split from fdrread.rex into this package 2026-12-09.  The ooRexx version
of fdrread.py; the two write the same files.  The command fdrread.rex is
a wrapper for the routines volume and extractVolume.  Load the routines
with ::requires 'fdrread.cls'; it loads xmiread.cls (AWS tapes, EBCDIC)
wylbur.cls (WYLBUR edit format) and toolutil.cls.  Routines that fail write a message to .stderr and
return .nil.  Needs ooRexx 5 (no classic REXX).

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

/* ------------------------------------------------------------ the volume */

::routine dataFile public     -- the FDR data file of a tape (its contents):
  use arg data, cp            -- the first file between tape marks that is
  do g over awsGroups(data)   -- not all labels (VOL, HDR, EOF); .nil if none
    if g~items = 0 then iterate
    do x over g
      if x~length \= 80 then return g
      if wordpos(decode(x~left(3), cp), 'VOL HDR EOF') = 0 then return g
    end
  end
  return .nil

::routine volume public
  -- Rebuild the volume from an FDR dump on a tape (its contents; name is
  -- the tape's name in messages).  Returns a directory:
  --   LABEL, VTOC    from the dump's header
  --   TRK            the tracks (tracksOf)
  --   LEFTOVER       track images with leftover bytes
  --   DSCBS          the DSCBs (vtoc)
  --   CYLS, TRKCYL   from the format-4 DSCB; .nil and 19 if there is none
  -- or .nil if it is not an FDR dump, with one of these messages:
  --   fdrread: name has no data file
  --   fdrread: name has no track images: not an FDR dump?
  use arg data, cp, name = 'the tape'
  fb = dataFile(data, cp)
  if fb == .nil then do
    .stderr~lineout('fdrread:' name 'has no data file')
    return .nil
  end
  head = fb[1]
  tb = .array~new
  last = fb~items
  if fb[last]~length = 24 then last = last - 1
  do i = 2 to last; tb~append(fb[i]); end
  res = tracksOf(tb)
  if res[1]~items = 0 then do
    .stderr~lineout('fdrread:' name 'has no track images: not an FDR dump?')
    return .nil
  end
  vol = .directory~new
  vol['LABEL'] = decode(head~substr(5, 16), cp)
  vol['VTOC'] = head~substr(21, 4)~c2x~lower
  vol['TRK'] = res[1]
  vol['LEFTOVER'] = res[2]
  vol['DSCBS'] = vtoc(res[1])
  vol['CYLS'] = .nil
  vol['TRKCYL'] = 19
  do d over vol['DSCBS']
    if d[2]~subchar(45)~c2d = 244 then do
      vol['CYLS'] = hw(d[2], 63)
      vol['TRKCYL'] = hw(d[2], 65)
      leave
    end
  end
  return vol

::routine vtoc public         -- the DSCBs (key 44, data 96) of the tracks
  use arg trk                 -- trk, in track order: array of (address
  dscbs = .array~new          -- 'cc hh r', key || data)
  do t over sortTracks(trk)
    do rec over trk[t]
      if rec[2]~length = 44 & rec[3]~length = 96 then
        dscbs~append(.array~of(t rec[1], rec[2] || rec[3]))
    end
  end
  return dscbs

::routine dataSets public     -- the data sets of a volume (from volume): an
  use arg vol, cp             -- array of directories NAME, ORG, PO, RECFM,
  f3 = .directory~new         -- LRECL, BLKSIZE, TRACKS (array of 'cc hh',
  do d over vol['DSCBS']      -- in data set order) and MISSING (tracks
    if d[2]~left(4) == '03030303'x then f3[d[1]] = d[2]   -- not in the
  end                                                    -- dump)
  out = .array~new
  do d over vol['DSCBS']
    x = d[2]
    if x~subchar(45)~c2d \= 241 then iterate
    ds = .directory~new
    ds['NAME'] = decode(x~left(44), cp)~strip('T')
    dsorg = x~subchar(83)~c2d
    ds['RECFM'] = recfmStr(x~subchar(85)~c2d)
    ds['BLKSIZE'] = hw(x, 87)
    ds['LRECL'] = hw(x, 89)
    ds['PO'] = bit(dsorg, 2)
    if ds['PO'] then org = 'PO'
    else if bit(dsorg, 64) then org = 'PS'
    else org = '0x' || dsorg~d2x~lower~strip('L', '0')
    if org == '0x' then org = '0x0'
    ds['ORG'] = org
    ds['TRACKS'] = dsTracks(x, f3, vol['TRKCYL'])
    missing = 0
    do t over ds['TRACKS']
      if \vol['TRK']~hasIndex(t) then missing = missing + 1
    end
    ds['MISSING'] = missing
    out~append(ds)
  end
  return out

::routine dsTracks public     -- the tracks ('cc hh') of the extents of the
  use arg x, f3, trkcyl       -- format-1 DSCB x and its format-3 DSCBs
  exts = .array~new           -- (f3: address 'cc hh r' -> DSCB)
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
  return tlist

::routine mapLine public      -- a data set's line in $FDRMAP.txt
  use arg ds
  return lpad(ds['NAME'], 44) ds['ORG'] 'RECFM='ds['RECFM'] 'LRECL='ds['LRECL'],
         'BLKSIZE='ds['BLKSIZE'] 'tracks='ds['TRACKS']~items 'missing='ds['MISSING']

::routine pdsDirectory public -- the directory of a PDS (key 8, data 256
  use arg trk, tlist, cp      -- blocks from its first track): an array of
  ents = .array~new           -- (name, TT, R, alias?, user data, TTRs in it)
  do b over blocksFrom(trk, tlist, 1, 1)
    dd = b[2]
    if dd~length \= 256 then leave
    used = hw(dd, 1)
    p = 3
    do while p - 1 < used
      n = dd~substr(p, 8)
      if n == 'FF'x~copies(8) then return ents
      c = dd~subchar(p + 11)~c2d
      ents~append(.array~of(decode(n, cp)~strip('T'), hw(dd, p + 8), dd~subchar(p + 10)~c2d, bit(c, 128),,
                            dd~substr(p + 12, 2 * (c // 32)), c % 32 // 4))
      p = p + 12 + 2 * (c // 32)
    end
  end
  return ents

/* ------------------------------------------------------------ extracting */

::routine extractVolume public  -- write each data set of the volume (from
  use arg vol, outdir, cp       -- volume) to outdir/dsname, and the map to
  sep = .File~separator         -- outdir/$FDRMAP.txt
  call mkdirs outdir
  map = .array~new
  do ds over dataSets(vol, cp)
    map~append(mapLine(ds))
    fs = fsName(ds['NAME'])
    if fs == .nil then do
      .stderr~lineout('fdrread:' ds['NAME'] 'not written: the Windows active code page has no' quote(acpLacks(ds['NAME'])))
      iterate
    end
    call extractDataSet vol['TRK'], ds, outdir || sep || fs, cp
  end
  call putLines outdir || sep || '$FDRMAP.txt', map

::routine extractDataSet public -- write a data set (from dataSets) to the
  use arg trk, ds, od, cp       -- directory od: SEQ.txt, or the members
  sep = .File~separator         -- and $DIRLIST.txt
  call mkdirs od
  rf = ds['RECFM']
  tlist = ds['TRACKS']
  if \ds['PO'] then do
    if rf~left(1) == 'U' then call writeU od || sep || 'SEQ', blocksFrom(trk, tlist, 1, 1), cp
    else call writeLines od || sep || 'SEQ.txt', deblock(blocksFrom(trk, tlist, 1, 1), rf, ds['LRECL']), rf, cp
    return
  end
  ents = pdsDirectory(trk, tlist, cp)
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
      .stderr~lineout('fdrread: member' e[1] 'of' ds['NAME'] 'not written: the Windows active code page has no' quote(acpLacks(e[1])))
      iterate
    end
    if rf~left(1) == 'U' then call writeU od || sep || fs, blocksFrom(trk, tlist, e[2] + 1, e[3]), cp, e[5], e[6]
    else call writeLines od || sep || fs'.txt', deblock(blocksFrom(trk, tlist, e[2] + 1, e[3]), rf, ds['LRECL']), rf, cp
  end

/* ------------------------------------------------------------ tracks and records */

::routine fsName public       -- a name (UTF-8) as a file name: on Windows in
  use arg name                -- the active code page (see acpName in
  parse source os .           -- xmiread.cls), .nil if it cannot be
  if os~upper~abbrev('WINDOWS') then return acpName(name)
  return name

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

::routine writeU public       -- RECFM=U: WYLBUR edit format (wylText, in
  use arg path, bl, cp, ud = .nil, ttrs = 0   -- wylbur.cls; ud and ttrs
  data = .array~new                 -- from the directory entry, if a
  do b over bl; data~append(b[2]); end   -- member) to path.txt with the
  w = wylText(data, ud, ttrs)          -- line numbers in path.wylnum, else
  if w \== .nil then do             -- raw blocks to path.bin
    call writeWylbur path, w, cp
    return .true
  end
  raw = .array~new
  do b over bl; raw~append(b[2]); end
  call writeBin path'.bin', raw
  return .false

::requires 'xmiread.cls'
::requires 'wylbur.cls'
::requires 'toolutil.cls'
