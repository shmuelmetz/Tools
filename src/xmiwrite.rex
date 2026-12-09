/* xmiwrite.rex -- write a TSO XMIT (NETDATA) file of a partitioned data set.

Written by Claude (Opus 5.5), 2026-12-08, for Seymour J. Metz (Shmuel).
The ooRexx version of xmiwrite.py; the two write the same files.  The
layouts it follows are documented in xmiread.rex and xmiwrite.py, and
the routines that read tapes and unloads come from xmiread.rex, which
must be in the same directory.  Needs ooRexx 5 (no classic REXX).

usage: rexx xmiwrite.rex source out.xmi [DSN=name] [FILE=n] [ADD=dir]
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
          - an AWS virtual tape with FILE=n: tape file n must be an
            IEBCOPY unload; its records are wrapped unchanged, so the
            directory, statistics and user data are kept as they are.
  ADD=    with FILE=n, a directory of members (as above) to add to the
          tape's unload.  The unload is then rebuilt, keeping each
          original member's records and directory user data (ISPF
          statistics, IEBUPDTX SSI and TIMES ...) as they were; the added
          members get statistics as above, or none with STATS=NO.  The
          tape's RECFM must be F or FB, with no notes.  The unload's
          aliases are kept, pointing to their members; the directory's
          $DIRLIST.txt can add more, as above.  An added member whose
          name is already in the unload is not written.
  DSN=    the data set name recorded in the file (INMDSNAM); RECEIVE
          offers it as the default name.  Default: the source's name.
  FROM=, TO=  origin and destination node.user (INMR01); default
          NODE.USER for both.  RECEIVE does not check them.

Return code 1 if any member was not written.
*/
  -- Loaded with ::requires, only the public routines are wanted; then
  -- the program itself must not run.
  parse source . how .
  if how == 'REQUIRES' then return
  args = splitArgs(arg(1))
  opts = .directory~new
  opts['DSN'] = ''; opts['FILE'] = ''; opts['ADD'] = ''; opts['STATS'] = 'YES'
  opts['CP'] = '037'; opts['LRECL'] = '80'; opts['BLKSIZE'] = '3120'
  opts['RECFM'] = 'FB'; opts['FROM'] = 'NODE.USER'; opts['TO'] = 'NODE.USER'
  opts['ID'] = ''
  pos = .array~new
  do a over args
    parse var a k '=' v
    if a~pos('=') > 0, opts~hasIndex(k~upper) then opts[k~upper] = v
    else pos~append(a)
  end
  if pos~items \= 2 then do
    .stderr~lineout('usage: rexx xmiwrite.rex source out.xmi [DSN=name] [FILE=n] [ADD=dir]')
    .stderr~lineout('                         [CP=nnn|file] [LRECL=80] [BLKSIZE=3120] [RECFM=FB]')
    .stderr~lineout('                         [STATS=YES|NO] [FROM=node.user] [TO=node.user]')
    .stderr~lineout('                         [ID=userid]')
    exit 1
  end
  src = pos[1]
  cp = loadCodepage(opts['CP'])
  if cp == .nil then exit 1
  ec = encoder(cp)
  if SysIsFileDirectory(src) then res = fromDir(src, opts, ec, cp)
  else if opts['FILE'] \== '' then res = fromTape(src, opts, cp, ec)
  else do
    .stderr~lineout('xmiwrite: the source must be a directory, or a tape with FILE=n')
    exit 1
  end
  if res == .nil then exit 1
  recs = res[1]; attrs = res[2]; failed = res[3]
  dsn = opts['DSN']
  if dsn == '' then do
    parse value .File~new(src)~name with dsn '.'
  end
  size = 0
  do r over recs; size = size + r~length; end
  ctl = control(ec, opts, dsn, attrs, size)
  call writeBin pos[2], .array~of(netdata(ctl, recs))
  if failed > 0 then exit 1
  exit 0

::requires 'xmiread.rex'

/* ------------------------------------------------------------ encoding */

