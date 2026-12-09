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
  no 1.READ_ME_FIRST*TOC.htm in root        (build, kind TOC)
  cannot open path                          (a TOC page or library file)

pdfxref.rex adds these, where what is the words asked for, with PROD=
and REL= if given (the routine wanted):

  no libraries in catdir                    (LIST)
  no manual matches what                    (QUERY, OPEN)
  k manuals match what; narrow with PROD=, REL= or a full form code
                                            (OPEN; the manuals are
                                            listed first)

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
  expose directory            -- FOLDER): array (file written, Library)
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
  return .array~of(path, lib)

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
    if f == k | f~startsWith(k'-') | n == k | n~substr(n~lastPos('/') + 1) == k then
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

::method open                 -- start the viewer on a hit's file; its path
  use strict arg hit, viewer = ''
  path = fullPath(hit)
  call launch path, viewer
  return path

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
      otherwise lib~rows~append(c)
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
         'section' || '09'x || 'present' || '09'x || 'form_source'

::routine buildToc public     -- rows for an indexed PDF package
  use arg root
  call SysFileTree root || .File~separator || '1.READ_ME_FIRST*TOC.htm', 'toc.', 'FO'
  if toc.0 = 0 then throw user PdfxrefError description ('no 1.READ_ME_FIRST*TOC.htm in' root)
  tocs = .array~new
  do i = 1 to toc.0; tocs~append(toc.i); end
  tocs~sort
  rows = tocRows(fileText(tocs[1]))
  present = .set~new~~putAll(pdfsUnder(root, .false))
  listed = .set~new
  out = .array~new
  do r over rows                          -- r: section title form file
    listed~put(r[4])
    if present~hasIndex(r[4]) then p = 'yes'; else p = 'MISSING'
    out~append(.array~of(r[4], r[3], r[2], r[1], p, 'TOC'))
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
  return .array~of(rel, form, pdfTitle(path), section, 'yes', src)

::routine tocRows public      -- [section, title, form, file] for each PDF
  use arg text                -- the TOC lists, in order
  low = text~lower
  rows = .array~new
  section = ''
  p = 1
  do forever
    s = low~pos('<tr', p); if s = 0 then leave
    e = low~pos('</tr>', s + 3); if e = 0 then leave
    p = e + 5
    row = text~substr(s, e + 5 - s)
    rlow = row~lower
    c = .array~new
    q = 1
    do forever
      a = rlow~pos('<td', q); if a = 0 then leave
      b = rlow~pos('</td>', a + 3); if b = 0 then leave
      c~append(cellText(row~substr(a, b + 5 - a)))
      q = b + 5
    end
    if c~items >= 4 then c = .array~of(c[2], c[3], c[4])
    if c~items < 3 then iterate
    title = c[1]; form = c[2]; fname = c[3]
    if form == 'Order number' then section = title
    else if fname~lower~endsWith('.pdf') then
      rows~append(.array~of(section, title, form, fname))
  end
  return rows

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

::routine pdfTitle public
  use arg path
  do line over runCmd('pdfinfo "'path'"')
    if line~startsWith('Title:') then
      return line~substr(7)~strip('B', ' ')~strip('B', '09'x)~strip('B', '0d'x)
  end
  return ''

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

::routine wanted public       -- what a QUERY or OPEN asked for, for
  use arg words, opt          -- messages: its words, and PROD= and REL=
  s = words~makeString('L', ' ')          -- if given
  do k over .array~of('PROD', 'REL')
    if opt[k] \== '' then s = s k'='opt[k]
  end
  return s

::routine show public         -- product, release, form, file and title in
  use arg hits                -- columns
  w = .array~of(0, 0, 0, 0)
  do h over hits
    c = .array~of(h[1], h[2], h[4][2], h[4][1])
    do i = 1 to 4; w[i] = max(w[i], c[i]~length); end
  end
  lines = .array~new
  do h over hits
    c = .array~of(h[1], h[2], h[4][2], h[4][1])
    line = ''
    do i = 1 to 4; line ||= c[i]~left(w[i]) || '  '; end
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
