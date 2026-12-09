/* zosxref.rex -- cross-reference of an IBM z/OS indexed PDF package:
file name, form code (order number), title and section; and a query.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz.
Parallel version: zosxref.py (Python).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).  Needs ooRexx 5.0 or later ([] on collections,
ADDRESS ... WITH); not for OREXX or TSO/E REXX.

usage: rexx zosxref.rex BUILD package_dir out.tsv
       rexx zosxref.rex QUERY [FILE=xref.tsv] term ...

BUILD reads the package's 1.READ_ME_FIRST_*_TOC.htm (section, title,
order number and file name of each PDF) and checks it against the PDFs
present.  A PDF the TOC does not list gets its title from the PDF's
Title (pdfinfo) and its form code from its file name or, failing that,
from the first one in its first four pages (pdftotext); pdfinfo and
pdftotext are from Poppler and must be on the PATH.  out.tsv is UTF-8,
tab-separated, one row per file, sorted by file name, with the columns
  file  form  title  section  present  form_source
present is yes or MISSING (listed in the TOC, not in the package);
form_source is TOC, file name or front matter.

QUERY lists the rows in which every term occurs, ignoring case, in the
file name, form code or title, sorted by title: form, file and title in
columns.  A form code without its suffix (SA22-7832) finds every
edition.  FILE= defaults to the environment variable ZOSXREF.
Exit code 1 if nothing matches.

The routines are public, so the script can be loaded with ::requires.
*/
  parse arg cmdline
  args = splitArgs(cmdline)
  if args~items < 1 then call usage
  cmd = args[1]~upper
  if cmd == 'BUILD' & args~items == 3 then do
    rows = build(args[2])
    if rows == .nil then exit 1
    call writeTsv rows, args[3]
    miss = 0; extra = 0
    do r over rows
      if r[5] == 'MISSING' then miss += 1
      if r[4] == '(not in TOC)' then extra += 1
    end
    say rows~items 'rows;' miss 'listed but missing;' extra 'present but not in TOC'
    exit 0
  end
  if cmd == 'QUERY' then do
    path = value('ZOSXREF', , 'ENVIRONMENT')
    terms = .array~new
    do i = 2 to args~items
      if args[i]~upper~startsWith('FILE=') then path = args[i]~substr(6)
      else terms~append(args[i])
    end
    if terms~items = 0 | path == '' then call usage
    rows = readTsv(path)
    if rows == .nil then exit 1
    hits = query(rows, terms)
    if hits~items = 0 then do
      .stderr~lineout('zosxref: no match')
      exit 1
    end
    do line over show(hits)
      say line
    end
    exit 0
  end
  call usage

usage:
  .stderr~lineout('usage: rexx zosxref.rex BUILD package_dir out.tsv')
  .stderr~lineout('       rexx zosxref.rex QUERY [FILE=xref.tsv] term ...')
  exit 1                      -- ends the program: usage is an internal routine

/* ------------------------------------------------------------ BUILD */

::routine build public        -- the cross-reference rows for package pkg:
  use arg pkg                 -- arrays (file form title section present src)
  sep = .File~separator
  call SysFileTree pkg || sep || '1.READ_ME_FIRST*TOC.htm', 'toc.', 'FO'
  if toc.0 = 0 then do
    .stderr~lineout('zosxref: no 1.READ_ME_FIRST*TOC.htm in' pkg)
    return .nil
  end
  tocs = .array~new
  do i = 1 to toc.0; tocs~append(toc.i); end
  tocs~sort
  text = readFile(tocs[1])
  if text == .nil then return .nil
  rows = tocRows(text)
  call SysFileTree pkg || sep || '*.pdf', 'pdf.', 'FO'
  present = .set~new
  do i = 1 to pdf.0
    present~put(filespec('name', pdf.i))
  end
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
    path = pkg || sep || n
    form = formIn(n~changeStr('_', ' '))
    if form \== '' then src = 'file name'
    else do
      form = pdfForm(path)
      if form \== '' then src = 'front matter'; else src = ''
    end
    out~append(.array~of(n, form, pdfTitle(path), '(not in TOC)', 'yes', src))
  end
  return sortBy(out, 'FILE')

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
  t = unescape(out~string)
  t = t~translate('     ', '090d0a0c0b'x)
  return t~space(1)

