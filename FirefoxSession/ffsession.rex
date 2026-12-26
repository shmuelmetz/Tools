/* ffsession.rex -- report on and tidy a Firefox session store.
   Written by Claude (Opus 5), 26 Dec 2026, for Seymour J. Metz (Shmuel).

   Usage: rexx ffsession.rex <command> [options]

     count                       windows, tabs, groups, YouTube tabs
     list [--youtube] [--max n]  one line a tab: host, length, title
     hosts                       how many tabs each host has
     sort <key> [--apply]        key: title, url, host, accessed, length
                                 ('length' asks YouTube, and keeps
                                 non-YouTube tabs in their order at the
                                 front); without --apply it only reports
                                 what the new order would be
     dupes [--apply]             tabs showing a URL another tab shows;
                                 --apply keeps the first of each
     dead [--apply]              YouTube tabs whose video is private or
                                 removed; --apply deletes those tabs
     backup                      copy the session aside and say where

   Options:
     --file <path>  the session store; otherwise FFSESSION_FILE, and
                    otherwise the recovery file of the only profile under
                    the Firefox profiles directory
     --apply        write the change back (every write makes a backup
                    first, and refuses while Firefox is running)
     --force        write even though Firefox is running; Firefox will
                    overwrite it at its next save, so this is for a
                    session file that is not the live one
     --out <path>   write the report to a file as well as to the screen
     --pause <n>    seconds between YouTube requests (default 5)

   The session store itself is never written without a copy of it being
   made first, in the same directory, named sessionstore-before-write-*.

   Exceptions are those of ffsession.cls and ffyoutube.cls, and:
     'ffsession.rex: no command; try --help'
     'ffsession.rex: <command> is not a command'
     'ffsession.rex: no session file: give --file or set FFSESSION_FILE'
     'ffsession.rex: <file> cannot be read'
     'ffsession.rex: Firefox is running; it would overwrite the change'
*/

  call ffMain arg(1)
exit 0

::requires 'ffsession.cls'
::requires 'ffyoutube.cls'


::routine ffMain public
  use strict arg line = ''

  options = ffParse(line)
  command = options['COMMAND']

  if command = '' | command = '--help' | command = 'help' then do
     call ffUsage
     return 0
  end

  file = ffFile(options)
  session = ffSessionRead(file)
  tabs = ffSessionTabs(session)
  say 'session:' file
  say tabs~items 'tabs in' ffSessionWindows(session)~items 'windows'
  say ''

  select case command
     when 'COUNT'  then call ffCount session, tabs
     when 'LIST'   then call ffList tabs, options
     when 'HOSTS'  then call ffHosts tabs, options
     when 'SORT'   then call ffSort session, tabs, options, file
     when 'DUPES'  then call ffDupes session, tabs, options, file
     when 'DEAD'   then call ffDead session, tabs, options, file
     when 'BACKUP' then say 'backup:' ffSessionBackup(file, 'backup')
     otherwise
        raise syntax 93.900 array ('ffsession.rex:' command~lower -
                                   'is not a command; try --help')
  end
  return 0


/* ------------------------------------------------------- the commands */

::routine ffCount
  use strict arg session, tabs

  youtube = 0
  hidden = 0
  do tab over tabs
     if ffUrlYouTubeId(ffTabUrl(tab)) \= '' then youtube = youtube + 1
     if tab~hasIndex('hidden'), tab['hidden'] == .true then hidden = hidden + 1
  end

  groups = 0
  do window over ffSessionWindows(session)
     if window~hasIndex('groups') then groups = groups + window['groups']~items
  end

  say 'YouTube tabs:' youtube
  say 'other tabs  :' (tabs~items - youtube)
  say 'hidden tabs :' hidden
  say 'tab groups  :' groups
  dupes = 0
  byUrl = ffTabsByUrl(tabs)
  do url over byUrl
     if byUrl[url]~items > 1 then dupes = dupes + byUrl[url]~items - 1
  end
  say 'duplicates  :' dupes '(tabs showing a URL another tab shows)'


::routine ffList
  use strict arg tabs, options

  report = .array~new
  shown = 0
  do tab over tabs
     id = ffUrlYouTubeId(ffTabUrl(tab))
     if options['YOUTUBE'], id = '' then iterate
     if options['MAX'] \= '', shown >= options['MAX'] then leave
     shown = shown + 1
     report~append(ffTabHost(tab)~left(28) ffTabTitle(tab)~left(70) ffTabUrl(tab))
  end
  call ffReport report, options
  say shown 'tabs listed'


