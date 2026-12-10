/* pdfxref.cls -- the pdfxref package: catalog of PDF manual libraries
(IBM indexed PDF packages and loose folders of PDFs): file, form code
(order number), title and section, for several products and releases
side by side; search across them, and open a manual in a chosen viewer.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: pdfxref.py (Python).  Needs ooRexx 5.3 or later (CATCH
and THROW); not for OREXX or TSO/E REXX.

The class Catalog (methods build, libraries, query, select and open) and
the public routines do the work; they return data and THROW the condition
USER PdfxrefError (DESCRIPTION: the message), and never print.  Load them
with ::requires pdfxref.cls.  The command pdfxref.rex is a wrapper for
them; its comment describes the catalog and the commands.

The descriptions the package gives (k, root, path and the like stand for
the actual values):

  no catalog: CAT= is not given, and PDFXREF is not set
                                            (Catalog, when made)
  BUILD kind k is not TOC or FOLDER         (build)
  no 1.READ_ME_FIRST*TOC.htm or 1.*Open_Me_First.html in root
                                            (build, kind TOC)
  cannot open path                          (a TOC page or library file)
  url names no form code                    (track)
  curl is not on the PATH                   (check)
  no library product release in catdir      (library, changelevel)
  pdftotext is not on the PATH              (changetext, build)
  no texts for product release in catdir; BUILD it again
                                            (search: a library built
                                            by an older pdfxref)
  no manual matches MANUALS='keys'          (search)
  cannot compile REGEX='p': at offset n: PCRE2's message   (search)
  REGEX='p' in file: matching failed on line n: PCRE2's message
                                            (search: a match or
                                            resource limit, e.g.)
If ooRexx cannot load the native library rxpcre2 (pcre2.cls), the
::requires fails with ooRexx's own message.
  pdftotext cannot read path: message       (changetext)
  git is not on the PATH                    (changetext)
  git diff failed: message                  (changetext)

pdfxref.rex adds these, where what is the words asked for, with PROD=
and REL= if given (the routine wanted):

  no libraries in catdir                    (LIST, CONTENTS)
  no library matches what                   (CONTENTS)
  no page matches what                      (SEARCH; what is WORDS=,
                                            PHRASE=, REGEX=, MANUALS=,
                                            PROD= and REL= as given)
  k libraries match what; narrow with PROD= or REL=
  k libraries are in catdir; narrow with PROD= or REL=
                                            (CONTENTS; the libraries
                                            are listed first)
  no manual matches what                    (QUERY, OPEN, CHANGETEXT)
  k manuals match what; narrow with PROD=, REL= or a full form code
                                            (OPEN, CHANGETEXT; the
                                            manuals are listed first)
  nothing is tracked in catdir              (CHECK)
  key is not a form code without its edition or a pattern; to
    compare two manuals, name both          (CHANGETEXT)
  only one edition of base is present: form (CHANGETEXT)
  no manual with two editions matches what  (CHANGETEXT, a pattern)

It writes the description after 'pdfxref: ' to .stderr and ends with
return code 1.
*/

/* ------------------------------------------------------------ catalog */

::class Catalog public        -- a directory of library files; a hit is an
                              -- array (product, release, root, row)
::attribute directory get

::method init
  expose directory
  use arg directory
  if directory == '' then throw user PdfxrefError description 'no catalog: CAT= is not given, and PDFXREF is not set'

::method build                -- catalog the PDFs under root (kind TOC or
  expose directory            -- FOLDER) and bring its texts up to date:
                              -- array (file written, Library, texts: array
                              -- (extracted, current, failed))
  use arg kind, product, release, root
  root = .File~new(root)~absolutePath
  select case kind~upper
    when 'TOC' then rows = buildToc(root)
    when 'FOLDER' then rows = buildFolder(root)
    otherwise throw user PdfxrefError description ('BUILD kind' kind~upper 'is not TOC or FOLDER')
  end
  .File~new(directory)~makeDirs
  path = directory || .File~separator || libName(product, release)
  lib = .Library~new(product, release, root, rows)
  lib~write(path)
  texts = extractTexts(textDir(directory, product, release), lib)
  return .array~of(path, lib, texts)

::method search               -- the pages of the libraries prod and rel
  expose directory            -- select (and of the manuals that the keys
  use strict arg words = '', phrase = '', regex = '', prod = '', rel = '', manuals = ''
  w = tokens(words)           -- in manuals select, as select does) that
  if w == '' then w = .array~new  -- hold every word of words, the words of
  else w = w~makeArray(' ')   -- phrase in sequence, and a line regex (a
  ph = tokens(phrase)         -- Perl-compatible regular expression, PCRE2
  look = w~copy               -- in UTF-8) matches, ignoring case: arrays
  if ph \== '' then look~append(ph~word(1))  -- (product, release, row, page,
  chosen = .set~new           -- line) in library, file and page order
  do k over manuals~makeArray(' ')
    if k == '' then iterate
    do h over self~select(k, prod, rel)
      chosen~put(h[1] || '00'x || h[2] || '00'x || h[4][1])
    end
  end
  if manuals~strip('B', ' ') \== '' & chosen~items = 0 then
    throw user PdfxrefError description ("no manual matches MANUALS='"manuals"'")
  pat = .nil
  if regex \== '' then do
    pat = .PCRE2~new(regex, 'iu')
  catch user PCRE2Error
    msg = condition('O')~description
    head = "cannot compile pattern '"regex"': "
    throw user PdfxrefError description ("cannot compile REGEX='"regex"':" msg~substr(head~length + 1))
  end
  hits = .array~new
  do lib over self~libraries(prod, rel)
    tdir = textDir(directory, lib~product, lib~release)
    if \.File~new(tdir)~isDirectory then throw user PdfxrefError description -
      ('no texts for' lib~product lib~release 'in' directory'; BUILD it again')
    have = .set~new~~putAll(filesIn(tdir))
    cands = .set~new
    do r over lib~rows
      if r[5] \== 'yes' | \have~hasIndex(textName(r[1])) then iterate
      if chosen~items > 0 then
        if \chosen~hasIndex(lib~product || '00'x || lib~release || '00'x || r[1]) then iterate
      cands~put(textName(r[1]))
    end
    do r over lib~rows
      n = textName(r[1])
      if \cands~hasIndex(n) then iterate
      data = fileText(tdir || .File~separator || n)
      low = data~lower
      ok = .true
      do t over look
        if low~pos(t) = 0 then do; ok = .false; leave; end
      end
      if \ok then iterate
      lines = .nil
      if pat \== .nil then do
        lines = .table~new
        do h over pat~lines(data)
          lines[h[1]] = h[2] - 1   -- 0-based, as searchText counts
        end
      catch user PCRE2Error
        msg = condition('O')~description
        head = "pattern '"regex"': "
        throw user PdfxrefError description ("REGEX='"regex"' in" n":" msg~substr(head~length + 1))
      end
      if lines \== .nil then if lines~items = 0 then iterate
      do pl over searchText(data, w, ph, lines)
        hits~append(.array~of(lib~product, lib~release, r, pl[1], pl[2]))
      end
    end
  end
  return hits

