/* ffsession.cls -- read, change and write a Firefox session store.
   Written by Claude (Opus 5), 26 Dec 2026, for Seymour J. Metz (Shmuel).

   A session store is a mozLz40 container (RexxLZ4's mozlz4.cls) holding
   JSON (ooRexx's json.cls).  Nothing here is Firefox-version specific
   beyond the shape of that JSON: a session has windows, a window has
   tabs and groups, and a tab has entries, of which the one at its index
   is the page it shows.

   Routines, all public:

     ffSessionRead(file)            the session as a .Directory
     ffSessionWrite(file, session)  write it back, verified
     ffSessionBackup(file, label)   copy the file aside; returns the copy
     ffSessionWindows(session)      the windows, an .Array
     ffSessionTabs(session)         every tab of every window, an .Array
     ffWindowTabs(window)           the tabs of one window
     ffTabEntry(tab)                the entry a tab shows
     ffTabUrl(tab) / ffTabTitle(tab)
     ffTabHost(tab)                 the host of its URL, lowercased
     ffTabGroupId(tab)              its tab-group id, '' if none
     ffTabAccessed(tab)             lastAccessed, 0 if absent
     ffUrlYouTubeId(url)            the video id in a YouTube URL, '' if none
     ffTabsSorted(tabs, key, keys)  a sorted copy; see below
     ffTabsByUrl(tabs)              url -> .Array of tabs, for duplicates
     ffFirefoxRunning()             1 if firefox is up

   ffTabsSorted sorts on a key the caller names: 'TITLE', 'URL', 'HOST',
   'ACCESSED', or 'KEYS' to sort on a directory of tab identity -> value
   passed as the third argument (that is how the tab lengths of a
   YouTube sort get in).  Tabs with no value in that directory sort last.

   Exceptions, all .SyntaxError with a message naming the file:
     'ffsession: <file> is not a Firefox session: <reason>'
     'ffsession: <file> holds no windows'
     'ffsession: <file> did not survive the round trip, nothing written'
     'ffsession: sort key <key> is not one of ...'
   mozlz4.cls raises its own for a bad container.

   The write is deliberate about not losing a session: it serializes,
   compresses, decompresses and parses again, and compares the text and
   the tab count before it replaces anything.  It also copies the file
   aside first, so a session is never overwritten without a backup.
*/

::requires 'json.cls'
::requires 'mozlz4.cls'


/* ---------------------------------------------------------------- read */

::routine ffSessionRead public
  use strict arg file

  text = mozlz4Read(file)
  signal on syntax name badJson
  session = .json~fromJson(text)
  signal off syntax

  if \session~isA(.Directory) then
     raise syntax 93.900 array ('ffsession:' file 'is not a Firefox session:' -
                                'its JSON is a' session~class~id', not an object')
  if \session~hasIndex('windows') then
     raise syntax 93.900 array ('ffsession:' file 'is not a Firefox session:' -
                                'it has no windows member')
  if session['windows']~items = 0 then
     raise syntax 93.900 array ('ffsession:' file 'holds no windows')
  return session

badJson:
  raise syntax 93.900 array ('ffsession:' file 'is not a Firefox session: its' -
                             'content is not JSON ('condition('o')~message')')


/* --------------------------------------------------------------- write */

::routine ffSessionWrite public
  use strict arg file, session

  text = .json~toJson(session)
  block = mozlz4Encode(text)

  /* Read it back the way Firefox will, before anything is overwritten. */
  again = mozlz4Decode(block)
  if again \== text then
     raise syntax 93.900 array ('ffsession:' file 'did not survive the round' -
                                'trip, nothing written')
  checked = .json~fromJson(again)
  if ffSessionTabs(checked)~items \= ffSessionTabs(session)~items then
     raise syntax 93.900 array ('ffsession:' file 'did not survive the round' -
                                'trip, nothing written: the tab count changed')

  if .stream~new(file)~query('exists') \= '' then
     call ffSessionBackup file, 'before-write'

  stream = .stream~new(file)
  stream~open('write replace')
  stream~charout(block)
  stream~close
  return block~length


::routine ffSessionBackup public
  use strict arg file, label = 'backup'

  stamp = .DateTime~new~string
  stamp = stamp~changeStr('-', '')~changeStr(':', '')~left(15)
  copy = filespec('location', file) || 'sessionstore-' || label || '-' || -
         stamp || '.jsonlz4'

  in = .stream~new(file)~~open('read')
  bytes = in~charin(1, in~chars)
  in~close
  out = .stream~new(copy)~~open('write replace')
  out~charout(bytes)
  out~close
  return copy


/* --------------------------------------------------- windows and tabs */

::routine ffSessionWindows public
  use strict arg session
  return session['windows']


::routine ffSessionTabs public
  use strict arg session

  tabs = .array~new
  do window over session['windows']
     do tab over ffWindowTabs(window)
        tabs~append(tab)
     end
  end
  return tabs


