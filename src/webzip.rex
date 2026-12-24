/* webzip.rex -- list the local files that web pages need, for zip.

Written by Claude (Opus 5.6), 2026-12-23, for Seymour J. Metz (Shmuel),
generalized from his webzip.cmd for OS/2.  This is the command, and only
a wrapper: the package webzip.cls does the work, and its comment says
which links are followed.  Needs ooRexx 5.0 or later; not for OREXX or
TSO/E REXX.

usage: rexx webzip.rex [page.html ...] | zip -@9 output.zip

  page.html  the pages to start from.  Without any, the names in
             WEB_MASTERS are used.

Environment
  WEB_ROOT     the top directory of the web site.  Optional: with it, links
               that start with / can be followed, and links to files
               outside it are refused.
  WEB_MASTERS  the pages to start from, separated by blanks (a name with
               blanks in double quotes), relative to WEB_ROOT

The files are listed on standard output, one a line, each once.  Names
below the current directory are relative to it, so run it from the top of
the site for relative names in the zip file.

Links that lead nowhere are reported on standard error, after 'webzip: '.
Return code: 0; 1 if there was such a link, or no page to start from.
*/
  root = value('WEB_ROOT', , 'ENVIRONMENT')
  masters = .array~new
  do a over .sysCargs; masters~append(a); end
  if masters~items = 0 then
    do name over splitArgs(value('WEB_MASTERS', , 'ENVIRONMENT'))
      if root \== '' then name = root || .File~separator || name
      masters~append(name)
    end
  help = masters~items = 0
  if \help then help = wordPos(masters[1], '-h --help /?') > 0
  if help then do
    .stderr~lineOut('usage: rexx webzip.rex [page.html ...] | zip -@9 output.zip')
    .stderr~lineOut('       without a page, WEB_MASTERS names the pages, relative to WEB_ROOT')
    exit 1
  end
  problems = .array~new
  do file over webFiles(masters, root, problems); say file; end
  do problem over problems; .stderr~lineOut('webzip:' problem); end
  exit problems~items > 0

::requires 'webzip.cls'
::requires 'toolutil.cls'