::routine encoder public      -- the reverse of code page cp: a directory
  use arg cp                  -- UTF-8 character -> EBCDIC byte
  ec = .directory~new
  do b = 255 to 0 by -1                    -- the lowest byte wins
    u = cp['UTF8'][b + 1]
    if u \== 'EFBFBD'x then ec[u] = b~d2c(1)
  end
  return ec

::routine encode public       -- UTF-8 text -> EBCDIC: .array~of(bytes), or
  use arg s, ec               -- .array~of(.nil, the character not in ec)
  out = .mutableBuffer~new
  p = 1
  do while p <= s~length
    c = s~subchar(p)~c2d
    select
      when c < 128 then n = 1
      when c >= 240 then n = 4
      when c >= 224 then n = 3
      when c >= 192 then n = 2
      otherwise n = 1
    end
    ch = s~substr(p, n)
    if \ec~hasIndex(ch) then return .array~of(.nil, ch)
    out~append(ec[ch])
    p = p + n
  end
  return .array~of(out~string)

::routine encs public         -- encode text known to be in the code page
  use arg s, ec
  return encode(s, ec)[1]

/* ------------------------------------------------------------ NETDATA */

::routine tu public           -- a text unit (xmiread layout 3)
  use arg key, vals
  out = key~x2c || vals~items~d2c(2)
  do v over vals
    out = out || v~length~d2c(2) || v
  end
  return out

