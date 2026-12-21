/* manuals.cls -- the manuals package: one shelf of the manuals on this
system, wherever they came from, and the programs that show them.

Written by Claude (Opus 5.5), 2026-12-14, for Shmuel (Seymour J.) Metz.
EXPERIMENTAL: tested only on Windows 11; not tested on Linux.
Needs ooRexx 5.3 or later (CATCH and THROW); not for OREXX or TSO/E REXX.
Load it with ::requires manuals.cls.  The command manuals.rex and the
ooDialog program manualsgui.rex are built on it; nothing here prints or
shows a window.

The public classes:

  Settings      the settings file (see its comment for the sections)
  Manual        one document: source, product, release, title (listTitle
                marks a missing file), form, file,
                kind (PDF, HTML or TEXT), url, date
  Shelf         all the sources together: manuals, find, search, show
  ManualSource  abstract: a subclass gives the manuals of one source
    PackageSource     documents installed by the host's package managers
    DownloadSource    documents downloaded by Claude (or anybody), as
                      recorded in downloads.txt, with where they came from
    CollectionSource  the libraries pdfxref catalogs: IBM indexed PDF
                      packages and folders of PDFs, with page search
    FolderSource      any other folders, named in the settings
  PackageManager  abstract: a subclass asks one package manager which
                files it installed (Pacman, Dpkg, Rpm, Brew, FreeBsdPkg,
                WindowsPrograms)
  Viewer        a program that shows a document, with its command template

To add a kind of source, subclass ManualSource and add it to the array in
Shelf~init; to add a package manager, subclass PackageManager and add it
to managerClasses().

The classes THROW the condition USER ManualsError (DESCRIPTION: the
message).  The messages (file, name and the like stand for the actual
values):

  cannot open file                          (Settings, DownloadSource)
  cannot write file                         (Settings, DownloadSource)
  file line n is neither a section, a setting nor a comment: text
                                            (Settings)
  file line n has k columns, not 8          (DownloadSource)
  unknown package manager 'name' in [packages] managers
                                            (PackageSource)
  name: command failed, RC=n: message       (PackageManager)
  cannot load the native library rxpcre2, so the Collections source and
  page search are not available (ooRexx code: message loading file);
  build and install it with rxpcre2/GNUmakefile
                                            (CollectionSource)
  cannot load pdfxref.cls: message          (CollectionSource)
  pdfxref: message                          (CollectionSource)
  no file to record: file                   (DownloadSource, record)
  no such document: file                    (Viewer, show)
  cannot open file with viewer: program is not installed or not on the
  PATH                                      (Viewer, show; not on Windows)
  viewer failed to open file, RC=n: command (Viewer, show)
  no 'name' in [section]                    (Shelf, viewer)
  layout 'text' for product has an unknown name {name}
                                            (Shelf, directoryFor)

A source that fails does not stop the others: Shelf~manuals keeps its
message in the array Shelf~problems.
*/

/* ----------------------------------------------------------- settings */

/* The settings file is text (UTF-8): [section] lines, name = value lines,
blank lines, and comments beginning with ; or #.  Names ignore case.  A
change made through this class rewrites only the line concerned, so that
comments and the order of lines stay as the user left them.  In a value a
leading ~ is the home directory and ${NAME} is an environment variable.

  [directories]
  documents = ~/Documents      the root that the layouts are relative to
  catalog = ...                where pdfxref's library files and
                               downloads.txt are (default: the environment
                               variable PDFXREF, else the data directory)
  slash = !                    stands for a / in a product name (z/OS)

  [layout]                     where a product's downloads go, under
  default = {product}/{release}     documents; / separates directories on
  z/OS = IBM/zOS/{release}          every system

  [folders]                    other folders to look in: name = directory
  Reference cards = ~/cards

  [packages]
  managers = auto              or the ones to ask, e.g. pacman dpkg; none
  pacman = C:\msys64           the root of an MSYS2 installation
  document folders = doc docs ...   on Windows, the subdirectories of a
                                    program's directory to look in

  [PDF viewers]                name = command template (see Viewer)
  default = Foxit PDF Reader
  Foxit PDF Reader = "C:\...\FoxitPDFReader.exe" %f [/A page=%p]

  [web browsers]
  default = Firefox
  Firefox = "C:\...\firefox.exe" %u

In both viewer sections, default = system (or no default) is the program
the host opens such a file with.
*/
::class Settings public
::attribute file get

::constant DIRECTORIES 'directories'
::constant LAYOUT      'layout'
::constant FOLDERS     'folders'
::constant PACKAGES    'packages'
::constant VIEWERS     'PDF viewers'
::constant BROWSERS    'web browsers'

::method init                 -- read file (default: defaultFile()); if
  expose file lines           -- there is none, start from the defaults
  use strict arg file = (self~class~defaultFile)
  if SysFileExists(file) then do
    lines = readLines(file)
    self~check
  end
  else lines = self~class~defaults

::method defaultFile class    -- MANUALS_SETTINGS, else the host's place
  env = environment('MANUALS_SETTINGS')
  if env \== '' then return env
  return hostDirectory('CONFIG') || .File~separator'manuals.ini'

::method defaults class       -- the lines of a new settings file, with the
                              -- viewers and browsers found here
  out = .array~of('; settings of manuals; see manuals.cls',,
    '[directories]', 'documents = ~/Documents', 'slash = !', '',,
    '[layout]', 'default = {product}/{release}', '',,
    '[folders]', '',,
    '[packages]', 'managers = auto', '')
  do section over .array~of(.Settings~viewers, .Settings~browsers)
    out~append('['section']')
    out~append('default = system')
    do v over knownViewers(section)
      out~append(v[1] '=' v[2])
    end
    out~append('')
  end
  return out

