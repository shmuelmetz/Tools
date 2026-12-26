/* ffyoutube.cls -- what a YouTube video is and whether it is still there.
   Written by Claude (Opus 5), 26 Dec 2026, for Seymour J. Metz (Shmuel).

   Two public endpoints do the work, and neither needs a key or a sign-in:

     /oembed            200 the video is there, 401 or 403 it is private,
                        404 or 400 it was removed or never existed (an id
                        that no video ever had answers 400).
     /watch_videos      up to 50 ids at a time; the page it returns holds
                        ytInitialData, whose playlist panel gives the
                        length, title and channel of each one.

   Routines, all public:

     ffYouTubeStatus(id)              'LIVE', 'PRIVATE', 'REMOVED' or
                                      'UNKNOWN' (anything else, including a
                                      rate limit or a failed fetch)
     ffYouTubeStatuses(ids, pause)    id -> status for an array of ids,
                                      pausing `pause` seconds between
                                      requests (default 1)
     ffYouTubeDetails(ids, pause)     id -> .Directory with LENGTH (seconds),
                                      LENGTHTEXT, TITLE and CHANNEL, in
                                      batches of 50; ids the batch did not
                                      report are left out, which is itself
                                      the sign of a video that is gone
     ffYouTubeSeconds(text)           '3:34' or '1:02:03' -> seconds, '' if
                                      it is not a length

   UNKNOWN is deliberately distinct from REMOVED: a fetch that fails, or a
   429, says nothing about the video, and a caller that deletes tabs must
   not treat it as an answer.  ffYouTubeDetails leaving an id out is not an
   answer either; ask ffYouTubeStatus about those.

   Exceptions:
     'ffyoutube: curl is not on PATH (<rc>)'   no fetch is possible
     'ffyoutube: more than 50 ids in one batch (<n>)'  caller's error

   The fetches go through curl, which every platform here has.  Each
   writes to a file in the directory ffYouTubeWorkDir() names (the
   TEMP/TMP directory, or the current one), and the file is deleted after
   it is read.
*/

::requires 'json.cls'


::routine ffYouTubeStatus public
  use strict arg id

  url = 'https://www.youtube.com/oembed?format=json&url=' || -
        'https://www.youtube.com/watch?v=' || id
  code = ffYouTubeFetch(url, .nil)
  select case code
     when '200' then return 'LIVE'
     when '401', '403' then return 'PRIVATE'
     when '400', '404' then return 'REMOVED'
     otherwise return 'UNKNOWN'
  end


::routine ffYouTubeStatuses public
  use strict arg ids, pause = 1

  status = .directory~new
  do id over ids
     status[id] = ffYouTubeStatus(id)
     if pause > 0 then call SysSleep pause
  end
  return status


::routine ffYouTubeDetails public
  use strict arg ids, pause = 5

  details = .directory~new
  batch = .array~new
  do id over ids
     batch~append(id)
     if batch~items = 50 then do
        call ffYouTubeBatch batch, details
        batch = .array~new
        if pause > 0 then call SysSleep pause
     end
  end
  if batch~items > 0 then call ffYouTubeBatch batch, details
  return details


