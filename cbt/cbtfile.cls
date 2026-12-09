/* cbtfile.cls -- the cbtfile package: build a CBT Tape submission, a PDS
of 80-byte records archived as an XMIT file, with the same structure as
the other CBT Tape files: an @FILEnnn member describing it, a $README, a
$LICENSE, and PC files (release zips) folded into FB-80 members, as the
CBT Tape's File 001 describes ("We sometimes fold zip files as FB-80").

Written by Claude (Opus 5.5), 2026-12-09, for Seymour J. Metz (Shmuel).
The command cbtfile.rex is a wrapper for the routine build.  Needs
ooRexx 5.0 or later with RexxUtil, and xmiwrite.cls from ../src (which
loads xmiread.cls and toolutil.cls); not for OREXX or TSO/E REXX.  It
does not use CATCH or THROW, which need ooRexx 5.3: the installed rexx
is 5.2.  The routines write a message to .stderr and return .nil if
they cannot go on; the messages are

  cbtfile: cannot open path
  cbtfile: path, line n: the line has k columns, and no blank to wrap at
  cbtfile: path, line n: "H|" header lines must come first
  cbtfile: path, line n: a "|" header line comes after the "-" separator
  cbtfile: path, line n: the line is k columns, over the 55 of the @FILE box
  cbtfile: path is not a zip file, or its comment is not empty
  cbtfile: member name m is not 1 to 8 characters
  cbtfile: the same member name m is given twice

and xmiwrite's own messages (a character not in the code page, for
instance).

Description source (the @FILEnnn text): one line of the box a line.
  H|text   a header line: "FILE nnn text" after the JCL comment mark
  |text    a header continuation line, indented to match (before the
           separator only); "|" alone is a blank line anywhere
  -        the dashed separator that ends the header
  text     a body line, indented five; an empty line is a blank one
Every line becomes 80 columns, ending "*   FILE nnn", as in the CBT
Tape's own @FILE members; nnn is filled in by the CBT Tape's editor.

$README and $LICENSE are the files as they are, in the code page of the
XMIT file, with these changes for EBCDIC (in the rule for contexts with
no UTF-8): the author's name with its Hebrew becomes "Seymour J. Metz
(Shmuel)", and the Hebrew abbreviation zayin-lamed becomes z"l; a line
over 80 columns is wrapped at its last blank that fits, the rest
indented two more than the line.
*/
  return

::routine fileBox public      -- description source lines -> @FILEnnn
  use arg path                -- lines (80 columns each), or .nil
  raw = readFile(path)
  if raw == .nil then return cannotOpen(path)
  sep = '//*     ' || '- '~copies(28)~strip('T') || '     '
  out = .array~new
  head = .true
  lines = raw~makeArray('0A'x)
  do n = 1 to lines~items
    ln = lines[n]~strip('T', '0D'x)
    select
      when ln~left(2) == 'H|' then do
        if \head then return fail(path', line' n': "H|" header lines must come first')
        t = '//***FILE nnn' ln~substr(3)
      end
      when ln == '-' then do
        t = sep; head = .false
      end
      when ln == '|' then t = '//*'
      when ln~left(1) == '|' & head then t = '//*           ' || ln~substr(2)
      when ln~left(1) == '|' then
        return fail(path', line' n': a "|" header line comes after the "-" separator')
      otherwise do
        if ln == '' then t = '//*'
        else t = '//*     ' || ln
      end
    end
    if t~length > 68 then
      return fail(path', line' n': the line is' t~length - 13 'columns, over the 55 of the @FILE box')
    out~append(t~left(68) || '*   FILE nnn')
  end
  return out