::method check private        -- every line must be one of the three kinds
  expose file lines
  do i = 1 to lines~items
    l = lines[i]~strip
    if l == '' | ';#'~pos(l~left(1)) > 0 then iterate
    if l~left(1) == '[' & l~right(1) == ']' then iterate
    if l~pos('=') > 1 then iterate
    throw user ManualsError description (file 'line' i 'is neither a section, a setting nor a comment:' l)
  end

::method names                -- the names in a section, in file order
  expose lines
  use strict arg section
  out = .array~new
  do i over self~span(section)
    parse value lines[i] with name '='
    if name~strip \== '' then out~append(name~strip)
  end
  return out

::method get                  -- a value as written; '' or default if none
  expose lines
  use strict arg section, name, default = ''
  i = self~lineOf(section, name)
  if i = 0 then return default
  parse value lines[i] with '=' value
  if value~strip == '' then return default
  return value~strip

::method path                 -- a value that is a directory or file
  use strict arg section, name, default = ''
  return expand(self~get(section, name, default))

::method set                  -- change or add a value
  expose lines
  use strict arg section, name, value
  i = self~lineOf(section, name)
  if i > 0 then do
    parse value lines[i] with old '='
    lines[i] = old~strip('T') '=' value
    return
  end
  span = self~span(section)
  if self~hasSection(section) = 0 then do
    if lines~items > 0 then if lines[lines~last]~strip \== '' then lines~append('')
    lines~append('['section']')
    lines~append(name '=' value)
    return
  end
  if span~items > 0 then at = span[span~last]
  else at = self~hasSection(section)
  lines~insert(name '=' value, at)

::method drop                 -- remove a value; .true if it was there
  expose lines
  use strict arg section, name
  i = self~lineOf(section, name)
  if i = 0 then return .false
  lines~delete(i)
  return .true

::method save                 -- write the file, making its directory
  expose file lines
  call writeLines file, lines

::method hasSection private   -- the line number of [section], or 0
  expose lines
  use arg section
  do i = 1 to lines~items
    l = lines[i]~strip
    if l~left(1) == '[' then
      if l~strip('B', '[]')~strip~caselessEquals(section) then return i
  end
  return 0

::method span private         -- the line numbers of a section's settings
  expose lines
  use arg section
  out = .array~new
  start = self~hasSection(section)
  if start = 0 then return out
  do i = start + 1 to lines~items
    l = lines[i]~strip
    if l~left(1) == '[' then leave
    if l == '' | ';#'~pos(l~left(1)) > 0 then iterate
    out~append(i)
  end
  return out

::method lineOf private       -- the line number of a setting, or 0
  expose lines
  use arg section, name
  do i over self~span(section)
    parse value lines[i] with n '='
    if n~strip~caselessEquals(name~strip) then return i
  end
  return 0

/* ------------------------------------------------------------- manual */

::class Manual public
::attribute source            -- the name of its source, e.g. Downloads
::attribute product
::attribute release
::attribute title
::attribute form              -- IBM form code, ISO number or the like
::attribute file              -- the full path
::attribute url               -- where it came from, if known
::attribute date
::attribute hit               -- pdfxref's own record of it, or .nil

::method init
  expose source product release title form file url date hit
  use strict arg source, product, release, title, file, form = '', url = '', date = '', hit = .nil

::method kind                 -- PDF, HTML or TEXT, by the file's extension
  expose file
  return kindOf(file)

::method present              -- is the file there?
  expose file
  return SysFileExists(file)

::method listTitle            -- the title for a list: a file that is not
  expose title file           -- there (a package manager may record files
  if SysFileExists(file) then return title     -- that were never
  return title '(missing)'    -- installed) is marked

::method matches              -- does every word occur in product, release,
  expose source product release title form file    -- title, form or file
  use strict arg words        -- name, ignoring case?
  hay = (product release title form filespec('N', file))~lower
  do w over words~lower~makeArray(' ')
    if w \== '' then if hay~pos(w) = 0 then return .false
  end
  return .true

::method makeString
  expose product release title form
  return (product release title form)~space

/* -------------------------------------------------------------- shelf */

::class Shelf public
::attribute settings get
::attribute sources get       -- array of ManualSource
::attribute problems get      -- what went wrong in the last manuals call

::method init
  expose settings sources problems all
  use strict arg settings = (.Settings~new)
  problems = .array~new
  all = .nil
  sources = .array~of(.CollectionSource~new(settings), .DownloadSource~new(settings),,
                      .PackageSource~new(settings), .FolderSource~new(settings))

::method source               -- the source of that name (abbreviations
  expose sources              -- allowed), or .nil
  use strict arg name
  do s over sources
    if s~name~caselessAbbrev(name, 1) then return s
  end
  return .nil

::method refresh              -- forget what manuals found
  expose all
  all = .nil

::method manuals              -- every manual, sorted by product, release
  expose sources problems all -- and title; a file that two sources have is
  if all \== .nil then return all    -- shown once, from the first of them
  problems = .array~new
  seen = .set~new
  found = .array~new; keys = .array~new
  do s over sources
    do
      do m over s~manuals
        id = pathKey(m~file)
        if seen~hasIndex(id) then iterate
        seen~put(id)
        found~append(m)
        keys~append((m~product || '00'x || m~release || '00'x || m~title || '00'x || m~file)~lower)
      end
    catch user ManualsError
      problems~append(s~name':' condition('O')~description)
    end
  end
  all = sortKeyed(found, keys)
  return all

