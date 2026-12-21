/* manuals-test.rex -- tests of manuals.cls that need no package manager and
open no window.  Written by Claude (Opus 5.5), 2026-12-14, for Shmuel
(Seymour J.) Metz.  Needs ooRexx 5.3.  Return code: the number of failures. */
  .local~bad = 0; .local~count = 0
  arg dir .
  if dir == '' then dir = value('TEMP', , 'ENVIRONMENT')
  ini = dir || .File~separator'manuals-test.ini'
  call SysFileDelete ini

  -- the package managers' output, as their manuals describe it
  s = .Settings~new(ini)
  call same 'dpkg', .Dpkg~new(s)~parse(.array~of('libc6 2.39-0', 'gawk 1:5.2.1-2'),,
    .array~of('gawk: /usr/share/doc/gawk/gawk.pdf', 'libc6:amd64, libc6:i386: /usr/share/doc/libc6/a b.html',,
              'diversion by dash from: /bin/sh')),,
    'gawk|1:5.2.1-2|/usr/share/doc/gawk/gawk.pdf libc6|2.39-0|/usr/share/doc/libc6/a b.html'
  call same 'rpm', .Rpm~new(s)~parse(.array~of('gcc 14.2.1 /usr/share/doc/gcc/x y.pdf', 'gcc 14.2.1 /usr/bin/gcc')),,
    'gcc|14.2.1|/usr/share/doc/gcc/x y.pdf'
  call same 'pkg', .FreeBsdPkg~new(s)~parse(.array~of('gmp 6.3.0 /usr/local/share/doc/gmp/index.html')),,
    'gmp|6.3.0|/usr/local/share/doc/gmp/index.html'
  call same 'brew', .Brew~new(s)~parse('/opt/homebrew/Cellar', .array~of('/opt/homebrew/Cellar/zstd/1.5.6/share/doc/z.html')),,
    'zstd|1.5.6|/opt/homebrew/Cellar/zstd/1.5.6/share/doc/z.html'

  -- command lines
  v = .Viewer~new('Okular', 'okular [-p %p] %f')
  call eq 'page', v~command("/d/it's 100%f.pdf", 12, .false), "okular -p 12 '/d/it'\''s 100%f.pdf' >/dev/null 2>&1 &"
  call eq 'no page', v~command('/d/a.pdf', '', .false), "okular '/d/a.pdf' >/dev/null 2>&1 &"
  call eq 'url', .Viewer~new('F', 'firefox %u')~command('/d/z!OS #1.pdf', 3, .false),,
    "firefox 'file:///d/z%21OS%20%231.pdf#page=3' >/dev/null 2>&1 &"
  call eq 'windows url', .Viewer~new('F', '"f.exe" %u')~command('C:\a b.pdf', 3, .true), 'start "" "f.exe" "file:///C:/a%20b.pdf#page=3"'
  call eq 'html has no page', .Viewer~new('F', 'f %u')~command('/a.html', 3, .false), "f 'file:///a.html' >/dev/null 2>&1 &"
  call eq 'bare program', .Viewer~new('X', 'xpdf')~command('/a.pdf', , .false), "xpdf '/a.pdf' >/dev/null 2>&1 &"

  -- settings: one change leaves the other lines alone
  s~set('layout', 'z/OS', 'IBM/zOS/{release}')
  s~set('new section', 'a', 'b')
  s~save
  t = .Settings~new(ini)
  call eq 'set', t~get('LAYOUT', 'Z/os'), 'IBM/zOS/{release}'
  call eq 'new section', t~get('new section', 'A'), 'b'
  call eq 'default kept', t~get('layout', 'default'), '{product}/{release}'
  call eq 'comment kept', readLines(ini)[1]~left(1), ';'
  call eq 'drop', t~drop('layout', 'z/OS') t~get('layout', 'z/OS', 'gone'), '1 gone'

  -- layout
  s~set('directories', 'documents', dir)
  shelf = .Shelf~new(s); d = .File~separator
  call eq 'layout', shelf~directoryFor('z/OS', 'V3R2'), dir || d'IBM'd'zOS'd'V3R2'
  call eq 'default layout', shelf~directoryFor('PL/I', ''), dir || d'PL!I'
  s~set('layout', 'bad', '{nothing}')
  call throws 'bad layout', shelf, 'directoryFor', 'bad', "layout '{nothing}' for bad has an unknown name {nothing}"
  s~set('packages', 'managers', 'pacmann')
  call eq 'a bad source does not stop the rest', shelf~manuals~class~id shelf~problems[1],,
    "Array Packages: unknown package manager 'pacmann' in [packages] managers"
  call throws 'no viewer', shelf, 'viewerFor', 'PDF', "no 'nosuch' in [PDF viewers]"
  call writeLines ini, .array~of('[a]', 'rubbish')
  call throws 'bad settings', .Settings, 'new', ini, ini 'line 2 is neither a section, a setting nor a comment: rubbish'

  -- which HTML files begin a manual
  f = .array~of(.array~of('p', '', '/u/one.html'), .array~of('p', '', '/v/a.html'), .array~of('p', '', '/v/index.html'))
  h = countHtml(f)
  call eq 'html', startsDocument(f[1][3], h) startsDocument(f[2][3], h) startsDocument(f[3][3], h), '1 0 1'
  call eq 'title', titleOf('/usr/share/doc/gmp/html/index.html', 'p') titleOf('/x/y.v2.pdf', ''), 'gmp y.v2'

  -- TeX Live trees are left out of the package source
  call eq 'doc tree', inDocTree('/usr/share/doc/gawk/gawk.pdf') inDocTree('/usr/share/gtk-doc/html/glib/index.html'),
    inDocTree('/usr/lib/libreoffice/share/xpdfimport/xpdfimport_err.pdf') inDocTree('/usr/share/pandoc/data/templates/default.html'), '1 1 0 0'
  call same 'dpkg leaves out non-docs', .Dpkg~new(s)~parse(.array~of('pandoc-data 3.1'),,
    .array~of('pandoc-data: /usr/share/pandoc/data/templates/default.html', 'pandoc-data: /usr/share/doc/pandoc-data/README.html')),,
    'pandoc-data|3.1|/usr/share/doc/pandoc-data/README.html'
  call eq 'program', programOf("okular -p 3 '/a.pdf' >/dev/null 2>&1 &") programOf("'/opt/my viewer/v' '/a.pdf'"), 'okular /opt/my viewer/v'
  call eq 'no such program', programExists('no-such-viewer-xyzzy') programExists('/no/such/viewer'), '0 0'
  call eq 'tex tree', inTexTree('/usr/share/texlive/texmf-dist/tex/latex/hat.pdf'),
    inTexTree('/usr/share/texmf/doc/x.pdf') inTexTree('C:\msys64\usr\share\texmf-dist\doc\y.pdf'),
    inTexTree('/usr/share/doc/gawk/gawk.pdf') inTexTree('/usr/share/doc/texlive.pdf'), '1 1 1 0 0'

  -- a file that is not there is marked in lists
  call eq 'missing', .Manual~new('Packages', 'p', '', 'Gone', dir || .File~separator'no such.pdf')~listTitle,
    .Manual~new('Packages', 'p', '', 'Here', ini)~listTitle, 'Gone (missing) Here'

  call SysFileDelete ini
  say .local~count 'tests,' .local~bad 'failures'
  exit .local~bad

::routine eq
  use arg name, got, want
  .local~count += 1
  if got == want then return
  .local~bad += 1
  say 'FAILED' name; say '  got ' got; say '  want' want

::routine same
  use arg name, rows, want
  text = .array~new
  do r over rows; text~append(r~makeString('L', '|')); end
  call eq name, text~makeString('L', ' '), want

::routine throws
  use arg name, object, message, argument, want
  got = 'nothing thrown'
  do
    if message == 'viewerFor' then object~viewer(argument, 'nosuch')
    else object~sendWith(message, .array~of(argument))
  catch user ManualsError
    got = condition('O')~description
  end
  call eq name, got, want

::requires 'manuals.cls'