::method libraries            -- the libraries prod and rel select (ignoring
  expose directory            -- case), sorted by product and release
  use strict arg prod = '', rel = ''
  call SysFileTree directory || .File~separator || '*.tsv', 'f.', 'FO'
  files = .array~new; keys = .array~new
  do i = 1 to f.0; files~append(f.i); keys~append(f.i~lower); end
  libs = .array~new
  keys2 = .array~new
  do p over sortKeyed(files, keys)
    lib = .Library~read(p)
    if prod \== '' & lib~product~lower \== prod~lower then iterate
    if rel \== '' & lib~release~lower \== rel~lower then iterate
    libs~append(lib)
    keys2~append(lib~product~lower || '00'x || lib~release~lower)
  end
  return sortKeyed(libs, keys2)

::method query                -- hits in which every term occurs in file,
  use strict arg terms, prod = '', rel = ''   -- form or title, by title
  low = .array~new
  do t over terms; low~append(t~lower); end
  hits = .array~new; keys = .array~new
  do h over hitsOf(self~libraries(prod, rel))
    r = h[4]
    hay = (r[1] || '09'x || r[2] || '09'x || r[3])~lower
    ok = 1
    do t over low
      if hay~pos(t) = 0 then do; ok = 0; leave; end
    end
    if \ok then iterate
    hits~append(h)
    keys~append(r[3]~lower || '00'x || h[1]~lower || '00'x || h[2]~lower || '00'x || r[1]~lower)
  end
  return sortKeyed(hits, keys)

::method select               -- the present manuals key names; a bare form
  use strict arg key, prod = '', rel = ''     -- code: the newest only
  k = key~lower
  hits = .array~new
  do h over hitsOf(self~libraries(prod, rel))
    r = h[4]
    f = r[2]~lower; n = r[1]~lower
    if r[5] \== 'yes' then iterate
    if isPattern(key) then do
      if matches(key, r) then hits~append(h)
    end
    else if f == k | f~startsWith(k'-') | n == k | n~substr(n~lastPos('/') + 1) == k then
      hits~append(h)
  end
  if hits~items > 0 & isBaseForm(key) then do
    top = -1
    do h over hits; top = max(top, edition(h[4][2])); end
    keep = .array~new
    do h over hits
      if edition(h[4][2]) = top then keep~append(h)
    end
    hits = keep
  end
  keys = .array~new
  do h over hits
    keys~append(h[1]~lower || '00'x || h[2]~lower || '00'x || h[4][1]~lower)
  end
  return sortKeyed(hits, keys)

::method bases                -- the base form codes of the present manuals
  use strict arg pattern, prod = '', rel = ''   -- pattern matches, in order
  s = .set~new
  do h over hitsOf(self~libraries(prod, rel))
    r = h[4]
    if r[5] == 'yes' & edition(r[2]) >= 0 then
      if matches(pattern, r) then s~put(r[2]~left(r[2]~lastPos('-') - 1))
  end
  return s~allIndexes~sort

::method editions             -- one present manual for each edition of the
  use strict arg key, prod = '', rel = ''       -- base form code key, newest
  k = key~lower'-'                              -- first
  hits = .array~new; keys = .array~new
  do h over hitsOf(self~libraries(prod, rel))
    r = h[4]
    if r[5] == 'yes' & r[2]~lower~startsWith(k) then do
      hits~append(h)
      keys~append((99 - edition(r[2]))~right(2, 0) || '00'x || h[1]~lower || '00'x -
        || h[2]~lower || '00'x || r[1]~lower)
    end
  end
  out = .array~new; seen = .set~new
  do h over sortKeyed(hits, keys)
    if \seen~hasIndex(h[4][2]) then do
      seen~put(h[4][2])
      out~append(h)
    end
  end
  return out

::method changetext           -- what changed in the text from the manual of
  use strict arg old, new, lines = .false  -- hit old to that of hit new:
  sep = .File~separator       -- git diff's lines, by word (by line if
  tmp = tempDir()             -- lines); an empty array if nothing did
  made = .array~new; names = .array~new
  do
    do p over .array~of(.array~of('old', old), .array~of('new', new))
      call SysMkDir tmp || sep || p[1]
      made~append(tmp || sep || p[1])
      names~append(p[1]'/'label(p[2])'.txt')
      path = tmp || sep || p[1] || sep || label(p[2])'.txt'
      f = .stream~new(path)
      f~open('write replace')
      f~charOut(manualText(fullPath(p[2])))
      f~close
      made~append(path)
    end
    if lines then how = ''; else how = '--word-diff=plain'
    out = .array~new; err = .array~new
    address system 'git -C "'tmp'" diff --no-index --no-color --no-ext-diff' how names[1] names[2] -
      with output using (out) error using (err)
    if rc > 1 then do
      if SysSearchPath('PATH', 'git') == '' & SysSearchPath('PATH', 'git.exe') == '' then
        throw user PdfxrefError description 'git is not on the PATH'
      throw user PdfxrefError description ('git diff failed:' firstLine(err))
    end
    res = .array~new
    do s over out; res~append(s~strip('T', '0d'x)); end
    return res
  finally
    do i = made~items to 1 by -1
      if made[i]~endsWith('.txt') then call SysFileDelete made[i]
      else call SysRmDir made[i]
    end
    call SysRmDir tmp
  end