::method find                 -- the manuals whose description holds every
  use strict arg words = '', source = ''      -- word
  out = .array~new
  do m over self~manuals
    if source \== '' then if \m~source~caselessEquals(source) then iterate
    if m~matches(words) then out~append(m)
  end
  return out

::method search               -- pages that hold every word: arrays (Manual,
  expose sources              -- page, line), from the sources that can
  use strict arg words        -- search
  out = .array~new
  do s over sources
    if s~canSearch then out~appendAll(s~search(words))
  end
  return out

::method viewer               -- the Viewer for a kind of document: the one
  expose settings             -- named, else the default in the settings
  use strict arg kind, name = ''
  section = self~sectionFor(kind)
  if name == '' then name = settings~get(section, 'default', 'system')
  if name~caselessEquals('system') then return .Viewer~new('system', '')
  template = settings~get(section, name)
  if template == '' then do
    -- a PDF can also be shown in a web browser
    if section == .Settings~viewers then template = settings~get(.Settings~browsers, name)
    if template == '' then throw user ManualsError description ("no '"name"' in ["section"]")
  end
  return .Viewer~new(name, template)

::method viewerNames          -- the names to offer for a kind of document
  expose settings
  use strict arg kind
  out = .array~of('system')
  do n over settings~names(self~sectionFor(kind))
    if \n~caselessEquals('default') then out~append(n)
  end
  return out

::method sectionFor           -- PDFs have their own section
  use strict arg kind
  if kind == 'PDF' then return .Settings~viewers
  return .Settings~browsers

::method show                 -- show a manual, at a page if given; the
  use strict arg manual, page = '', name = ''  -- Viewer used
  v = self~viewer(manual~kind, name)
  v~show(manual~file, page)
  return v

::method documents            -- the root of the directory layout
  expose settings
  return settings~path(.Settings~directories, 'documents', '~/Documents')