::routine ffHosts
  use strict arg tabs, options

  count = .directory~new
  do tab over tabs
     host = ffTabHost(tab)
     if host = '' then host = '(no host)'
     if count~hasIndex(host) then count[host] = count[host] + 1
                             else count[host] = 1
  end

  hosts = count~allIndexes
  hosts~sortWith(.ffCountComparator~new(count))
  report = .array~new
  do host over hosts
     report~append(count[host]~right(7) host)
  end
  call ffReport report, options
  say hosts~items 'hosts'


::routine ffSort
  use strict arg session, tabs, options, file

  key = options['KEY']~upper
  if key = '' then
     raise syntax 93.900 array ('ffsession.rex: sort needs a key: title,' -
                                'url, host, accessed or length')

  if key = 'LENGTH' then do
     lengths = ffLengths(tabs, options)
     sorted = ffTabsSorted(tabs, 'KEYS', lengths)
  end
  else
     sorted = ffTabsSorted(tabs, key)

  report = .array~new
  do i = 1 to sorted~items
     tab = sorted[i]
     report~append(i~right(6) ffTabTitle(tab)~left(70) ffTabUrl(tab))
  end
  call ffReport report, options

  if \options['APPLY'] then do
     say 'order computed for' sorted~items 'tabs; --apply would write it'
     return
  end
  call ffPutTabs session, sorted
  call ffWrite file, session, options
  say sorted~items 'tabs written in' key~lower 'order'


::routine ffDupes
  use strict arg session, tabs, options, file

  byUrl = ffTabsByUrl(tabs)
  extra = .array~new
  report = .array~new
  do url over byUrl
     group = byUrl[url]
     if group~items < 2 then iterate
     report~append(group~items~right(4) url)
     do i = 2 to group~items
        extra~append(group[i])
     end
  end
  call ffReport report, options
  say extra~items 'tabs duplicate another tab'

  if extra~items = 0 then return
  if \options['APPLY'] then do
     say '--apply would close them, keeping the first of each'
     return
  end
  call ffDropTabs session, extra
  call ffWrite file, session, options
  say extra~items 'tabs closed'


::routine ffDead
  use strict arg session, tabs, options, file

  pause = options['PAUSE']
  if pause = '' then pause = 5

  /* The length lookup is the cheap test: a batch of 50 costs one request,
     and a video it does not report is one to ask about individually. */
  known = ffLengths(tabs, options)
  suspect = .array~new
  ids = .directory~new
  do tab over tabs
     id = ffUrlYouTubeId(ffTabUrl(tab))
     if id = '' then iterate
     if known~hasIndex(tab~identityHash) then iterate
     suspect~append(tab)
     ids[id] = 1
  end
  say suspect~items 'YouTube tabs were not in the length report; asking about' -
      ids~items 'videos'

  status = ffYouTubeStatuses(ids~allIndexes, 1)
  gone = .array~new
  report = .array~new
  do tab over suspect
     id = ffUrlYouTubeId(ffTabUrl(tab))
     state = status[id]
     if state == .nil then state = 'UNKNOWN'
     report~append(state~left(8) id ffTabTitle(tab)~left(60))
     if state = 'PRIVATE' | state = 'REMOVED' then gone~append(tab)
  end
  call ffReport report, options
  say gone~items 'tabs are private or removed;' -
      (suspect~items - gone~items) 'are live or unknown and stay'

  if gone~items = 0 then return
  if \options['APPLY'] then do
     say '--apply would close the private and removed ones'
     return
  end
  call ffDropTabs session, gone
  call ffWrite file, session, options
  say gone~items 'tabs closed'


/* ------------------------------------------------------------ helpers */

::routine ffLengths
  use strict arg tabs, options

  pause = options['PAUSE']
  if pause = '' then pause = 5

  ids = .array~new
  seen = .set~new
  do tab over tabs
     id = ffUrlYouTubeId(ffTabUrl(tab))
     if id = '' then iterate
     if seen~hasIndex(id) then iterate
     seen~put(id)
     ids~append(id)
  end
  say 'asking YouTube about' ids~items 'videos, 50 at a time'

  details = ffYouTubeDetails(ids, pause)
  say 'YouTube reported' details~items 'of them'

  lengths = .directory~new
  do tab over tabs
     id = ffUrlYouTubeId(ffTabUrl(tab))
     if id = '' then iterate
     if \details~hasIndex(id) then iterate
     if details[id]['LENGTH'] = '' then iterate
     lengths[tab~identityHash] = details[id]['LENGTH']
  end
  return lengths


::routine ffPutTabs
  use strict arg session, sorted

  /* One window keeps every tab; the others are left as they are, which
     is why the sort reports the window count first. */
  windows = ffSessionWindows(session)
  if windows~items > 1 then
     say 'note: only the first window is reordered;' -
         (windows~items - 1) 'other windows are untouched'

  window = windows[1]
  mine = .array~new
  do tab over sorted
     if ffWindowHas(window, tab) then mine~append(tab)
  end
  window['tabs'] = mine
  if window~hasIndex('selected') then window['selected'] = 1
  return mine~items