::method contents             -- start the browser on the table of contents
  use strict arg lib, browser = ''     -- of an IBM package's library; its
  toc = .array~new                     -- path
  do t over tocNames()
    call SysFileTree lib~root || .File~separator || t, 'toc.', 'FO'
    do i = 1 to toc.0; toc~append(toc.i); end
  end
  if toc~items = 0 then throw user PdfxrefError description ('no' tocNames()~makeString('L', ' or ') 'in' lib~root)
  toc~sort
  call launch toc[1], browser
  return toc[1]

::method open                 -- start the viewer on a hit's file; its path
  use strict arg hit, viewer = ''
  path = fullPath(hit)
  call launch path, viewer
  return path

::method tracked               -- the tracking list: arrays (url, local
  expose directory              -- file or '')
  path = directory || .File~separator || trackFile()
  out = .array~new
  if \SysFileExists(path) then return out
  do l over fileText(path)~makeArray('0A'x)
    l = l~strip('T', '0D'x)
    if l~strip == '' | l~left(1) == '#' then iterate
    parse var l u '09'x loc '09'x
    out~append(.array~of(u, loc))
  end
  return out

::method track                  -- add url (a PDF whose file name has a
  expose directory              -- form code) to the tracking list, with the
  use arg url, local = ''       -- local copy; an entry for the same base
  form = urlForm(url)           -- form code is replaced.  Returns the form
  if form == '' then throw user PdfxrefError description (url 'names no form code')
  if local \== '' then local = .File~new(local)~absolutePath
  base = form~left(form~lastPos('-') - 1)
  keep = .array~new
  do e over self~tracked
    f = urlForm(e[1])
    if f~left(f~lastPos('-') - 1) \== base then keep~append(e)
  end
  keep~append(.array~of(url, local))
  keyed = .array~new
  do e over keep; keyed~append(urlForm(e[1]) || '00'x || e[1] || '09'x || e[2]); end
  .File~new(directory)~makeDirs
  lines = .array~of('# pdfxref tracking list: url TAB local copy')
  do k over keyed~sort; lines~append(k~substr(k~pos('00'x) + 1)); end
  f = .stream~new(directory || .File~separator || trackFile())
  f~open('write replace')
  do l over lines; f~charout(l || '0A'x); end
  f~close
  return form

::method check                  -- for each tracked manual, probe's row;
  rows = .array~new             -- and whether all are current, with the
  ok = .true                    -- same size as the copy where one is given
  do e over self~tracked
    r = probe(e[1], e[2])
    rows~append(r)
    if r[2] \== 'current' | (r[5] \== '' & r[5] \== 'same size') then ok = .false
  end
  return .array~of(rows, ok)

::method library                -- the one library of product and release
  expose directory              -- (ignoring case)
  use arg product, release
  libs = self~libraries(product, release)
  if libs~items = 0 then throw user PdfxrefError description ('no library' product release 'in' directory)
  return libs[1]

::method changelevel            -- what changed from library (p1, r1) to
  use arg p1, r1, p2, r2        -- (p2, r2): arrays (mark, old form, new
  old = manuals(self~library(p1, r1))      -- form, title), by title
  new = manuals(self~library(p2, r2))      -- (see pdfxref.rex)
  ks = .set~new
  ks~putAll(old~allIndexes); ks~putAll(new~allIndexes)
  out = .array~new; keys = .array~new
  do k over ks
    o = old[k]; n = new[k]
    select
      when n == .nil then d = .array~of('-', o[2], '', o[3])
      when o == .nil then d = .array~of('+', '', n[2], n[3])
      when edition(n[2]) > edition(o[2]) then d = .array~of('>', o[2], n[2], n[3])
      when edition(n[2]) < edition(o[2]) then d = .array~of('<', o[2], n[2], n[3])
      otherwise iterate
    end
    out~append(d)
    if d[2] \== '' then f = d[2]; else f = d[3]
    keys~append(d[4]~lower || '00'x || f)
  end
  return sortKeyed(out, keys)

::class Library public        -- one product and release: root and rows
::attribute product
::attribute release
::attribute root
::attribute rows

::method init
  expose product release root rows
  use strict arg product, release, root, rows

::method write
  expose product release root rows
  use strict arg path
  tab = '09'x; nl = '0a'x
  call SysFileDelete path
  f = .stream~new(path)
  f~open('write replace')
  f~charout('#root' || tab || root || nl)
  f~charout('#library' || tab || product || tab || release || nl)
  f~charout(header() || nl)
  do r over rows
    line = .mutableBuffer~new
    do i = 1 to r~items
      if i > 1 then line~append(tab)
      line~append(r[i]~changeStr(tab, ' '))
    end
    f~charout(line~string || nl)
  end
  f~close

::method read class           -- the Library in a library file
  use strict arg path
  text = fileText(path)
  lib = self~new('', '', '', .array~new)
  do l over text~makeArray('0a'x)
    if l == '' | l == header() then iterate
    c = l~makeArray('09'x)
    select
      when c[1] == '#root' then lib~root = c[2]~string
      when c[1] == '#library' then do
        lib~product = c[2]~string; lib~release = c[3]~string
      end
      when c[1]~left(1) == '#' then nop
      otherwise do
        do i = c~items + 1 to 7; c[i] = ''; end    -- older files: 6
        lib~rows~append(c)
      end
    end
  end
  return lib

::method counts               -- "rows missing extra": rows, listed but
  expose rows                 -- missing, present but not in TOC
  miss = 0; extra = 0
  do r over rows
    if r[5] == 'MISSING' then miss += 1
    if r[4] == '(not in TOC)' then extra += 1
  end
  return rows~items miss extra

/* ------------------------------------------------------------ BUILD */

::routine header public
  return 'file' || '09'x || 'form' || '09'x || 'title' || '09'x ||,
         'section' || '09'x || 'present' || '09'x || 'form_source' || '09'x || 'updated'

::routine tocNames public     -- the table of contents of an IBM indexed PDF
  return .array~of('1.READ_ME_FIRST*TOC.htm', '1.*Open_Me_First.html')  -- package: z/OS's, z/VM's

