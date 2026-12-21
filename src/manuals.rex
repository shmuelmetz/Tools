/* manuals.rex -- the manuals on this system, wherever they came from:
installed by a package manager, downloaded, in an indexed PDF collection,
or in a folder; list them, search them and show them.

Written by Claude (Opus 5.5), 2026-12-14, for Shmuel (Seymour J.) Metz.
EXPERIMENTAL: tested only on Windows 11; not tested on Linux.
Needs ooRexx 5.3 or later (CATCH and THROW); not for OREXX or TSO/E REXX.

This is the command, and only a wrapper: the package manuals.cls does the
work.  manualsgui.rex is the same in a window.

usage: rexx manuals.rex LIST [SOURCE=s] [word ...]
       rexx manuals.rex SEARCH word ...
       rexx manuals.rex SHOW [SOURCE=s] [PAGE=n] [VIEWER=name] word ...
       rexx manuals.rex ADD TOC|FOLDER product release directory
       rexx manuals.rex RECORD file product release title url [form]
       rexx manuals.rex WHERE product [release]
       rexx manuals.rex CHECK
       rexx manuals.rex SETTINGS

LIST shows the manuals whose product, release, title, form or file name
hold every word (ignoring case): source, product, release, form, kind and
title.  SOURCE= is Collections, Downloads, Packages or Folders, or an
abbreviation.  SEARCH shows the pages that hold every word, in the
collections.  SHOW opens the one manual that matches, in the program the
settings name or VIEWER= does.  ADD catalogs a collection (pdfxref's
BUILD): TOC for an IBM indexed PDF package, FOLDER for a folder of PDFs.
RECORD notes a downloaded file and where it came from; WHERE gives the
directory the layout has for a product.  CHECK lists downloads that are
gone or whose size has changed.  SETTINGS writes the settings file if
there is none, and shows its path.

Messages go to .stderr after 'manuals: '; the return code is then 1.
Besides those of manuals.cls (see its comment):

  no manual matches words
  k manuals match words; name one           (SHOW; they are listed first)
  command needs at least n arguments
  unknown command: word
*/
  args = .array~new
  do a over .sysCargs; args~append(a); end
  if args~items = 0 then do
    say 'usage: rexx manuals.rex LIST|SEARCH|SHOW|ADD|RECORD|WHERE|CHECK|SETTINGS ...'
    exit 1
  end
  command = args[1]~upper
  args~delete(1)
  options = .directory~of(('SOURCE', ''), ('PAGE', ''), ('VIEWER', ''))
  words = .array~new
  do a over args
    parse var a name '=' value
    if a~pos('=') > 1 & options~hasIndex(name~upper) then options[name~upper] = value
    else words~append(a)
  end
  text = words~makeString('L', ' ')
  needed = .directory~of(('SEARCH', 1), ('SHOW', 1), ('ADD', 4), ('RECORD', 5), ('WHERE', 1))

  do
    if needed~hasIndex(command) then if words~items < needed[command] then
      throw user ManualsError description (command 'needs at least' needed[command] 'arguments')
    settings = .Settings~new
    shelf = .Shelf~new(settings)
    source = options['SOURCE']
    if source \== '' then do
      s = shelf~source(source)
      if s \== .nil then source = s~name
    end
    select case command
      when 'LIST' then do
        call listManuals shelf~find(text, source)
        do p over shelf~problems; .stderr~lineOut('manuals:' p); end
      end
      when 'SEARCH' then do h over shelf~search(text)
        say h[1]~product h[1]~release h[1]~form 'p.' h[2]':' h[3]~strip
      end
      when 'SHOW' then do
        found = shelf~find(text, source)
        if found~items = 0 then throw user ManualsError description ('no manual matches' text)
        if found~items > 1 then do
          call listManuals found
          throw user ManualsError description (found~items 'manuals match' text'; name one')
        end
        viewer = shelf~show(found[1], options['PAGE'], options['VIEWER'])
        say found[1]~file '('viewer~name')'
        if options['PAGE'] \== '' then if \viewer~showsPage(found[1]~file) then
          say viewer~name 'cannot be told a page; go to page' options['PAGE']
      end
      when 'ADD' then do
        built = shelf~source('Collections')~add(words[1], words[2], words[3], words[4])
        say built[1]':' built[2]~rows~items 'manuals'
      end
      when 'RECORD' then do
        form = ''
        if words~hasIndex(6) then form = words[6]
        say shelf~source('Downloads')~record(words[1], words[2], words[3], words[4], words[5], form)
      end
      when 'WHERE' then do
        release = ''
        if words~hasIndex(2) then release = words[2]
        say shelf~directoryFor(words[1], release)
      end
      when 'CHECK' then do
        gone = shelf~source('Downloads')~missing
        do g over gone; say g[1]':' g[2]; end
        if gone~items = 0 then say 'every recorded download is there'
      end
      when 'SETTINGS' then do
        if \SysFileExists(settings~file) then settings~save
        say settings~file
      end
      otherwise throw user ManualsError description ('unknown command:' command)
    end
  catch user ManualsError
    .stderr~lineOut('manuals:' condition('O')~description)
    exit 1
  end
  exit 0

::routine listManuals
  use strict arg manuals
  do m over manuals
    say m~source~left(12) m~product~left(24) m~release~left(12) m~form~left(14) m~kind~left(4) m~listTitle
  end

::requires 'manuals.cls'