::routine ffDropTabs
  use strict arg session, drop

  doomed = .set~new
  do tab over drop
     doomed~put(tab~identityHash)
  end
  do window over ffSessionWindows(session)
     keep = .array~new
     do tab over ffWindowTabs(window)
        if doomed~hasIndex(tab~identityHash) then iterate
        keep~append(tab)
     end
     window['tabs'] = keep
     if window~hasIndex('selected') then
        if window['selected'] > keep~items then window['selected'] = keep~items
  end
  return


::routine ffWindowHas
  use strict arg window, tab

  do one over ffWindowTabs(window)
     if one~identityHash == tab~identityHash then return 1
  end
  return 0


::routine ffWrite
  use strict arg file, session, options

  if ffFirefoxRunning(), \options['FORCE'] then
     raise syntax 93.900 array ('ffsession.rex: Firefox is running; it would' -
                                'overwrite the change. Close it, or pass' -
                                '--force for a session file that is not the' -
                                'live one.')
  bytes = ffSessionWrite(file, session)
  say 'written:' file bytes 'bytes'
  return


::routine ffReport
  use strict arg report, options

  do line over report
     say line
  end
  if options['OUT'] = '' then return
  stream = .stream~new(options['OUT'])~~open('write replace')
  do line over report
     stream~lineout(line)
  end
  stream~close
  say 'report also written to' options['OUT']
  return


::routine ffFile
  use strict arg options

  if options['FILE'] \= '' then file = options['FILE']
  else do
     file = value('FFSESSION_FILE', , 'ENVIRONMENT')
     if file = '' then file = ffFindRecovery()
  end
  if file = '' then
     raise syntax 93.900 array ('ffsession.rex: no session file: give --file' -
                                'or set FFSESSION_FILE')
  if .stream~new(file)~query('exists') = '' then
     raise syntax 93.900 array ('ffsession.rex:' file 'cannot be read')
  return file


::routine ffFindRecovery

  appdata = value('APPDATA', , 'ENVIRONMENT')
  if appdata = '' then return ''

  spec = appdata'\Mozilla\Firefox\Profiles\*\sessionstore-backups\recovery.jsonlz4'
  if SysFileTree(spec, 'found.', 'FO') \= 0 then return ''
  if found.0 = 1 then return found.1
  if found.0 > 1 then
     say 'note:' found.0 'profiles have a recovery file; name one with --file'
  return ''


::routine ffParse
  use strict arg line

  options = .directory~new
  options['COMMAND'] = ''
  options['KEY'] = ''
  options['FILE'] = ''
  options['OUT'] = ''
  options['MAX'] = ''
  options['PAUSE'] = ''
  options['APPLY'] = 0
  options['FORCE'] = 0
  options['YOUTUBE'] = 0

  rest = line~strip
  do while rest \= ''
     parse var rest word rest
     select case word~lower
        when '--apply'   then options['APPLY'] = 1
        when '--force'   then options['FORCE'] = 1
        when '--youtube' then options['YOUTUBE'] = 1
        when '--file'    then parse var rest options['FILE'] rest
        when '--out'     then parse var rest options['OUT'] rest
        when '--max'     then parse var rest options['MAX'] rest
        when '--pause'   then parse var rest options['PAUSE'] rest
        otherwise do
           if options['COMMAND'] = '' then options['COMMAND'] = word~upper
                                      else options['KEY'] = word
        end
     end
  end
  if options['COMMAND'] = 'HELP' then options['COMMAND'] = '--HELP'
  return options


::routine ffUsage

  say 'ffsession.rex -- report on and tidy a Firefox session store'
  say ''
  say '  rexx ffsession.rex count'
  say '  rexx ffsession.rex list [--youtube] [--max n] [--out file]'
  say '  rexx ffsession.rex hosts [--out file]'
  say '  rexx ffsession.rex sort title|url|host|accessed|length [--apply]'
  say '  rexx ffsession.rex dupes [--apply]'
  say '  rexx ffsession.rex dead [--apply] [--pause n]'
  say '  rexx ffsession.rex backup'
  say ''
  say 'The file is --file, else FFSESSION_FILE, else the recovery file of'
  say 'the only Firefox profile.  Nothing is written without --apply, every'
  say 'write makes a backup first, and a write is refused while Firefox is'
  say 'running unless --force says the file is not the live one.'
  return


::class ffCountComparator subclass Comparator

::method init
  expose count
  use strict arg count

::method compare
  expose count
  use strict arg left, right

  if count[left] > count[right] then return -1
  if count[left] < count[right] then return 1
  if left~lower < right~lower then return -1
  if left~lower > right~lower then return 1
  return 0