::routine buildToc public     -- rows for an indexed PDF package
  use arg root
  tocs = .array~new
  do t over tocNames()
    call SysFileTree root || .File~separator || t, 'toc.', 'FO'
    do i = 1 to toc.0; tocs~append(toc.i); end
  end
  if tocs~items = 0 then throw user PdfxrefError description ('no' tocNames()~makeString('L', ' or ') 'in' root)
  tocs~sort
  rows = tocRows(cp1252(fileText(tocs[1])))
  present = .set~new~~putAll(pdfsUnder(root, .false))
  listed = .set~new
  out = .array~new
  do r over rows                          -- r: section title form file updated
    listed~put(r[4])
    if present~hasIndex(r[4]) then p = 'yes'; else p = 'MISSING'
    u = r[5]                              -- no TOC date: the PDF's own
    if u == '' & p == 'yes' then u = pdfInfo(root || .File~separator || r[4])[2]
    out~append(.array~of(r[4], r[3], r[2], r[1], p, 'TOC', u))
  end
  extra = .array~new
  do n over present
    if \listed~hasIndex(n) then extra~append(n)
  end
  extra~sort
  do n over extra
    out~append(looseRow(root, n, '(not in TOC)'))
  end
  return sortRows(out)

::routine buildFolder public  -- rows for a directory of PDFs, subdirectories
  use arg root                -- included
  names = pdfsUnder(root, .true)~sort
  out = .array~new
  do n over names
    out~append(looseRow(root, n, n~left(max(n~lastPos('/') - 1, 0))))
  end
  return sortRows(out)

::routine sortRows public
  use arg rows
  keys = .array~new
  do r over rows; keys~append(r[1]~lower); end
  return sortKeyed(rows, keys)

::routine pdfsUnder public    -- relative paths (with /) of the PDFs in root,
  use arg root, deep          -- or under it if deep; names beginning with .
  sep = .File~separator       -- skipped, as Python's glob skips them
  if deep then opts = 'FOS'; else opts = 'FO'
  call SysFileTree root || sep || '*.pdf', 'f.', opts
  out = .array~new
  do i = 1 to f.0
    rel = f.i~substr(root~length + 2)~changeStr(sep, '/')
    if ('/'rel)~pos('/.') > 0 then iterate
    out~append(rel)
  end
  return out

::routine looseRow public     -- the row of a PDF that no TOC describes
  use arg root, rel, section
  path = root || .File~separator || rel~changeStr('/', .File~separator)
  form = formIn(rel~substr(rel~lastPos('/') + 1)~changeStr('_', ' '))
  if form \== '' then src = 'file name'
  else do
    form = pdfForm(path)
    if form \== '' then src = 'front matter'; else src = ''
  end
  info = pdfInfo(path)          -- the PDF's Title, or where that is no
  title = info[1]               -- title, the first page's, else the file's
  if junkTitle(title) then do   -- name without .pdf; its updated date, the
    title = pageTitle(path)     -- PDF's (pdfInfo)
    if title == '' then do
      title = rel~substr(rel~lastPos('/') + 1)
      if title~lower~endsWith('.pdf') then title = title~left(title~length - 4)
    end
  end
  return .array~of(rel, form, title, section, 'yes', src, info[2])

::routine junkTitle public    -- whether a PDF's Title is no title: empty,
  use arg t                   -- 'untitled', or one word (a file or member
  t = t~strip('B', ' ' || '090d'x)   -- name such as HPRF480 or JREF.ps)
  return t == '' | t~lower == 'untitled' | t~pos(' ') = 0

::routine pageTitle public    -- the title on the first page: of its first
  use arg path                -- six non-blank lines, those that look like a
  best = ''; n = 0            -- title (titleLike), the longest (in bytes;
  do line over runCmd('pdftotext -enc UTF-8 -f 1 -l 1 "'path'" -')  -- the
    s = line~strip('B', ' ' || '090d0c'x)       -- first of equals); or ''
    if s == '' then iterate
    n = n + 1
    if n > 6 then leave
    if titleLike(s) & s~length > best~length then best = s
  end
  return best

::routine titleLike public    -- whether a line could be a title: no form
  use arg s                   -- code, at most 80 bytes, and at least half
  if formIn(s) \== '' | s~length > 80 then return .false  -- its non-blank
  letters = 0                                 -- bytes letters (A-Z, a-z)
  do i = 1 to s~length
    if s~subchar(i)~verify('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') = 0 then
      letters = letters + 1
  end
  return 2 * letters >= s~length - s~countStr(' ')

::routine tocRows public      -- [section, title, form, file, updated] for
  use arg text                -- each PDF the TOC lists, in order.  z/OS's:
  low = text~lower            -- a row of (anything,) title, order number
  rows = .array~new           -- and file; a row whose order number is
  section = ''; heading = ''  -- 'Order number' heads a section.  z/VM's: a
  p = 1                       -- row of order number, title, a link to the
  do forever                  -- file, and the month it was updated; an
    s = low~pos('<tr', p)     -- <h3> heads a section
    h = low~pos('<h3', p)
    if s = 0 & h = 0 then leave
    if h > 0 & (s = 0 | h < s) then do
      e = low~pos('</h3>', h + 3)
      if e = 0 then do; p = h + 3; iterate; end
      heading = cellText(text~substr(h, e + 5 - h))
      p = e + 5
      iterate
    end
    e = low~pos('</tr>', s + 3)
    if e = 0 then do; p = s + 3; iterate; end
    p = e + 5
    row = text~substr(s, e + 5 - s)
    rlow = row~lower
    raw = .array~new; c = .array~new
    q = 1
    do forever
      a = rlow~pos('<td', q); if a = 0 then leave
      b = rlow~pos('</td>', a + 3); if b = 0 then leave
      raw~append(row~substr(a, b + 5 - a))
      c~append(cellText(raw~lastItem))
      q = b + 5
    end
    if raw~items = 4 then do
      link = hrefOf(raw[3])         -- (& does not short-circuit)
      if link == .nil then link = ''
      if c[1] \== '' & formIn(c[1]) == c[1] & link~lower~endsWith('.pdf') then do
        rows~append(.array~of(heading, c[2], c[1], unescape(link), month(c[4])))
        iterate
      end
    end
    if c~items >= 4 then c = .array~of(c[2], c[3], c[4])
    if c~items < 3 then iterate
    title = c[1]; form = c[2]; fname = c[3]
    if form == 'Order number' then section = title
    else if fname~lower~endsWith('.pdf') then
      rows~append(.array~of(section, title, form, fname, ''))
  end
  return rows