::routine ffWindowTabs public
  use strict arg window
  if \window~hasIndex('tabs') then return .array~new
  return window['tabs']


::routine ffTabEntry public
  use strict arg tab

  if \tab~hasIndex('entries') then return .nil
  entries = tab['entries']
  if entries~items = 0 then return .nil
  if tab~hasIndex('index') then do
     i = tab['index']
     if i~dataType('W') then
        if i >= 1, i <= entries~items then return entries[i]
  end
  return entries[entries~items]


::routine ffTabUrl public
  use strict arg tab

  entry = ffTabEntry(tab)
  if entry == .nil then return ''
  if \entry~hasIndex('url') then return ''
  return entry['url']


::routine ffTabTitle public
  use strict arg tab

  entry = ffTabEntry(tab)
  if entry == .nil then return ''
  if entry~hasIndex('title') then return entry['title']
  return ffTabUrl(tab)


::routine ffTabHost public
  use strict arg tab

  url = ffTabUrl(tab)
  parse var url . '://' rest
  if rest = '' then return ''
  parse var rest host '/' .
  parse var host before '@' after             /* userinfo, if any */
  if after \= '' then host = after
                else host = before
  parse var host host ':' .
  return host~lower


::routine ffTabGroupId public
  use strict arg tab

  if \tab~hasIndex('groupId') then return ''
  if tab['groupId'] == .nil then return ''
  return tab['groupId']


::routine ffTabAccessed public
  use strict arg tab

  if \tab~hasIndex('lastAccessed') then return 0
  if \tab['lastAccessed']~dataType('N') then return 0
  return tab['lastAccessed']


::routine ffUrlYouTubeId public
  use strict arg url

  lower = url~lower
  if lower~pos('youtube.com/watch') > 0 then do
     parse var url . '?' query
     do while query \= ''
        parse var query name '=' value '&' query
        if name~lower = 'v' then return value
     end
     return ''
  end
  if lower~pos('youtu.be/') > 0 then do
     parse var url . 'youtu.be/' id
     parse var id id '?' .
     parse var id id '&' .
     return id
  end
  if lower~pos('youtube.com/shorts/') > 0 then do
     parse var url . '/shorts/' id
     parse var id id '?' .
     return id
  end
  return ''


/* ------------------------------------------------------------- sorting */

::routine ffTabsSorted public
  use strict arg tabs, key = 'TITLE', values = .nil

  key = key~upper
  known = .set~of('TITLE', 'URL', 'HOST', 'ACCESSED', 'KEYS')
  if \known~hasIndex(key) then
     raise syntax 93.900 array ('ffsession: sort key' key 'is not one of' -
                                'TITLE, URL, HOST, ACCESSED or KEYS')
  if key = 'KEYS', values == .nil then
     raise syntax 93.900 array ('ffsession: sort key KEYS needs a directory' -
                                'of tab identity -> value as its third argument')

  sorted = tabs~allItems                      /* a copy; tabs is untouched */
  sorted~sortWith(.ffTabComparator~new(key, values))
  return sorted


/* ---------------------------------------------------------- duplicates */

::routine ffTabsByUrl public
  use strict arg tabs

  byUrl = .directory~new
  do tab over tabs
     url = ffTabUrl(tab)
     if url = '' then iterate
     if \byUrl~hasIndex(url) then byUrl[url] = .array~new
     byUrl[url]~append(tab)
  end
  return byUrl


/* ------------------------------------------------------- is it running */

::routine ffFirefoxRunning public

  if SysVersion()~caselessAbbrev('WIN') then
     command = 'tasklist /fi "imagename eq firefox.exe" /nh'
  else
     command = 'ps -A'

  out = .array~new
  address command command with output using (out) error using (.array~new)
  do line over out
     if line~caselessPos('firefox') > 0 then return 1
  end
  return 0


/* ---------------------------------------------------------- comparator */

::class ffTabComparator public subclass Comparator

::method init
  expose key values
  use strict arg key, values = .nil

::method compare
  expose key values
  use strict arg left, right

  a = self~keyOf(left)
  b = self~keyOf(right)
  if a == .nil, b == .nil then return 0       /* both unknown: keep order */
  if a == .nil then return 1                  /* unknown sorts last */
  if b == .nil then return -1
  if a~dataType('N'), b~dataType('N') then do
     if a < b then return -1
     if a > b then return 1
     return 0
  end
  a = a~string~lower
  b = b~string~lower
  if a < b then return -1
  if a > b then return 1
  return 0

::method keyOf private
  expose key values
  use strict arg tab

  select case key
     when 'TITLE'    then return ffTabTitle(tab)
     when 'URL'      then return ffTabUrl(tab)
     when 'HOST'     then return ffTabHost(tab)
     when 'ACCESSED' then return ffTabAccessed(tab)
     when 'KEYS'     then do
        if values~hasIndex(tab~identityHash) then return values[tab~identityHash]
        return .nil
     end
     otherwise return ''
  end