::method directoryFor         -- where a product's downloads go
  expose settings
  use strict arg product, release = ''
  layout = settings~get(.Settings~layout, product)
  if layout == '' then layout = settings~get(.Settings~layout, 'default', '{product}/{release}')
  slash = settings~get(.Settings~directories, 'slash', '!')
  out = ''
  rest = layout
  do while rest~pos('{') > 0
    parse var rest before '{' name '}' rest
    select case name~lower~strip
      when 'product' then value = product
      when 'release' then value = release
      otherwise throw user ManualsError description ("layout '"layout"' for" product 'has an unknown name {'name'}')
    end
    out = out || before || value~translate(slash~left(1)~copies(2), '/\')
  end
  out = out || rest
  dir = self~documents
  do part over out~makeArray('/')       -- an empty release leaves no level
    if part~strip \== '' then dir = dir || .File~separator || part~strip
  end
  return dir

/* ------------------------------------------------------------ sources */

::class ManualSource public
::attribute settings get
::method init
  expose settings
  use strict arg settings
::method name abstract        -- what users see
::method manuals abstract     -- an array of Manual
::method canSearch            -- can it search inside the documents?
  return .false
::method search               -- arrays (Manual, page, line)
  use strict arg words
  return .array~new

/* Documents installed by the host's package managers */
::class PackageSource public subclass ManualSource
::method name
  return 'Packages'

::method managers             -- a PackageManager for each one to ask
  wanted = self~settings~get(.Settings~packages, 'managers', 'auto')~lower
  out = .array~new
  if wanted == 'none' then return out
  names = .set~new
  do c over managerClasses()
    names~put(c~managerName)
    if wanted \== 'auto' then if wanted~wordPos(c~managerName) = 0 then iterate
    m = c~new(self~settings)
    if wanted \== 'auto' | m~available then out~append(m)
  end
  if wanted \== 'auto' then do w over wanted~makeArray(' ')
    if w \== '' & \names~hasIndex(w) then
      throw user ManualsError description ("unknown package manager '"w"' in [packages] managers")
  end
  return out

::method manuals
  out = .array~new
  do m over self~managers
    files = m~documents
    htmlIn = countHtml(files)
    do f over files                     -- arrays (package, version, path)
      if inTexTree(f[3]) then iterate
      if \startsDocument(f[3], htmlIn) then iterate
      title = titleOf(f[3], f[1])
      out~append(.Manual~new(self~name, f[1], f[2], title, f[3]))
    end
  end
  return out

/* Documents downloaded by Claude.  downloads.txt, in the catalog
directory, is UTF-8 with a tab between columns: file, product, release,
title, form, url, date downloaded, bytes.  A file under the documents
directory is recorded relative to it, with / between directories, so that
the whole tree can move.  (It is not a .tsv file, because pdfxref takes
every .tsv file in the catalog for a library.) */
::class DownloadSource public subclass ManualSource
::method name
  return 'Downloads'

::method list                 -- the file that records them
  return catalogDirectory(self~settings) || .File~separator'downloads.txt'

::method rows                 -- arrays of the 8 columns
  out = .array~new
  if \SysFileExists(self~list) then return out
  lines = readLines(self~list)
  do i = 1 to lines~items
    if lines[i]~strip == '' | lines[i]~left(1) == '#' then iterate
    row = splitTabs(lines[i])
    if row~items \= 8 then
      throw user ManualsError description (self~list 'line' i 'has' row~items 'columns, not 8')
    out~append(row)
  end
  return out

::method manuals
  out = .array~new
  do r over self~rows
    out~append(.Manual~new(self~name, r[2], r[3], r[4], self~fullPath(r[1]), r[5], r[6], r[7]))
  end
  return out

::method missing              -- the recorded files that are gone, or whose
  out = .array~new            -- size has changed: arrays (path, reason)
  do r over self~rows
    p = self~fullPath(r[1])
    if \SysFileExists(p) then out~append(.array~of(p, 'missing'))
    else do
      size = .File~new(p)~length
      if size \= r[8] then out~append(.array~of(p, 'was' r[8] 'bytes, is' size))
    end
  end
  return out

::method record               -- add or replace a file's row
  use strict arg file, product, release, title, url, form = '', date = (date('S')~changeStr('/', ''))
  path = .File~new(expand(file))~absolutePath
  if \SysFileExists(path) then throw user ManualsError description ('no file to record:' path)
  if date~length = 8 then date = date~left(4)'-'date~substr(5, 2)'-'date~right(2)
  id = self~relative(path)
  new = .array~of(id, product, release, title, form, url, date, .File~new(path)~length)
  lines = .array~of('# file', 'product', 'release', 'title', 'form', 'url', 'downloaded', 'bytes')
  lines = .array~of(lines~makeString('L', '09'x))
  done = .false
  do r over self~rows
    if pathKey(r[1]) == pathKey(id) then do
      r = new
      done = .true
    end
    lines~append(joinTabs(r))
  end
  if \done then lines~append(joinTabs(new))
  call writeLines self~list, lines
  return path

::method relative private     -- a path as recorded
  use arg path
  root = .File~new(self~settings~path(.Settings~directories, 'documents', '~/Documents'))~absolutePath
  if pathKey(path)~startsWith(pathKey(root)'/') then path = path~substr(root~length + 2)
  else return path
  return path~changeStr(.File~separator, '/')

::method fullPath private
  use arg recorded
  if isAbsolute(recorded) then return recorded
  root = self~settings~path(.Settings~directories, 'documents', '~/Documents')
  return .File~new(root || .File~separator || recorded~changeStr('/', .File~separator))~absolutePath

/* The libraries of pdfxref: IBM indexed PDF packages and folders of PDFs.
pdfxref.cls is loaded only when there is a catalog, because it needs the
native library rxpcre2; without it the other sources still work. */
::class CollectionSource public subclass ManualSource
::method name
  return 'Collections'

::method canSearch
  return self~hasLibraries

::method hasLibraries private
  call SysFileTree catalogDirectory(self~settings) || .File~separator'*.tsv', 'f.', 'FO'
  return f.0 > 0

::method package private      -- pdfxref.cls, loaded once
  expose package
  if var('PACKAGE') then return package
  path = ''
  do
    here = filespec('L', .context~package~name)
    path = here'pdfxref.cls'
    package = .context~package~loadPackage(path)
  catch syntax
    c = condition('O')
    drop package
    if c~message~caselessPos('rxpcre2') > 0 then
      throw user ManualsError description ('cannot load the native library rxpcre2, so the',
        'Collections source and page search are not available (ooRexx' c~code':' c~message,
        'loading' path'); build and install it with rxpcre2' || .File~separator'GNUmakefile')
    throw user ManualsError description ('cannot load pdfxref.cls:' c~message)
  end
  return package

::method catalog private
  return self~package~findClass('Catalog')~new(catalogDirectory(self~settings))

::method manuals
  out = .array~new
  if \self~hasLibraries then return out
  fullPath = self~package~findRoutine('fullPath')
  do
    do lib over self~catalog~libraries
      do r over lib~rows
        if r[5] \== 'yes' then iterate
        hit = .array~of(lib~product, lib~release, lib~root, r)
        out~append(self~toManual(hit, fullPath))
      end
    end
  catch user PdfxrefError
    throw user ManualsError description ('pdfxref:' condition('O')~description)
  end
  return out

::method toManual private
  use arg hit, fullPath
  r = hit[4]
  title = r[3]
  if title == '' then title = r[1]
  date = ''
  if r~items >= 7 then date = r[7]
  return .Manual~new(self~name, hit[1], hit[2], title, fullPath~call(hit), r[2], '', date, hit)

::method search
  use strict arg words
  out = .array~new
  if \self~hasLibraries then return out
  fullPath = self~package~findRoutine('fullPath')
  do
    catalog = self~catalog
    roots = .directory~new
    do lib over catalog~libraries
      roots[lib~product || '00'x || lib~release] = lib~root
    end
    do h over catalog~search(words)     -- (product, release, row, page, line)
      hit = .array~of(h[1], h[2], roots[h[1] || '00'x || h[2]], h[3])
      out~append(.array~of(self~toManual(hit, fullPath), h[4], h[5]))
    end
  catch user PdfxrefError
    throw user ManualsError description ('pdfxref:' condition('O')~description)
  end
  return out

::method add                  -- catalog a collection (kind TOC, an IBM
  use strict arg kind, product, release, root  -- indexed package, or
  do                                           -- FOLDER); pdfxref's result
    return self~catalog~build(kind, product, release, expand(root))
  catch user PdfxrefError
    throw user ManualsError description ('pdfxref:' condition('O')~description)
  end

/* Any other folders, named in the settings */
::class FolderSource public subclass ManualSource
::method name
  return 'Folders'

::method manuals
  out = .array~new
  do n over self~settings~names(.Settings~folders)
    files = .array~new
    do p over documentsUnder(self~settings~path(.Settings~folders, n))
      files~append(.array~of(n, '', p))
    end
    htmlIn = countHtml(files)
    do f over files
      if startsDocument(f[3], htmlIn) then
        out~append(.Manual~new(self~name, n, '', titleOf(f[3], ''), f[3]))
    end
  end
  return out

/* --------------------------------------------------- package managers */

::routine managerClasses public
  return .array~of(.Pacman, .Dpkg, .Rpm, .Brew, .FreeBsdPkg, .WindowsPrograms)

::class PackageManager public
::attribute settings get
::method managerName class abstract
::method init
  expose settings
  use strict arg settings
::method available abstract   -- is it on this system?
::method documents abstract   -- arrays (package, version, path) of the PDF
                              -- and HTML files it installed
::method run                  -- a command's output; a failure is an error
  use strict arg command, okay = 0      -- unless its return code is okay
  out = .array~new; err = .array~new
  address system command with output using (out) error using (err)
  code = rc
  if code \= 0 & code \= okay then do
    message = ''
    do l over err
      if l~strip \== '' then do; message = l~strip; leave; end
    end
    parse var command program .
    throw user ManualsError description (self~class~managerName':' program 'failed, RC='code':' message)
  end
  do i = 1 to out~items; out[i] = out[i]~strip('T', '0D'x); end
  return out

/* Arch Linux, and MSYS2 on Windows.  -Ql gives "package path", and -Q
"package version". */
::class Pacman public subclass PackageManager
::method managerName class
  return 'pacman'

::method root private         -- what its paths are relative to
  root = self~settings~path(.Settings~packages, 'pacman')
  if root == '' & onWindows() then root = 'C:\msys64'
  return root

::method program private
  if onWindows() then return self~root'\usr\bin\pacman.exe'
  return 'pacman'

::method available
  if onWindows() then return SysFileExists(self~program)
  return onPath('pacman')

::method documents
  q = ''
  if onWindows() then q = '"'
  return self~parse(self~run(q || self~program || q '-Q'), self~run(q || self~program || q '-Ql'))

::method parse                -- separate, so that it can be tested anywhere
  use strict arg versions, files
  v = .directory~new
  do l over versions
    parse var l name version .
    v[name] = version
  end
  out = .array~new
  do l over files
    parse var l name path
    if \isDocument(path) then iterate
    if onWindows() then path = self~root || path~changeStr('/', '\')
    version = v[name]
    if version == .nil then version = ''
    out~append(.array~of(name, version, path))
  end
  return out

/* Debian, Ubuntu and their relatives.  dpkg-query -S matches its patterns
against every installed path and gives "package, package: path"; it ends
with 1 if a pattern matches nothing. */
::class Dpkg public subclass PackageManager
::method managerName class
  return 'dpkg'
::method available
  return \onWindows() & onPath('dpkg-query')
::method documents
  return self~parse(self~run("dpkg-query -W -f '${Package} ${Version}\n'"),,
                    self~run("dpkg-query -S '*.pdf' '*.html' '*.htm'", 1))
::method parse
  use strict arg versions, files
  v = .directory~new
  do l over versions
    parse var l name version .
    v[name] = version
  end
  out = .array~new
  do l over files
    parse var l packages ': ' path
    if \isDocument(path) then iterate
    if \inDocTree(path) then iterate
    parse var packages name ',' .
    parse var name name ':' .             -- libc6:amd64
    version = v[name~strip]
    if version == .nil then version = ''
    out~append(.array~of(name~strip, version, path))
  end
  return out

/* Fedora, Red Hat, SUSE */
::class Rpm public subclass PackageManager
::method managerName class
  return 'rpm'
::method available
  return \onWindows() & onPath('rpm') & \onPath('dpkg-query')
::method documents
  return self~parse(self~run("rpm -qa --qf '[%{=NAME} %{=VERSION} %{FILENAMES}\n]'"))
::method parse
  use strict arg files
  out = .array~new
  do l over files
    parse var l name version path
    if isDocument(path) & inDocTree(path) then out~append(.array~of(name, version, path))
  end
  return out

/* Homebrew (macOS, Linux): prefix/Cellar/package/version/share/doc */
::class Brew public subclass PackageManager
::method managerName class
  return 'brew'
::method available
  return \onWindows() & onPath('brew')
::method documents
  cellar = self~run('brew --cellar')[1]
  return self~parse(cellar, documentsUnder(cellar))
::method parse
  use strict arg cellar, files
  out = .array~new
  do path over files
    parse value path~substr(cellar~length + 2) with name '/' version '/' .
    out~append(.array~of(name, version, path))
  end
  return out

/* FreeBSD */
::class FreeBsdPkg public subclass PackageManager
::method managerName class
  return 'pkg'
::method available
  return .rexxInfo~platform~caselessPos('BSD') > 0 & onPath('pkg')
::method documents
  return self~parse(self~run("pkg query '%n %v %Fp'"))
::method parse
  use strict arg files
  out = .array~new
  do l over files
    parse var l name version path
    if isDocument(path) & inDocTree(path) then out~append(.array~of(name, version, path))
  end
  return out

/* Windows has no package manager that can say which files it installed:
winget and the Installed apps page list only programs.  So this takes
each program's directory from the uninstall entries in the registry, and
looks there and in its subdirectories with documentation's usual names. */
::class WindowsPrograms public subclass PackageManager
::method managerName class
  return 'windows'
::method available
  return onWindows()

::method documents
  lines = .array~new
  do key over .array~of('HKLM\SOFTWARE', 'HKLM\SOFTWARE\WOW6432Node', 'HKCU\SOFTWARE')
    lines~appendAll(self~run('reg query "'key'\Microsoft\Windows\CurrentVersion\Uninstall" /s', 1))
  end
  folders = self~settings~get(.Settings~packages, 'document folders',,
            'doc docs documentation documents manual manuals help information')~lower
  out = .array~new
  do p over self~parse(lines)           -- arrays (name, version, directory)
    call SysFileTree p[3]'\*', 'f.', 'FO'
    do i = 1 to f.0
      if isDocument(f.i) then out~append(.array~of(p[1], p[2], f.i))
    end
    call SysFileTree p[3]'\*', 'd.', 'DO'
    do i = 1 to d.0
      if folders~wordPos(filespec('N', d.i)~lower) = 0 then iterate
      do path over documentsUnder(d.i)
        out~append(.array~of(p[1], p[2], path))
      end
    end
  end
  return out

::method parse                -- reg query's output: a line HKEY... begins
  use strict arg lines        -- an entry, and "    name    type    value"
  out = .array~new; seen = .set~new     -- lines follow
  entry = .directory~new
  do l over lines~~append('HKEY')
    if l~left(4) == 'HKEY' then do
      name = entry~entry('DISPLAYNAME')
      dir = self~directoryOf(entry)
      if name \== .nil & dir \== '' then if \seen~hasIndex(pathKey(dir)) then do
        seen~put(pathKey(dir))
        version = entry~entry('DISPLAYVERSION')
        if version == .nil then version = ''
        out~append(.array~of(name, version, dir))
      end
      entry = .directory~new
      iterate
    end
    parse var l name ' REG_' . '    ' value
    entry~setEntry(name~strip, value~strip)
  end
  return out

::method directoryOf private  -- where a program is, or '' if unknown; not
  use arg entry               -- the Windows directory or a whole drive
  dir = entry~entry('INSTALLLOCATION')
  if dir == .nil then dir = ''
  dir = dir~strip('B', '"')~strip
  if dir == '' then do
    u = entry~entry('UNINSTALLSTRING')
    if u == .nil then return ''
    if u~left(1) == '"' then parse var u '"' u '"'
    if u~caselessPos('msiexec') > 0 | u~right(4)~lower \== '.exe' then return ''
    dir = filespec('L', u)
  end
  dir = expandPercent(dir)~strip('T', '\')
  if dir~length < 4 then return ''
  if dir~caselessAbbrev(environment('SystemRoot')) then return ''
  if pathKey(dir) == pathKey(environment('ProgramFiles')) then return ''
  if pathKey(dir) == pathKey(environment('ProgramFiles(x86)')) then return ''
  if \SysIsFileDirectory(dir) then return ''
  return dir

/* ------------------------------------------------------------ viewers */

/* A viewer's command template is a command line in which

  %f        is the file, quoted
  %u        is the file as a URL, quoted, with #page=n for a PDF
  %p        is the page
  [ ... ]   is dropped when no page was asked for

e.g.  okular [-p %p] %f.  Without %f or %u the file is put at the end.
The viewer named system, with an empty template, is the host's own choice;
it cannot be told a page. */
::class Viewer public
::attribute name get
::attribute template get

::method init
  expose name template
  use strict arg name, template

::method showsPage            -- can it be told a page of such a file?
  expose template
  use strict arg file
  return template~pos('%p') > 0 | (template~pos('%u') > 0 & kindOf(file) == 'PDF')

::method command              -- the command line for a file and page;
  expose template             -- windows is an argument for testing
  use strict arg file, page = '', windows = (onWindows())
  file = file~string
  t = template
  if t == '' then do
    if windows then return 'start ""' quoted(file, windows)
    if .rexxInfo~platform~upper == 'DARWIN' then return 'open' quoted(file, windows) '&'
    return 'xdg-open' quoted(file, windows) '>/dev/null 2>&1 &'
  end
  do while t~pos(']', t~pos('[')~max(1)) > t~pos('[') & t~pos('[') > 0
    parse var t before '[' part ']' after
    if page == '' then t = before || after~strip('L')
    else t = before || part || after
  end
  if t~pos('%f') = 0 & t~pos('%u') = 0 then t = t '%f'
  url = fileUrl(file, windows)
  if page \== '' & kindOf(file) == 'PDF' then url = url'#page='page
  -- one pass, so that a % in a file name or URL is not taken for a key
  out = ''
  do while t~pos('%') > 0
    parse var t before '%' +1 key +1 t
    select case key
      when 'f' then value = quoted(file, windows)
      when 'u' then value = quoted(url, windows)
      when 'p' then value = page
      otherwise value = '%'key
    end
    out = out || before || value
  end
  out = out || t
  if windows then return 'start ""' out
  return out '>/dev/null 2>&1 &'

::method show                 -- start the program without waiting for it
  expose name
  use strict arg file, page = ''
  if \SysFileExists(file) then throw user ManualsError description ('no such document:' file)
  cmd = self~command(file, page)
  -- On Linux and the like the command ends in &, so the shell returns 0
  -- even when the program is missing: look for the program first.
  if \onWindows() then do
    program = programOf(cmd)
    if \programExists(program) then throw user ManualsError description,
      ('cannot open' file 'with' name':' program 'is not installed or not on the PATH')
  end
  address system cmd
  if rc \= 0 then throw user ManualsError description,
    (name 'failed to open' file', RC='rc':' cmd)

::routine programOf public    -- the program, the first word of a command
  use strict arg cmd          -- line, without the quotes quoted() puts in
  cmd = cmd~strip('L')
  if cmd~left(1) == "'" | cmd~left(1) == '"' then do
    q = cmd~left(1)
    parse var cmd (q) program (q) .
    return program
  end
  parse var cmd program .
  return program

::routine programExists public   -- a path to a file, or a name on the PATH
  use strict arg program
  if program~pos('/') > 0 | program~pos('\') > 0 then return SysFileExists(program)
  return onPath(program)

::routine quoted public       -- a word of a command line
  use strict arg text, windows = (onWindows())
  if windows then return '"'text'"'
  return "'"text~changeStr("'", "'\''")"'"

::routine fileUrl public      -- a file as a URL
  use strict arg file, windows = (onWindows())
  if windows then file = '/'file~translate('/', '\')
  ok = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/:'
  out = ''
  do c over file~makeArray('')
    if ok~pos(c) > 0 then out = out || c
    else out = out'%'c~c2x
  end
  return 'file://'out

/* The viewers and browsers this package knows, for a new settings file:
arrays (name, template) of those found on this system */
::routine knownViewers public
  use strict arg section
  found = .array~new
  if onWindows() then do
    if section == .Settings~viewers then try = .array~of(,
      .array~of('Adobe Acrobat', '${ProgramFiles}\Adobe\Acrobat DC\Acrobat\Acrobat.exe', '[/A "page=%p"] %f'),,
      .array~of('Adobe Reader', '${ProgramFiles(x86)}\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe', '[/A "page=%p"] %f'),,
      .array~of('Foxit PDF Reader', '${ProgramFiles(x86)}\Foxit Software\Foxit PDF Reader\FoxitPDFReader.exe', '%f [/A page=%p]'),,
      .array~of('SumatraPDF', '${LOCALAPPDATA}\SumatraPDF\SumatraPDF.exe', '[-page %p] %f'),,
      .array~of('SumatraPDF', '${ProgramFiles}\SumatraPDF\SumatraPDF.exe', '[-page %p] %f'))
    else try = .array~of(,
      .array~of('Firefox', '${ProgramFiles}\Mozilla Firefox\firefox.exe', '%u'),,
      .array~of('Chrome', '${ProgramFiles}\Google\Chrome\Application\chrome.exe', '%u'),,
      .array~of('Edge', '${ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe', '%u'))
    do t over try
      if SysFileExists(expand(t[2])) then found~append(.array~of(t[1], '"'expand(t[2])'"' t[3]))
    end
    return found
  end
  if section == .Settings~viewers then try = .array~of(,
    .array~of('Okular', 'okular', '[-p %p] %f'),,
    .array~of('Evince', 'evince', '[-i %p] %f'),,
    .array~of('Zathura', 'zathura', '[-P %p] %f'),,
    .array~of('MuPDF', 'mupdf', '%f [%p]'),,
    .array~of('Xpdf', 'xpdf', '%f [%p]'))
  else try = .array~of(,
    .array~of('Firefox', 'firefox', '%u'),,
    .array~of('Chromium', 'chromium', '%u'),,
    .array~of('Chrome', 'google-chrome', '%u'),,
    .array~of('Konqueror', 'konqueror', '%u'))
  do t over try
    if onPath(t[2]) then found~append(.array~of(t[1], t[2] t[3]))
  end
  return found

/* ---------------------------------------------------------- documents */

::routine kindOf public
  use strict arg file
  ext = file~substr(file~lastPos('.') + 1)~lower
  select
    when ext == 'pdf' then return 'PDF'
    when ext == 'html' | ext == 'htm' | ext == 'xhtml' then return 'HTML'
    otherwise return 'TEXT'
  end

::routine isDocument public   -- a file that could be, or begin, a manual
  use strict arg path
  return kindOf(path) \== 'TEXT'

::routine documentsUnder public         -- the PDF and HTML files in dir and
  use strict arg dir                    -- its subdirectories
  out = .array~new
  do pattern over .array~of('*.pdf', '*.html', '*.htm')
    call SysFileTree dir || .File~separator || pattern, 'f.', 'FSO'
    do i = 1 to f.0
      -- on Windows *.htm also finds *.html
      if kindOf(f.i) == 'TEXT' then iterate
      if pattern == '*.htm' then if f.i~right(5)~lower == '.html' then iterate
      out~append(f.i)
    end
  end
  return out

/* Is the file in a documentation directory: one named doc, docs,
documentation, help, manual, manuals, gtk-doc or devhelp?  dpkg, rpm and
pkg list every file a package installed, and some PDF and HTML files
outside such directories are not manuals (Tom Dyer's test on Ubuntu found
xpdfimport_err, template, dh_view and LICENSE), so those package managers
keep only files in a documentation directory. */
::routine inDocTree public
  use strict arg path
  dirs = path~translate('/', '\')~lower~makeArray('/')
  dirs~delete(dirs~last)      -- the file's own name
  names = 'doc docs documentation help manual manuals gtk-doc devhelp'
  do d over dirs
    if names~wordPos(d) > 0 then return .true
  end
  return .false

/* Is the file in a TeX Live tree: under a directory named texlive, or one
whose name begins with texmf (texmf, texmf-dist, texmf-local, ...)?  TeX
Live installs hundreds of PDFs there, most of them pictures used by LaTeX
packages, so the package source leaves the whole tree out. */
::routine inTexTree public
  use strict arg path
  dirs = path~translate('/', '\')~lower~makeArray('/')
  dirs~delete(dirs~last)      -- the file's own name
  do d over dirs
    if d == 'texlive' | d~abbrev('texmf') then return .true
  end
  return .false

::routine countHtml public    -- how many HTML files each directory has, of
  use strict arg files        -- arrays (package, version, path)
  count = .directory~new
  do f over files
    if kindOf(f[3]) \== 'HTML' then iterate
    d = filespec('L', f[3]~translate('/', '\')~changeStr('/', .File~separator))
    if count~hasIndex(d) then count[d] += 1
    else count[d] = 1
  end
  return count

::routine startsDocument public         -- a manual in HTML is many files:
  use strict arg path, htmlIn           -- show only index.html, or the only
  if kindOf(path) == 'PDF' then return .true    -- file in its directory
  native = path~translate('/', '\')~changeStr('/', .File~separator)
  name = filespec('N', native)~lower
  if name == 'index.html' | name == 'index.htm' then return .true
  return htmlIn[filespec('L', native)] = 1

::routine titleOf public      -- from the file's name; for an index.html,
  use strict arg path, package          -- from the package or directory
  native = path~translate('/', '\')~changeStr('/', .File~separator)
  name = filespec('N', native)
  name = name~left(name~lastPos('.') - 1)
  if \name~caselessEquals('index') then return name
  dir = filespec('L', native)~strip('T', .File~separator)
  do forever                  -- the nearest directory with a telling name
    n = filespec('N', dir)
    if 'html doc docs en manual'~wordPos(n~lower) = 0 then leave
    up = filespec('L', dir)~strip('T', .File~separator)
    if up == dir | up == '' then leave
    dir = up
  end
  if n == '' then return package
  return n

/* ---------------------------------------------------------- utilities */

::routine onWindows public
  return .rexxInfo~platform~upper~abbrev('WINDOWS')

::routine onPath public       -- is a program on the PATH?
  use strict arg program
  return SysSearchPath('PATH', program) \== ''

::routine environment public  -- an environment variable, '' if not set
  use strict arg name
  return value(name, , 'ENVIRONMENT')

::routine home public
  if onWindows() then return environment('USERPROFILE')
  return environment('HOME')

::routine hostDirectory public          -- where the host keeps programs'
  use strict arg which                  -- CONFIG or DATA files
  s = .File~separator
  select
    when onWindows() & which == 'CONFIG' then return environment('APPDATA')s'manuals'
    when onWindows() then return environment('LOCALAPPDATA')s'manuals'
    when .rexxInfo~platform~upper == 'DARWIN' then return home()'/Library/Application Support/manuals'
    when which == 'CONFIG' then do
      d = environment('XDG_CONFIG_HOME')
      if d == '' then d = home()'/.config'
    end
    otherwise
      d = environment('XDG_DATA_HOME')
      if d == '' then d = home()'/.local/share'
  end
  return d'/manuals'

::routine catalogDirectory public       -- of pdfxref and downloads.txt
  use strict arg settings
  d = settings~path(.Settings~directories, 'catalog')
  if d == '' then d = environment('PDFXREF')
  if d == '' then d = hostDirectory('DATA')
  return d

::routine expand public       -- a path from the settings: a leading ~ and
  use strict arg path         -- ${NAME}; / becomes the host's separator
  if path == '~' | path~left(2) == '~/' | path~left(2) == '~\' then path = home() || path~substr(2)
  out = ''
  do while path~pos('${') > 0
    parse var path before '${' name '}' path
    out = out || before || environment(name)
  end
  return (out || path)~changeStr('/', .File~separator)

::routine expandPercent public          -- %NAME% in a registry value
  use strict arg text
  out = ''
  do while text~pos('%') > 0
    parse var text before '%' name '%' rest
    if environment(name) == '' then leave
    out = out || before || environment(name)
    text = rest
  end
  return out || text

::routine isAbsolute public
  use strict arg path
  return path~left(1) == '/' | path~left(1) == '\' | path~substr(2, 1) == ':'

::routine pathKey public      -- equal for two spellings of one path: /, and
  use strict arg path         -- on Windows and macOS no case
  path = path~translate('/', '\')
  if onWindows() | .rexxInfo~platform~upper == 'DARWIN' then return path~lower
  return path

::routine readLines public    -- a text file's lines, without a UTF-8 mark
  use strict arg path         -- or carriage returns
  text = readFile(path)
  if text == .nil then throw user ManualsError description ('cannot open' path)
  if text~left(3) == 'EFBBBF'x then text = text~substr(4)
  out = text~makeArray('0A'x)
  do i = 1 to out~items; out[i] = out[i]~strip('T', '0D'x); end
  return out

::routine writeLines public   -- write a text file, making its directory
  use strict arg path, lines
  path = .File~new(path)~absolutePath
  call mkdirs .File~new(path)~parent
  text = lines~makeString('L', '0A'x) || '0A'x
  if writeBin(path, .array~of(text)) == .nil then
    throw user ManualsError description ('cannot write' path)

::routine splitTabs public
  use strict arg line
  return line~makeArray('09'x)

::routine joinTabs public     -- a tab inside a value would split it
  use strict arg values
  out = .array~new
  do v over values; out~append(v~string~translate(' ', '09'x)); end
  return out~makeString('L', '09'x)

::requires 'toolutil.cls'