::routine hrefOf public       -- the value of the first href="..." in s
  use arg s                   -- (any case), or .nil
  a = s~lower~pos('href="')
  if a = 0 then return .nil
  b = s~pos('"', a + 6)
  if b = 0 then return .nil
  return s~substr(a + 6, b - a - 6)

::routine month public        -- 'September 2026' as 2026-09; anything else
  use arg s                   -- as it is
  months = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'
  if s~words \= 2 | s~countStr(' ') \= 1 then return s
  parse var s m y
  m = months~wordPos(m~left(3)~lower~upper(1, 1))
  if m = 0 | y~length \= 4 | y~verify('0123456789') > 0 then return s
  return y'-'m~right(2, 0)

::routine cp1252 public       -- Windows-1252 text as UTF-8; the five
  use arg s                   -- unassigned bytes as U+FFFD
  if s~verify(xrange('00'x, '7f'x)) = 0 then return s
  hi = '20AC FFFD 201A 0192 201E 2026 2020 2021 02C6 2030 0160 2039 0152 FFFD 017D FFFD',
       'FFFD 2018 2019 201C 201D 2022 2013 2014 02DC 2122 0161 203A 0153 FFFD 017E 0178'
  out = .mutableBuffer~new
  do i = 1 to s~length
    b = s~subchar(i)~c2d
    select
      when b < 128 then out~append(s~subchar(i))
      when b < 160 then out~append(utf8(hi~word(b - 127)~x2d))
      otherwise out~append(utf8(b))
    end
  end
  return out~string