::routine netdata public      -- segment the records (layout 1) into
  use arg control, data       -- 80-byte card images
  out = .mutableBuffer~new
  do i = 1 to control~items - 1
    call put out, control[i], .true
  end
  do r over data
    call put out, r, .false
  end
  call put out, control[control~items], .true
  pad = (80 - out~length // 80) // 80
  out~append('40'x~copies(pad))
  return out~string

::routine put public
  use arg out, rec, ctl
  first = .true
  do forever
    piece = rec~left(min(253, rec~length))
    rec = rec~substr(piece~length + 1)
    fl = 0
    if first then fl = fl + 128
    if rec == '' then fl = fl + 64
    if ctl then fl = fl + 32
    out~append((piece~length + 2)~d2c(1) || fl~d2c(1) || piece)
    first = .false
    if rec == '' then leave
  end

::routine control public      -- the control records (layout A of
  use arg ec, opts, dsn, attrs, size       -- xmiwrite.py); INMR06 last
  parse value opts['FROM'] with fnode '.' fuid
  parse value opts['TO'] with tnode '.' tuid
  if fuid == '' then fuid = 'USER'
  if tuid == '' then tuid = 'USER'
  now = .DateTime~new
  ftime = now~year || now~month~right(2, 0) || now~day~right(2, 0) ||,
          now~hours~right(2, 0) || now~minutes~right(2, 0) || now~seconds~right(2, 0)
  r01 = e('INMR01') || tu('0042', .array~of(80~d2c(2))),
        || tu('1011', .array~of(e(fnode))) || tu('1012', .array~of(e(fuid))),
        || tu('1001', .array~of(e(tnode))) || tu('1002', .array~of(e(tuid))),
        || tu('1024', .array~of(e(ftime))) || tu('102F', .array~of(1~d2c(1)))
  quals = .array~new
  do q over dsn~makeArray('.')
    quals~append(e(q))
  end
  r02a = e('INMR02') || 1~d2c(4) || tu('1028', .array~of(e('IEBCOPY'))),
         || tu('102C', .array~of(size~d2c(4))) || tu('003C', .array~of('0200'x)),
         || tu('8012', .array~of('00'x)) || tu('0042', .array~of(attrs['LRECL']~d2c(4))),
         || tu('0030', .array~of(attrs['BLKSIZE']~d2c(4))),
         || tu('0049', .array~of(attrs['RECFM']~d2c(1) || '00'x)),
         || tu('000C', .array~of(attrs['DIR']~d2c(3))) || tu('0002', quals)
  r02b = e('INMR02') || 1~d2c(4) || tu('1028', .array~of(e('INMCOPY'))),
         || tu('102C', .array~of(size~d2c(4))) || tu('003C', .array~of('4000'x)),
         || tu('0042', .array~of(32756~d2c(4))) || tu('0030', .array~of(3120~d2c(4))),
         || tu('0049', .array~of('4802'x))
  r03 = e('INMR03') || tu('102C', .array~of(size~d2c(4))) || tu('003C', .array~of('4000'x)),
        || tu('0042', .array~of(80~d2c(2))) || tu('0049', .array~of('0001'x))
  return .array~of(r01, r02a, r02b, r03, e('INMR06'))

e: return encs(arg(1)~upper, ec)

/* ------------------------------------------------------------ the unload */

::routine ceil public         -- ceiling of a / b, for a >= 0
  use arg a, b
  return (a + b - 1) % b

::routine cells public        -- 3390 cells one block occupies (layout B)
  use arg kl, dl
  c = 10
  if kl > 0 then c = c + 9 + ceil(kl + 6 * ceil(kl + 6, 232), 34)
  return c + 9 + ceil(dl + 6 * ceil(dl + 6, 232), 34)

::class Track public          -- hand out 3390 block addresses in order
::attribute trk get
::method init
  expose trk r used
  trk = 0; r = 0; used = 0
::method place                -- -> .array~of(CC, HH, R, TTR)
  expose trk r used
  use arg kl, dl
  c = cells(kl, dl)
  if used + c > 1729 | r = 255 then do
    trk = trk + 1; r = 0; used = 0
  end
  r = r + 1
  used = used + c
  abs = 1 * 15 + trk                       -- START_CC 1, 15 tracks/cylinder
  return .array~of(abs % 15, abs // 15, r, trk * 256 + r)

::routine pdate public        -- a date -> packed 0CYYDDDF (layout 7)
  use arg d
  c = d~year >= 2000
  return ('0' || c || (d~year // 100)~right(2, 0) || d~yearDay~right(3, 0) || 'F')~x2c

::routine stats public        -- ISPF statistics made now (layout B)
  use arg n, now, userid
  n = min(n, 65535)
  return '010000'x || now~seconds~right(2, 0)~x2c || pdate(now) || pdate(now),
         || (now~hours~right(2, 0) || now~minutes~right(2, 0))~x2c,
         || n~d2c(2) || n~d2c(2) || 0~d2c(2) || userid

::routine unload public       -- IEBCOPY unload records for members, an
  use arg members, recfm, lrecl, blksize, userid, aliases = (.array~new)
                              -- array of arrays (name8, records, user
                              -- data), sorted; user data .nil: ISPF
                              -- statistics made now.  aliases: arrays
                              -- (alias8, main8, user data), each main
                              -- one of the members; user data .nil:
                              -- the main member's
  now = .DateTime~new
  trk = .Track~new
  uds = .array~new
  do m over members
    if m[3] == .nil then uds~append(stats(m[2]~items, now, userid))
    else uds~append(m[3])
  end
  -- the directory: members and aliases in name order; an alias entry
  -- has the X'80' bit and its main member's TTR
  byname = .directory~new                -- name8 -> (main8 or .nil, ud)
  do i = 1 to members~items
    byname[members[i][1]] = .array~of(.nil, uds[i])
  end
  do a over aliases
    ud = a[3]
    if ud == .nil then ud = byname[a[2]][2]
    byname[a[1]] = .array~of(a[2], ud)
  end
  names = byname~allIndexes~sort
  -- directory blocks hold up to 254 bytes of entries (12 + user data
  -- each), the end entry included; the sizes do not depend on the TTRs
  groups = .array~new
  cur = .array~new
  used = 0
  do i = 1 to names~items + 1
    if i <= names~items then size = 12 + byname[names[i]][2]~length
    else size = 12
    if used + size > 254 then do
      groups~append(cur); cur = .array~new; used = 0
    end
    cur~append(i)
    used = used + size
  end
  groups~append(cur)
  ndir = groups~items
  do ndir; trk~place(8, 256); end
  data = .array~new
  ttrs = .directory~new
  per = blksize % lrecl
  do i = 1 to members~items
    recs = members[i][2]
    first = .nil
    do j = 1 to recs~items by per
      blk = .mutableBuffer~new
      do x = j to min(j + per - 1, recs~items); blk~append(recs[x]); end
      a = trk~place(0, blk~length)
      if first == .nil then first = a[4]
      data~append(hdr(a, blk~length) || blk~string)
    end
    a = trk~place(0, 0)
    if first == .nil then first = a[4]
    data~append(hdr(a, 0))
    ttrs[members[i][1]] = first
  end
  ents = .array~new
  do n over names
    e = byname[n]
    if e[1] == .nil then
      ents~append(n || ttrs[n]~d2c(3) || (e[2]~length % 2)~d2c(1) || e[2])
    else
      ents~append(n || ttrs[e[1]]~d2c(3) || (128 + e[2]~length % 2)~d2c(1) || e[2])
  end
  ents~append('FF'x~copies(8) || '00000000'x)       -- a full entry, as IEBCOPY writes
  dblocks = .array~new
  do g over groups
    body = .mutableBuffer~new
    do i over g; body~append(ents[i]); end
    key = ents[g[g~items]]~left(8)                     -- the last name in the block
    blk = ((body~length + 2)~d2c(2) || body~string)~left(256, '00'x)
    dblocks~append('00'x~copies(9) || '08'x || 256~d2c(2) || key || blk)
  end
  dirrecs = .array~new
  do i = 1 to dblocks~items by 11
    r = .mutableBuffer~new
    do x = i to min(i + 10, dblocks~items); r~append(dblocks[x]); end
    dirrecs~append(r~string)
  end
  -- the directory's EOF: a zero prefix, DL=0, at the end of the last
  -- directory record (as in CBT Tape Files 860 and 861)
  dirrecs[dirrecs~items] = dirrecs[dirrecs~items] || '00'x~copies(12)
  ntrk = trk~trk + 1
  dev = '3030200f00007ff80d0c000fe5a20000225000000002007d00bc000000800000be003b03db240000'x
  r1 = '00'x || 'CA6D0F'x || '0200'x || blksize~d2c(2) || lrecl~d2c(2) || recfm~d2c(1),
       || '000000'x || 3120~d2c(2) || dev
  endabs = 15 + ntrk - 1
  r2 = ('01000000ff0000008f03b000048af0d8'x || '00'x~copies(6) || 1~d2c(2) || 0~d2c(2),
       || (endabs % 15)~d2c(2) || (endabs // 15)~d2c(2) || ntrk~d2c(2))~left(276, '00'x)
  out = .array~of(r1, r2)
  do r over dirrecs; out~append(r); end
  do r over data; out~append(r); end
  return .array~of(out, ndir)

::routine hdr public          -- a data block's prefix (layout 5): F M BB
  use arg a, dl               -- CC HH R KL DL
  return '00000000'x || a[1]~d2c(2) || a[2]~d2c(2) || a[3]~d2c(1) || '00'x || dl~d2c(2)

/* ------------------------------------------------------------ sources */

::routine readDir public      -- members of a directory: .array~of(members,
  use arg path, lrecl, ec, wantStats       -- failures); user data .nil
  if wantStats then ud = .nil              -- asks unload for statistics,
  else ud = ''                             -- '' is none
  blank = encs(' ', ec)
  members = .array~new
  failed = 0
  call SysFileTree path || .File~separator || '*', 'f.', 'FO'
  names = .array~new
  do i = 1 to f.0
    fn = filespec('N', f.i)
    ext = fn~right(4)
    if (ext == '.txt' | ext == '.bin') & fn \== '$DIRLIST.txt' then names~append(fn)
  end
  names = names~sort
  seen = .set~new
  both = .set~new
  do fn over names
    stem = fn~left(fn~length - 4)
    if seen~hasIndex(stem) then both~put(stem)
    seen~put(stem)
  end
  do stem over both~allIndexes~sort
    .stderr~lineout('xmiwrite: member' stem 'not written: both' stem'.txt and' stem'.bin exist')
    failed = failed + 1
  end
  do fn over names
    ext = fn~right(4)
    name = fn~left(fn~length - 4)
    why = ''
    if both~hasIndex(name) then iterate
    en = encode(name, ec)
    if en[1] == .nil then why = 'its name has a character the code page lacks'
    else if en[1]~length < 1 | en[1]~length > 8 then why = 'its name is not 1-8 characters'
    recs = .array~new
    full = path || .File~separator || fn
    if why == '' & ext == '.bin' then do         -- raw records, as BIN=YES writes
      raw = readFile(full)
      if raw~length // lrecl \= 0 then why = 'its length is not a multiple of LRECL='lrecl
      else do i = 1 to raw~length by lrecl
        recs~append(raw~substr(i, lrecl))
      end
    end
    else if why == '' then do
      -- only CR LF or LF end a line (U+0085, EBCDIC NL, is data)
      lines = readFile(full)~makeArray('0A'x)
      do n = 1 to lines~items
        ln = lines[n]
        if ln~right(1) == '0D'x then ln = ln~left(ln~length - 1)
        b = encode(ln, ec)
        if b[1] == .nil then do
          why = 'line' n 'has' quote(b[2]) || ', not in the code page'
          leave
        end
        if b[1]~length > lrecl then do
          why = 'line' n 'is longer than LRECL='lrecl
          leave
        end
        recs~append(b[1]~left(lrecl, blank))
      end
    end
    if why \== '' then do
      .stderr~lineout('xmiwrite: member' name 'not written:' why)
      failed = failed + 1
      iterate
    end
    members~append(.array~of(en[1]~left(8, blank), recs, ud))
  end
  return .array~of(members, failed)

::routine readAliases public  -- the aliases in a directory's $DIRLIST.txt,
  use arg path, ec            -- as xmiread writes it: each line that ends
                              -- "  alias of MAIN" makes its first word an
                              -- alias of MAIN.  .array~of(aliases, failures),
                              -- each alias .array~of(alias8, main8, .nil)
  out = .array~new
  failed = 0
  fn = path || .File~separator || '$DIRLIST.txt'
  if \SysFileExists(fn) then return .array~of(out, 0)
  blank = encs(' ', ec)
  mark = '  alias of '
  do ln over readFile(fn)~makeArray('0A'x)
    if ln~right(1) == '0D'x then ln = ln~left(ln~length - 1)
    p = ln~lastPos(mark)
    if p = 0 | ln~word(1) == '' then iterate
    name = ln~word(1)
    main = ln~substr(p + mark~length)~strip
    ea = encode(name, ec)[1]; em = encode(main, ec)[1]
    if ea == .nil | em == .nil then do
      .stderr~lineout('xmiwrite: alias' name 'not written: a name has a character the code page lacks')
      failed = failed + 1
      iterate
    end
    if main == '?' then do
      .stderr~lineout('xmiwrite: alias' name 'not written: its member is not known')
      failed = failed + 1
      iterate
    end
    if ea~length < 1 | ea~length > 8 | em~length < 1 | em~length > 8 then do
      .stderr~lineout('xmiwrite: alias' name 'not written: a name is not 1-8 characters')
      failed = failed + 1
      iterate
    end
    out~append(.array~of(ea~left(8, blank), em~left(8, blank), .nil))
  end
  return .array~of(out, failed)

::routine checkAliases public -- the aliases whose main member is written and
  use arg aliases, members, cp  -- whose name is not a member's or another
                              -- alias's: .array~of(aliases, failures)
  names = .set~new
  do m over members; names~put(m[1]); end
  seen = .set~new
  out = .array~new
  failed = 0
  do a over aliases
    why = ''
    if \names~hasIndex(a[2]) then
      why = 'its member' decode(a[2], cp)~strip('T', ' ') 'is not written'
    else if names~hasIndex(a[1]) | seen~hasIndex(a[1]) then
      why = 'a member or alias has its name'
    if why \== '' then do
      .stderr~lineout('xmiwrite: alias' decode(a[1], cp)~strip('T', ' ') 'not written:' why)
      failed = failed + 1
      iterate
    end
    seen~put(a[1])
    out~append(a)
  end
  return .array~of(out, failed)

::routine quote public        -- a character as Python shows it: 'c'
  return "'" || arg(1) || "'"

::routine sortMembers public  -- members sorted by EBCDIC name
  use arg members
  byname = .directory~new
  do m over members; byname[m[1]] = m; end
  out = .array~new
  do n over byname~allIndexes~sort; out~append(byname[n]); end
  return out

::routine fromDir public
  use arg path, opts, ec, cp
  lrecl = opts['LRECL']; blksize = opts['BLKSIZE']
  select
    when opts['RECFM']~upper == 'F' then recfm = 128
    when opts['RECFM']~upper == 'FB' then recfm = 144
    otherwise recfm = .nil
  end
  if recfm == .nil | blksize // lrecl \= 0 | blksize > 32760 then do
    .stderr~lineout('xmiwrite: RECFM= must be F or FB, and BLKSIZE= a multiple of LRECL= up to 32760')
    return .nil
  end
  if recfm = 128 then blksize = lrecl
  res = readDir(path, lrecl, ec, opts['STATS']~upper \== 'NO')
  members = sortMembers(res[1])
  ra = readAliases(path, ec)
  ca = checkAliases(ra[1], members, cp)
  failed = res[2] + ra[2] + ca[2]
  userid = encs(opts['ID']~upper~left(min(8, opts['ID']~length)), ec)~left(10, encs(' ', ec))
  u = unload(members, recfm, lrecl, blksize, userid, ca[1])
  attrs = .directory~new
  attrs['RECFM'] = recfm; attrs['LRECL'] = lrecl; attrs['BLKSIZE'] = blksize; attrs['DIR'] = u[2]
  return .array~of(u[1], attrs, failed)

::routine tapeMembers public  -- the members of an F/FB unload: an array
  use arg recs, r1, cp        -- of arrays (name8, records, user data),
                              -- and its aliases: arrays (alias8, main8,
                              -- user data); .array~of(members, aliases)
  ext = extents(recs[2])
  rest = .array~new
  do i = r1['HDRS'] + 1 to recs~items; rest~append(recs[i]); end
  blocks = blocksOf(rest)
  res = directory(blocks, cp)
  ents = res[1]; k = res[2]
  tc = r1['TRKCYL']
  do e over ents
    if e['NOTES'] > 0 then do
      .stderr~lineout('xmiwrite: ADD= needs an unload with no notes')
      return .nil
    end
  end
  byttr = .directory~new
  do e over ents
    if \e['ALIAS'] then byttr[e['TTR']] = e
  end
  aliases = .array~new
  do e over ents
    if \e['ALIAS'] then iterate
    if \byttr~hasIndex(e['TTR']) then do
      .stderr~lineout("xmiwrite: ADD= cannot keep alias X'"e['EBCDIC']~c2x"': no member has its TTR")
      return .nil
    end
    aliases~append(.array~of(e['EBCDIC'], byttr[e['TTR']]['EBCDIC'], e['UD']))
  end
  -- skip the EOF after the directory, but not an empty member's EOF
  do while k <= blocks~items
    if blocks[k][3]~length \= 0 then leave
    t = ttrOf(blocks[k][1], ext, tc)
    if t \== .nil, byttr~hasIndex(t) then leave
    k = k + 1
  end
  L = r1['LRECL']
  out = .array~new
  cur = .nil
  do i = k to blocks~items
    h = blocks[i][1]; d = blocks[i][3]
    if cur == .nil then cur = .array~of(ttrOf(h, ext, tc), .array~new)
    if d~length = 0 then do
      if cur[1] == .nil | \byttr~hasIndex(cur[1]) then do
        .stderr~lineout('xmiwrite: the member at TTR' cur[1]~d2x~right(6, 0) 'is not in the directory')
        return .nil
      end
      e = byttr[cur[1]]
      rs = .array~new
      do b over cur[2]
        do x = 1 to b~length by L; rs~append(b~substr(x, L)); end
      end
      out~append(.array~of(e['EBCDIC'], rs, e['UD']))
      cur = .nil
    end
    else cur[2]~append(d)
  end
  if out~items \= byttr~items then do
    .stderr~lineout('xmiwrite: the directory has' byttr~items 'members, the unload' out~items)
    return .nil
  end
  return .array~of(out, aliases)

::routine fromTape public
  use arg path, opts, cp, ec
  data = readFile(path)
  if data == .nil then return .nil
  if \isAws(data) then do
    .stderr~lineout('xmiwrite:' path 'is not an AWS tape')
    return .nil
  end
  tf = tapeFiles(data, cp)[2]
  n = opts['FILE']
  if \n~dataType('W') then n = 0
  if n < 1 | n > tf~items then do
    .stderr~lineout('xmiwrite: the tape has files 1-'tf~items)
    return .nil
  end
  f = tf[n]
  recs = tapeRecords(f['BLOCKS'], labelR1(f['HDR2']))
  r1 = .nil
  if recs~items > 0 then r1 = copyr1(recs[1])
  if r1 == .nil then do
    .stderr~lineout('xmiwrite: tape file' n 'is not an IEBCOPY unload')
    return .nil
  end
  attrs = .directory~new
  attrs['RECFM'] = r1['RECFM']; attrs['LRECL'] = r1['LRECL']
  failed = 0
  if opts['ADD'] \== '' then do
    keyl = recs[1]~subchar(12)~c2d
    if r1['RECFM']~d2c(1)~bitAnd('C0'x) \== '80'x | keyl \= 0 then do
      .stderr~lineout('xmiwrite: ADD= needs a tape unload with RECFM F or FB and no keys')
      return .nil
    end
    tm = tapeMembers(recs, r1, cp)
    if tm == .nil then return .nil
    members = tm[1]; aliases = tm[2]
    res = readDir(opts['ADD'], r1['LRECL'], ec, opts['STATS']~upper \== 'NO')
    failed = res[2]
    have = .set~new
    do m over members; have~put(m[1]); end
    do a over aliases; have~put(a[1]); end
    do m over res[1]
      if have~hasIndex(m[1]) then do
        .stderr~lineout('xmiwrite: member' decode(m[1], cp)~strip('T', ' ') 'not written: the unload already has it')
        failed = failed + 1
      end
      else members~append(m)
    end
    members = sortMembers(members)
    ra = readAliases(opts['ADD'], ec)
    do a over ra[1]; aliases~append(a); end
    ca = checkAliases(aliases, members, cp)
    failed = failed + ra[2] + ca[2]
    userid = encs(opts['ID']~upper~left(min(8, opts['ID']~length)), ec)~left(10, encs(' ', ec))
    if bit(r1['RECFM'], 16) then blksize = r1['BLKSIZE']
    else blksize = r1['LRECL']
    u = unload(members, r1['RECFM'], r1['LRECL'], blksize, userid, ca[1])
    attrs['BLKSIZE'] = blksize; attrs['DIR'] = u[2]
    return .array~of(u[1], attrs, failed)
  end
  rest = .array~new
  do i = r1['HDRS'] + 1 to recs~items; rest~append(recs[i]); end
  ndir = 0
  do b over blocksOf(rest)
    if b[2]~length = 8 & b[3]~length = 256 then ndir = ndir + 1
  end
  attrs['BLKSIZE'] = r1['BLKSIZE']; attrs['DIR'] = ndir
  return .array~of(recs, attrs, failed)