::routine unescape public     -- the entities nbsp quot amp lt gt apos and
  use arg s                   -- &#nnn; below 128; others stay as they are
  names = .stem~new
  names['nbsp'] = ' '; names['quot'] = '"'; names['amp'] = '&'
  names['lt'] = '<';   names['gt'] = '>';   names['apos'] = "'"
  out = .mutableBuffer~new
  p = 1
  do forever
    a = s~pos('&', p)
    if a = 0 then leave
    b = s~pos(';', a + 1)
    name = ''
    if b > a + 1 then name = s~substr(a + 1, b - a - 1)
    ok = name \== '' & name~verify('#ABCDEFGHIJKLMNOPQRSTUVWXYZ' ||,
         'abcdefghijklmnopqrstuvwxyz0123456789') = 0 &,
         name~substr(2)~pos('#') = 0
    rep = .nil
    if ok then do
      if name~left(1) == '#' then do
        num = name~substr(2)
        if num \== '' & num~verify('0123456789') = 0 then
          if num < 128 then rep = d2c(num)
      end
      else if names~hasIndex(name) then rep = names[name]
    end
    if rep == .nil then do                -- not one we decode: keep the '&'
      out~append(s~substr(p, a + 1 - p)); p = a + 1; iterate
    end
    out~append(s~substr(p, a - p), rep)
    p = b + 1
  end
  out~append(s~substr(p))
  return out~string

::routine formIn public       -- the first form code in s, as a whole word:
  use arg s                   -- 1-2 capitals, 2-3 digits, '-', 4 digits,
  upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'    -- '-', 1-2 digits; or ''
  word = upper || 'abcdefghijklmnopqrstuvwxyz0123456789_'
  dig = '0123456789'
  len = s~length
  do i = 1 to len
    if upper~pos(s~substr(i, 1)) = 0 then iterate
    if i > 1 then if word~pos(s~substr(i - 1, 1)) > 0 then iterate
    j = i
    nl = run(s, j, upper); if nl < 1 | nl > 2 then iterate
    j += nl
    nd = run(s, j, dig); if nd < 2 | nd > 3 then iterate
    j += nd
    if s~substr(j, 1) \== '-' then iterate
    j += 1
    if run(s, j, dig) \= 4 then iterate
    j += 4
    if s~substr(j, 1) \== '-' then iterate
    j += 1
    nd = run(s, j, dig); if nd < 1 | nd > 2 then iterate
    j += nd
    if j <= len then if word~pos(s~substr(j, 1)) > 0 then iterate
    return s~substr(i, j - i)
  end
  return ''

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

/* ------------------------------------------------------------ TSV */

::routine writeTsv public
  use arg rows, path
  call SysFileDelete path
  f = .stream~new(path)
  f~open('write replace')
  f~charout('file' || '09'x || 'form' || '09'x || 'title' || '09'x ||,
            'section' || '09'x || 'present' || '09'x || 'form_source' || '0a'x)
  do r over rows
    line = ''
    do i = 1 to r~items
      if i > 1 then line ||= '09'x
      line ||= r[i]~changeStr('09'x, ' ')
    end
    f~charout(line || '0a'x)
  end
  f~close

::routine readTsv public      -- rows of a cross-reference (header skipped)
  use arg path
  text = readFile(path)
  if text == .nil then return .nil
  rows = .array~new
  lines = text~makeArray('0a'x)
  do i = 2 to lines~items
    if lines[i] == '' then iterate
    rows~append(lines[i]~makeArray('09'x))
  end
  return rows

::routine query public        -- rows in which every term occurs in file,
  use arg rows, terms         -- form or title, sorted by title
  hits = .array~new
  do r over rows
    hay = (r[1] || '09'x || r[2] || '09'x || r[3])~lower
    ok = 1
    do t over terms
      if hay~pos(t~lower) = 0 then do; ok = 0; leave; end
    end
    if ok then hits~append(r)
  end
  return sortBy(hits, 'TITLE')

::routine show public         -- form, file and title in columns
  use arg hits
  wf = 0; wn = 0
  do r over hits
    wf = max(wf, r[2]~length); wn = max(wn, r[1]~length)
  end
  lines = .array~new
  do r over hits
    lines~append((r[2]~left(wf) || '  ' || r[1]~left(wn) || '  ' || r[3])~strip('T', ' '))
  end
  return lines

::routine sortBy public       -- rows sorted by lower-cased file name
  use arg rows, how           -- (FILE) or title then file (TITLE); stable
  keyed = .array~new
  do i = 1 to rows~items
    r = rows[i]
    if how == 'TITLE' then k = r[3]~lower || '00'x || r[1]~lower
    else k = r[1]~lower
    keyed~append(k || '00'x || i~right(9, 0))
  end
  keyed~sort
  out = .array~new
  do k over keyed
    out~append(rows[k~substr(k~lastPos('00'x) + 1) + 0])
  end
  return out

/* ------------------------------------------------------------ utilities */

::routine splitArgs public    -- command line -> words; "..." may hold blanks
  use arg line
  words = .array~new
  do while line~strip \== ''
    line = line~strip('L')
    if line~left(1) == '"' then parse var line '"' w '"' line
    else parse var line w line
    words~append(w)
  end
  return words

::routine readFile public     -- the whole file as one string (.nil if it
  use arg path                -- cannot be opened)
  f = .stream~new(path)
  if f~open('read') \= 'READY:' then do
    .stderr~lineout('zosxref: cannot open' path)
    return .nil
  end
  s = f~charin(1, f~chars)
  f~close
  return s