::routine utf8 public         -- code point n (below 10000x) in UTF-8
  use arg n
  if n < 128 then return n~d2c
  if n < 2048 then return (192 + n % 64)~d2c || (128 + n // 64)~d2c
  return (224 + n % 4096)~d2c || (128 + n % 64 // 64)~d2c || (128 + n // 64)~d2c

::routine cellText public     -- text of one <td>: tags removed, entities
  use arg c                   -- decoded, blanks collapsed
  out = .mutableBuffer~new
  p = 1
  do forever
    a = c~pos('<', p)
    if a = 0 then leave
    b = c~pos('>', a + 1)
    if b = 0 then leave
    if b = a + 1 then do                  -- '<>' is not a tag
      out~append(c~substr(p, b + 1 - p)); p = b + 1; iterate
    end
    out~append(c~substr(p, a - p))
    p = b + 1
  end
  out~append(c~substr(p))
  return unescape(out~string)~translate('     ', '090d0a0c0b'x)~space(1)

::routine formIn public       -- the first form code in s, as a whole word:
  use arg s                   -- 1-2 capitals, 2-3 digits, '-', 4 digits,
  upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'    -- '-', 1-2 digits; or ''
  word = upper || 'abcdefghijklmnopqrstuvwxyz0123456789_'
  dig = '0123456789'
  len = s~length
  do i = 1 to len
    if upper~pos(s~substr(i, 1)) = 0 then iterate
    if i > 1 then if word~pos(s~substr(i - 1, 1)) > 0 then iterate
    j = formEnd(s, i, upper)
    if j = 0 then iterate
    if j <= len then if word~pos(s~substr(j, 1)) > 0 then iterate
    return s~substr(i, j - i)
  end
  return ''

::routine formEnd             -- where a form code starting at i in s ends
  use arg s, i, letters       -- (the position after it), or 0; letters: the
  dig = '0123456789'          -- characters allowed in its prefix
  j = i
  nl = run(s, j, letters); if nl < 1 | nl > 2 then return 0
  j += nl
  nd = run(s, j, dig); if nd < 2 | nd > 3 then return 0
  j += nd
  if s~substr(j, 1) \== '-' then return 0
  j += 1
  if run(s, j, dig) \= 4 then return 0
  j += 4
  if s~substr(j, 1) \== '-' then return 0
  j += 1
  nd = run(s, j, dig); if nd < 1 | nd > 2 then return 0
  return j + nd

::routine isBaseForm public   -- whether key is a form code with no suffix
  use arg key                 -- (either case): SA22-7832
  return formEnd(key || '-0', 1, 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') = key~length + 3

::routine edition public      -- the edition number of a form code (-1 if
  use arg form                -- it has none)
  if form == '' | formEnd(form, 1, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ') \= form~length + 1 then return -1
  return form~substr(form~lastPos('-') + 1) + 0

::routine run                 -- how many characters of set start s at j
  use arg s, j, set
  if j > s~length then return 0
  k = s~verify(set, , j)
  if k = 0 then return s~length - j + 1
  return k - j

::routine runCmd public       -- stdout of a command as an array of lines
  use arg cmd
  out = .array~new; err = .array~new
  address system cmd with output using (out) error using (err)
  return out

::routine pdfInfo public      -- (Title, date) of a PDF (pdfinfo): date is
  use arg path                -- its ModDate, else its CreationDate, as
  title = ''; mod = ''; cre = ''   -- yyyy-mm-dd; '' where it has none
  do line over runCmd('pdfinfo -isodates "'path'"')
    parse var line k ':' v
    v = v~strip('B', ' ' || '090d'x)
    d = v~left(10)
    isDate = d~length = 10 & d~subchar(5) == '-' & d~subchar(8) == '-' &,
      (d~left(4) || d~substr(6, 2) || d~substr(9, 2))~verify('0123456789') = 0
    select
      when k == 'Title' then title = v
      when k == 'ModDate' & isDate then mod = d
      when k == 'CreationDate' & isDate then cre = d
      otherwise nop
    end
  end
  if mod == '' then mod = cre
  return .array~of(title, mod)

::routine pdfForm public      -- the first form code in the first four
  use arg path                -- pages, or ''
  do line over runCmd('pdftotext -l 4 "'path'" -')
    f = formIn(line)
    if f \== '' then return f
  end
  return ''

/* ------------------------------------------------------------ catalog helpers */

::routine libName public      -- file name of a library: product_release.tsv,
  use arg product, release    -- unsafe characters _
  ok = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.+-'
  n = product'_'release
  bad = n~verify(ok)
  do while bad > 0
    n = n~overlay('_', bad)
    bad = n~verify(ok, , bad + 1)
  end
  return n'.tsv'

::routine hitsOf public       -- (product, release, root, row) for each row
  use arg libs
  hits = .array~new
  do l over libs
    do r over l~rows
      hits~append(.array~of(l~product, l~release, l~root, r))
    end
  end
  return hits

/* ------------------------------------------------------------ CHECK */

::routine trackFile public
  return 'track.txt'

::routine urlForm public      -- the form code in the file name at the end
  use arg url                 -- of url, or ''
  return formIn(url~substr(url~lastPos('/') + 1))

::routine head public         -- IBM's answer to a request for url's
  use arg url                 -- headers, by curl: (status, size, date
  out = .array~new; err = .array~new   -- yyyy-mm-dd); status 0 if
  address system 'curl -sIL --max-time 30 "'url'"' with output using (out) error using (err)
  if out~items = 0 & rc \= 0 then do  -- there is no answer
    if SysSearchPath('PATH', 'curl') == '' & SysSearchPath('PATH', 'curl.exe') == '' then
      throw user PdfxrefError description 'curl is not on the PATH'
  end
  months = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'
  status = 0; size = ''; date = ''
  do line over out
    line = line~strip('T', '0D'x)
    parse var line k ':' v
    select
      when line~left(5) == 'HTTP/' then do
        status = line~word(2); size = ''; date = ''
      end
      when k~lower == 'content-length' then size = v~strip
      when k~lower == 'last-modified' then do
        parse var v . dd mon yyyy .
        m = months~wordPos(mon)
        if m > 0 then date = yyyy'-'m~right(2, 0)'-'dd~right(2, 0)
      end
      otherwise nop
    end
  end
  if status \= 200 then do; size = ''; date = ''; end
  return .array~of(status, size, date)

::routine probe public        -- (form, state, IBM size, IBM date, local)
  use arg url, local          -- for a tracked manual (see pdfxref.rex)
  form = urlForm(url)
  h = head(url)
  base = form~left(form~lastPos('-') - 1)
  ed = form~substr(form~lastPos('-') + 1)
  select
    when h[1] = 200 then state = 'current'
    when h[1] = 0 then state = 'no answer'
    otherwise state = 'HTTP' h[1]
  end
  do e = ed + 1 to ed + 2
    nf = base'-'e~right(ed~length, 0)
    if head(url~changeStr(form, nf))[1] = 200 then state = 'newer:' nf
  end
  there = ''
  if local \== '' then do
    select
      when \SysFileExists(local) then there = 'missing'
      when h[2] \== '', .File~new(local)~length = h[2] then there = 'same size'
      otherwise there = 'size differs ('.File~new(local)~length')'
    end
  end
  return .array~of(form, state, h[2], h[3], there)

/* ------------------------------------------------------------ CHANGELEVEL */

::routine manuals public      -- a library's rows by manual: the base form
  use arg lib                 -- code, else 'file:' and the file's name in
  out = .directory~new        -- lower case; where a library has a manual
  do r over lib~rows          -- twice, the newest edition
    if edition(r[2]) >= 0 then k = r[2]~left(r[2]~lastPos('-') - 1)
    else k = 'file:' || r[1]~substr(r[1]~lastPos('/') + 1)~lower
    if \out~hasIndex(k) then out[k] = r
    else if edition(r[2]) > edition(out[k][2]) then out[k] = r
  end
  return out

::routine showChangeLevel public  -- mark, old form, new form and title in
  use arg rows                -- columns
  w2 = 0; w3 = 0
  do r over rows; w2 = max(w2, r[2]~length); w3 = max(w3, r[3]~length); end
  lines = .array~new
  do r over rows
    lines~append((r[1] || '  ' || r[2]~left(w2) || '  ' || r[3]~left(w3) || '  ' || r[4])~strip('T', ' '))
  end
  return lines

/* ------------------------------------------------------------ SEARCH */

::routine textDir public      -- the directory of a library's texts:
  use arg directory, product, release      -- product_release.text
  n = libName(product, release)
  return directory || .File~separator || n~left(n~length - 4) || '.text'

::routine textName public     -- the file holding the text of the PDF at rel
  use arg rel                 -- (/ as __)
  return rel~changeStr('/', '__') || '.txt'

::routine filesIn public      -- the names of the files in dir
  use arg dir
  call SysFileTree dir || .File~separator || '*', 'f.', 'FO'
  out = .array~new
  do i = 1 to f.0; out~append(filespec('N', f.i)); end
  return out

::routine ligatures public    -- the ligatures of Unicode's Alphabetic
  return .array~of(-          -- Presentation Forms (U+FB00-FB06) in UTF-8,
    .array~of('EFAC80'x, 'ff'), .array~of('EFAC81'x, 'fi'), -   -- and their
    .array~of('EFAC82'x, 'fl'), .array~of('EFAC83'x, 'ffi'), -  -- letters
    .array~of('EFAC84'x, 'ffl'), .array~of('EFAC85'x, 'st'), .array~of('EFAC86'x, 'st'))

::routine extractTexts public -- bring the texts of a library's present PDFs
  use arg tdir, lib           -- up to date (pdftotext, UTF-8, Unix line
  sep = .File~separator       -- ends; a form feed begins each page after
  .File~new(tdir)~makeDirs    -- the first; ligatures spelled out): array
  rowOf = .directory~new      -- (extracted, current, failed).  A text is
  do r over lib~rows          -- current if it is not older than its PDF;
    if r[5] == 'yes' then rowOf[textName(r[1])] = r  -- texts of PDFs no
  end                         -- longer in the library are removed
  do n over filesIn(tdir)
    if \rowOf~hasIndex(n) then call SysFileDelete tdir || sep || n
  end
  made = 0; kept = 0; failed = 0
  do n over rowOf~allIndexes~sort
    pdf = lib~root || sep || rowOf[n][1]~changeStr('/', sep)
    txt = tdir || sep || n
    if SysFileExists(txt) then
      if SysGetFileDateTime(txt) >>= SysGetFileDateTime(pdf) then do
        kept += 1; iterate
      end
    out = .array~new; err = .array~new
    address system 'pdftotext -enc UTF-8 -eol unix "'pdf'" "'txt'"' with output using (out) error using (err)
    if rc = 0 then do
      made += 1
      data = fileText(txt); new = data
      do l over ligatures(); new = new~changeStr(l[1], l[2]); end
      if new \== data then do
        f = .stream~new(txt); f~open('write replace'); f~charOut(new); f~close
      end
    end
    else do
      if SysSearchPath('PATH', 'pdftotext') == '' & SysSearchPath('PATH', 'pdftotext.exe') == '' then
        throw user PdfxrefError description 'pdftotext is not on the PATH'
      failed += 1
      call SysFileDelete txt
    end
  end
  return .array~of(made, kept, failed)

::routine nonWord public      -- the bytes that are not part of a word: all
  return xrange('00'x, '2F'x) || xrange('3A'x, '40'x) || xrange('5B'x, '60'x) -
      || xrange('7B'x, '7F'x) -- below 80x but letters and digits

::routine tokens public       -- the words of s: runs of letters, digits and
  use arg s                   -- non-ASCII bytes, A-Z in lower case, joined
  nw = nonWord()              -- by single blanks
  return s~lower~translate(' '~copies(nw~length), nw)~space(1)

::routine searchText public   -- the pages of one text that qualify: arrays
  use arg data, words, phrase, hits      -- (page, excerpt).  words: tokens
  ps = .array~new; page = 1   -- each on the page; phrase: tokens in
  i = 0                       -- sequence on the page; hits: .nil, or a
  do s over data~makeArray('0a'x)        -- table line number -> the 0-based
    i += 1                    -- position of REGEX's match (then the page must
    n = s~countStr('0c'x)     -- hold one of those lines).  The excerpt is
    if n > 0 | ps~items = 0 then do      -- of the first such line, else
      page += n               -- of the first line with a word (or the
      ps~append(.array~of(page, .array~new))  -- phrase's first word),
    end                       -- around it (excerpt)
    if hits \== .nil then if hits~hasIndex(i) then  -- form feeds not counted
      hits[i] = hits[i] - s~left(hits[i])~countStr('0c'x)
    ps~lastItem[2]~append(.array~of(i, s~changeStr('0c'x, '')))
  end
  nw = nonWord(); blanks = ' '~copies(nw~length)
  out = .array~new
  do pg over ps
    ls = pg[2]
    shown = .nil
    if hits \== .nil then do
      do l over ls
        if hits~hasIndex(l[1]) then do
          shown = .array~of(l[2], hits[l[1]])
          leave
        end
      end
      if shown == .nil then iterate
    end
    if words~items > 0 | phrase \== '' then do
      all = .mutableBuffer~new
      do l over ls
        if all~length > 0 | l \== ls[1] then all~append('0a'x)
        all~append(l[2])
      end
      t = ' ' || tokens(all~string) || ' '
      ok = .true
      do w over words
        if t~pos(' 'w' ') = 0 then ok = .false
      end
      if phrase \== '' then if t~pos(' 'phrase' ') = 0 then ok = .false
      if \ok then iterate
      if shown == .nil then do
        if words~items > 0 then look = words
        else look = .array~of(phrase~word(1))
        do l over ls
          st = ' ' || l[2]~lower~translate(blanks, nw) || ' '
          at = -1
          do w over look
            a = st~pos(' 'w' ') - 1
            if a >= 0 & (at < 0 | a < at) then at = a
          end
          if at >= 0 then do
            shown = .array~of(l[2], at)
            leave
          end
        end
      end
    end
    if shown == .nil then out~append(.array~of(pg[1], ''))
    else out~append(.array~of(pg[1], excerpt(shown[1], shown[2])))
  end
  return out

::routine excerpt public      -- at most width bytes of the line s around
  use arg s0, pos, width = 100, before = 30  -- pos (0-based), starting
  ws = ' ' || '090d'x         -- before bytes ahead of it, not splitting a
  s = s0~strip('B', ws)       -- UTF-8 character, blanks at the ends
  pos = max(0, pos - (s0~length - s0~strip('L', ws)~length))  -- removed;
  if s~length <= width then return s     -- ... where it is cut
  a = max(0, pos - before)               -- a, b: 0-based, as in Python
  do while a > 0
    c = s~subchar(a + 1)~c2d
    if c < 128 | c >= 192 then leave
    a -= 1
  end
  b = min(s~length, a + width)
  do while b < s~length
    c = s~subchar(b + 1)~c2d
    if c < 128 | c >= 192 then leave
    b -= 1
  end
  r = s~substr(a + 1, b - a)
  if a > 0 then r = '...' || r
  if b < s~length then r = r || '...'
  return r

::routine showSearch public   -- product, release, form (else file name),
  use arg hits                -- page (right-aligned) and line in columns
  w = .array~of(0, 0, 0, 0)
  do h over hits
    c = .array~of(h[1], h[2], label(.array~of(h[1], h[2], '', h[3])), h[4])
    do i = 1 to 4; w[i] = max(w[i], c[i]~length); end
  end
  lines = .array~new
  do h over hits
    c = .array~of(h[1], h[2], label(.array~of(h[1], h[2], '', h[3])), h[4])
    line = c[1]~left(w[1]) '' c[2]~left(w[2]) '' c[3]~left(w[3]) '' c[4]~right(w[4])
    lines~append((line '' h[5])~strip('T', ' '))
  end
  return lines

/* ------------------------------------------------------------ CHANGETEXT */

::routine isPattern public    -- whether key has a wildcard: * (any
  use arg key                 -- characters) or ? (one)
  return key~pos('*') > 0 | key~pos('?') > 0

::routine matches public      -- whether pattern matches, ignoring case, the
  use arg pattern, r          -- row's form code, file name (without its
  p = pattern~lower           -- directory) or title
  n = r[1]~substr(r[1]~lastPos('/') + 1)
  return globMatch(p, r[2]~lower) | globMatch(p, n~lower) | globMatch(p, r[3]~lower)

::routine globMatch public    -- whether pattern p (* any characters, ? one)
  use arg p, s                -- matches all of s
  i = 1; j = 1; star = 0; mark = 0
  do while j <= s~length
    c = p~subchar(i)          -- '' past the end
    if c == '*' then do
      star = i; mark = j; i = i + 1
    end
    else if c \== '' & (c == '?' | c == s~subchar(j)) then do
      i = i + 1; j = j + 1
    end
    else if star > 0 then do
      i = star + 1; mark = mark + 1; j = mark
    end
    else return .false
  end
  do while p~subchar(i) == '*'; i = i + 1; end
  return i > p~length

::routine label public        -- a hit's form code, else its file's name
  use arg hit                 -- without .pdf
  if hit[4][2] \== '' then return hit[4][2]
  n = hit[4][1]~substr(hit[4][1]~lastPos('/') + 1)
  if n~lower~endsWith('.pdf') then return n~left(n~length - 4)
  return n

::routine firstLine public    -- the first non-blank line of a command's
  use arg err                 -- stderr (an array)
  do s over err
    if s~strip \== '' then return s~strip
  end
  return 'no message'

::routine tempDir public      -- a new, empty temporary directory
  root = value('TEMP', , 'ENVIRONMENT')
  if root == '' then root = value('TMP', , 'ENVIRONMENT')
  if root == '' then root = '/tmp'
  d = SysTempFileName(root || .File~separator || 'pdfxref?????')
  call SysMkDir d
  return d

::routine manualText public   -- the text of a PDF (pdftotext), without its
  use arg path                -- running heads and feet (see pdfxref.rex)
  out = .array~new; err = .array~new
  address system 'pdftotext -enc UTF-8 "'path'" -' with output using (out) error using (err)
  if rc \= 0 then do
    if SysSearchPath('PATH', 'pdftotext') == '' & SysSearchPath('PATH', 'pdftotext.exe') == '' then
      throw user PdfxrefError description 'pdftotext is not on the PATH'
    throw user PdfxrefError description ('pdftotext cannot read' path':' firstLine(err))
  end
  ws = ' ' || '090d'x
  pages = .array~new; ends = .array~new; count = .directory~new
  do p over out~makeString('L', '0a'x)~makeArray('0c'x)
    ls = .array~new
    do s over p~makeArray('0a'x); ls~append(s~strip('B', ws)); end
    nb = .array~new
    do i = 1 to ls~items
      if ls[i] \== '' then nb~append(i)
    end
    e = .set~new
    do i = 1 to min(2, nb~items); e~put(nb[i]); end
    do i = max(1, nb~items - 1) to nb~items; e~put(nb[i]); end
    seen = .set~new
    do i over e
      k = ls[i]~translate('##########', '0123456789')
      if \seen~hasIndex(k) then do
        seen~put(k)
        if count~hasIndex(k) then count[k] = count[k] + 1
        else count[k] = 1
      end
    end
    pages~append(ls); ends~append(e)
  end
  res = .array~new
  do n = 1 to pages~items
    ls = pages[n]; e = ends[n]
    do i = 1 to ls~items
      s = ls[i]
      if e~hasIndex(i) then do
        if count[s~translate('##########', '0123456789')] >= 3 then iterate
        if s~verify('0123456789') = 0 | s~verify('ivxlcdm') = 0 then iterate
      end
      if s \== '' then res~append(s)
      else if res~items > 0 then do
        if res~lastItem \== '' then res~append(s)
      end
    end
  end
  do while res~items > 0
    if res~lastItem \== '' then leave
    res~delete(res~last)
  end
  if res~items = 0 then return ''
  return res~makeString('L', '0a'x) || '0a'x

::routine showChecks public   -- form, state, IBM size (right-aligned),
  use arg rows                -- IBM date and local in columns
  w = .array~of(0, 0, 0, 0)
  do r over rows
    do i = 1 to 4; w[i] = max(w[i], r[i]~length); end
  end
  lines = .array~new
  do r over rows
    line = r[1]~left(w[1]) || '  ' || r[2]~left(w[2]) || '  ' || r[3]~right(w[3]) || '  ' ||,
           r[4]~left(w[4]) || '  ' || r[5]
    lines~append(line~strip('T', ' '))
  end
  return lines

::routine wanted public       -- what a QUERY or OPEN asked for, for
  use arg words, opt          -- messages: its words, and PROD= and REL=
  s = words~makeString('L', ' ')          -- if given
  do k over .array~of('PROD', 'REL')
    if opt[k] \== '' then s = s k'='opt[k]
  end
  return s~strip('L', ' ')    -- (no words: no leading blank, as in Python)

::routine show public         -- product, release, form, updated, file and
  use arg hits                -- title in columns
  w = .array~of(0, 0, 0, 0, 0)
  do h over hits
    c = .array~of(h[1], h[2], h[4][2], h[4][7], h[4][1])
    do i = 1 to 5; w[i] = max(w[i], c[i]~length); end
  end
  lines = .array~new
  do h over hits
    c = .array~of(h[1], h[2], h[4][2], h[4][7], h[4][1])
    line = ''
    do i = 1 to 5; line ||= c[i]~left(w[i]) || '  '; end
    lines~append((line || h[4][3])~strip('T', ' '))
  end
  return lines

::routine showLibraries public  -- product, release, rows and root in columns
  use arg libs
  w = .array~of(0, 0, 0)
  do l over libs
    w[1] = max(w[1], l~product~length); w[2] = max(w[2], l~release~length)
    w[3] = max(w[3], l~rows~items~length)
  end
  lines = .array~new
  do l over libs
    lines~append(l~product~left(w[1]) || '  ' || l~release~left(w[2]) || '  ' ||,
                 l~rows~items~right(w[3]) || '  ' || l~root)
  end
  return lines

::routine fullPath public
  use arg hit
  return hit[3] || .File~separator || hit[4][1]~changeStr('/', .File~separator)

::routine launch public       -- start the viewer on path without waiting
  use arg path, viewer
  q = '"'path'"'
  windows = .rexxInfo~platform~upper~abbrev('WINDOWS')
  select
    when viewer \== '' then do
      if viewer~pos('%f') > 0 then cmd = viewer~changeStr('%f', q)
      else cmd = viewer q
      if windows then cmd = 'start ""' cmd
      else cmd = cmd '&'
    end
    when windows then cmd = 'start ""' q
    when .rexxInfo~platform~upper == 'DARWIN' then cmd = 'open' q '&'
    otherwise cmd = 'xdg-open' q '&'
  end
  address system cmd

/* ------------------------------------------------------------ utilities */

::routine fileText            -- the whole file as one string, or THROW
  use arg path
  s = readFile(path)
  if s == .nil then throw user PdfxrefError description ('cannot open' path)
  return s

::requires 'toolutil.cls'
::requires 'pcre2.cls'