::routine ffYouTubeBatch
  use strict arg batch, details

  if batch~items > 50 then
     raise syntax 93.900 array ('ffyoutube: more than 50 ids in one batch' -
                                '('batch~items')')

  /* A batch led by a dead video returns no playlist at all, so the
     leader is one already known to answer. */
  ids = ffYouTubeLeader()
  do id over batch
     ids = ids || ',' || id
  end

  page = ffYouTubeWorkDir() || 'ffyt-' || random(1, 999999) || '.html'
  code = ffYouTubeFetch('https://www.youtube.com/watch_videos?video_ids=' || ids, page)
  if code \= '200' then do
     call SysFileDelete page
     return 0
  end

  stream = .stream~new(page)~~open('read')
  html = stream~charin(1, stream~chars)
  stream~close
  call SysFileDelete page

  start = html~pos('ytInitialData')
  if start = 0 then return 0
  start = html~pos('{', start)
  if start = 0 then return 0
  stop = html~pos(';</script>', start)
  if stop = 0 then return 0
  text = html~substr(start, stop - start)

  signal on syntax name notJson
  data = .json~fromJson(text)
  signal off syntax

  panel = ffYouTubePanel(data)
  if panel == .nil then return 0

  do item over panel
     if \item~isA(.Directory) then iterate
     if \item~hasIndex('playlistPanelVideoRenderer') then iterate
     video = item['playlistPanelVideoRenderer']
     if \video~hasIndex('videoId') then iterate
     one = .directory~new
     one['LENGTHTEXT'] = ffYouTubeText(video, 'lengthText')
     one['LENGTH']     = ffYouTubeSeconds(one['LENGTHTEXT'])
     one['TITLE']      = ffYouTubeText(video, 'title')
     one['CHANNEL']    = ffYouTubeText(video, 'shortBylineText')
     details[video['videoId']] = one
  end

  /* The leader is in every batch; report it only if it was asked for. */
  if \batch~hasItem(ffYouTubeLeader()) then
     details~remove(ffYouTubeLeader())
  return details~items

notJson:
  return 0


::routine ffYouTubePanel
  use strict arg data

  if \data~isA(.Directory) then return .nil
  if \data~hasIndex('contents') then return .nil
  here = data['contents']
  do key over .array~of('twoColumnWatchNextResults', 'playlist', 'playlist')
     if \here~isA(.Directory) then return .nil
     if \here~hasIndex(key) then return .nil
     here = here[key]
  end
  if \here~isA(.Directory) then return .nil
  if \here~hasIndex('contents') then return .nil
  return here['contents']


::routine ffYouTubeText
  use strict arg holder, name

  if \holder~hasIndex(name) then return ''
  field = holder[name]
  if \field~isA(.Directory) then return ''
  if field~hasIndex('simpleText') then return field['simpleText']
  if field~hasIndex('runs') then do
     text = ''
     do run over field['runs']
        if run~isA(.Directory), run~hasIndex('text') then text = text || run['text']
     end
     return text
  end
  return ''


::routine ffYouTubeSeconds public
  use strict arg text

  if text = '' then return ''
  parts = .array~new
  rest = text
  do while rest \= ''
     parse var rest piece ':' rest
     if \piece~strip~dataType('W') then return ''
     parts~append(piece~strip)
  end
  if parts~items = 0 | parts~items > 3 then return ''
  seconds = 0
  do piece over parts
     seconds = seconds * 60 + piece
  end
  return seconds


::routine ffYouTubeFetch
  use strict arg url, file

  if file == .nil then target = ffYouTubeNullDevice()
                  else target = file
  out = .array~new
  command = 'curl -sL -o "' || target || '" -w "%{http_code}" "' || url || '"'
  address command command with output using (out) error using (.array~new)
  if rc \= 0 then
     raise syntax 93.900 array ('ffyoutube: curl is not on PATH or failed' -
                                '(rc' rc')')
  if out~items = 0 then return ''
  return out[1]~strip


::routine ffYouTubeWorkDir public

  do name over .array~of('TEMP', 'TMP')
     dir = value(name, , 'ENVIRONMENT')
     if dir \= '' then do
        if dir~right(1) \= '\', dir~right(1) \= '/' then dir = dir || '\'
        return dir
     end
  end
  return ''


::routine ffYouTubeNullDevice public

  if SysVersion()~caselessAbbrev('WIN') then return 'NUL'
  return '/dev/null'


/* The leader of every batch: a video that has answered since 2009 and is
   not going anywhere.  If it ever does, a batch returns no playlist and
   ffYouTubeDetails reports nothing, which the caller treats as "ask
   ffYouTubeStatus", not as "removed". */
::routine ffYouTubeLeader public
  return 'dQw4w9WgXcQ'