::routine ebcdicText public   -- a text file's lines, for EBCDIC: name
  use arg path, width = 80    -- forms changed, lines wrapped; or .nil
  raw = readFile(path)
  if raw == .nil then return cannotOpen(path)
  heb = 'Seymour J. Metz (H: Shmuel' 'D7A9D79ED795D790D79C'x 'D791D79F'x,
        'D79CD799D799D791D799D7A9'x 'D795D79CD790D794'x || ')'
  raw = raw~changeStr(heb, 'Seymour J. Metz (Shmuel)')
  raw = raw~changeStr('D796D7B4D79C'x, 'z"l')           -- zayin gershayim lamed
  out = .array~new
  lines = raw~makeArray('0A'x)
  do n = 1 to lines~items
    ln = lines[n]~strip('T', '0D'x)~strip('T')
    ind = ln~verify(' ') - 1
    if ind < 0 then ind = 0
    first = .true
    do while utf8Len(ln) > width
      cut = 0                              -- last blank that fits
      do p = 1 to ln~length
        if ln~subchar(p) == ' ' & utf8Len(ln~left(p - 1)) <= width & p > ind + 1 then cut = p
      end
      if cut = 0 then
        return fail(path', line' n': the line has' utf8Len(ln) 'columns, and no blank to wrap at')
      out~append(ln~left(cut - 1)~strip('T'))
      ln = ' '~copies(ind + 2) || ln~substr(cut)~strip('L')
    end
    out~append(ln)
  end
  if out~items > 0, out[out~items] == '' then out~delete(out~items)
  return out

::routine foldZip public      -- a zip file's bytes, padded to a multiple
  use arg path, lrecl = 80    -- of lrecl by its comment (so unzip reads
  z = readFile(path)          -- it as it was), or .nil
  if z == .nil then return cannotOpen(path)
  n = z~length
  if n < 22 then return fail(path 'is not a zip file, or its comment is not empty')
  if z~substr(n - 21, 4) \== '504B0506'x | z~right(2) \== '0000'x then
    return fail(path 'is not a zip file, or its comment is not empty')
  k = (lrecl - n // lrecl) // lrecl
  return z~left(n - 2) || k~d2c(2)~reverse || ' '~copies(k)

::routine build public        -- stage the members in dir and write the
  use arg out, dsn, desc, readmes, license, zips, cp = '037', dir
  -- readmes, zips: arrays of (member, path); dir: a scratch directory,
  -- emptied first.  Returns 1 if xmiwrite left a member out (its message
  -- given), else 0; or .nil.
  sep = .File~separator
  call SysFileTree dir || sep || '*', 'f.', 'FO'
  do i = 1 to f.0; call SysFileDelete f.i; end
  call mkdirs dir
  seen = .set~new
  box = fileBox(desc)
  if box == .nil then return .nil
  members = .array~of(.array~of('@FILENNN', 'txt', box))
  do r over readmes
    t = ebcdicText(r[2])
    if t == .nil then return .nil
    members~append(.array~of(r[1], 'txt', t))
  end
  t = ebcdicText(license)
  if t == .nil then return .nil
  members~append(.array~of('$LICENSE', 'txt', t))
  do z over zips
    b = foldZip(z[2])
    if b == .nil then return .nil
    members~append(.array~of(z[1], 'bin', b))
  end
  do m over members
    if m[1]~length < 1 | m[1]~length > 8 then
      return fail('member name' m[1] 'is not 1 to 8 characters')
    if seen~hasIndex(m[1]~upper) then
      return fail('the same member name' m[1] 'is given twice')
    seen~put(m[1]~upper)
    path = dir || sep || m[1] || '.' || m[2]
    if m[2] == 'bin' then do
      if writeBin(path, .array~of(m[3])) == .nil then return cannotOpen(path)
    end
    else call putLines path, m[3]
  end
  opts = .directory~new
  opts['DSN'] = dsn; opts['FILE'] = ''; opts['ADD'] = ''; opts['STATS'] = 'YES'
  opts['CP'] = cp; opts['LRECL'] = '80'; opts['BLKSIZE'] = '3120'
  opts['RECFM'] = 'FB'; opts['FROM'] = 'NODE.USER'; opts['TO'] = 'NODE.USER'
  opts['ID'] = ''
  table = loadCodepage(cp)
  if table == .nil then return .nil
  res = xmit(dir, opts, table)
  if res == .nil then return .nil
  if writeBin(out, .array~of(res[1])) == .nil then return cannotOpen(out)
  return res[2] > 0

::routine fail
  use arg msg
  .stderr~lineout('cbtfile:' msg)
  return .nil

::routine cannotOpen
  use arg path
  return fail('cannot open' path)

::requires '../src/xmiwrite.cls'
