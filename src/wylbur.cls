/* wylbur.cls -- WYLBUR edit format (RECFM=U) blocks: decode them to
numbered lines, and encode numbered lines into blocks.

Written by Claude (Opus 5.5), 2026-12-09, for Seymour J. Metz (Shmuel),
from the decoder first written for fdrread.rex.  Parallel version:
wylbur.py, whose comment gives the layout (from G. Postpischil's WDCOM
and compression routines in @SERVICE, CBT Tape File 860), the two forms
of line numbers, and how a load module's directory entry is told apart.

Needs ooRexx 5.0 or later (no classic REXX), with toolutil.cls.  It
does not use CATCH or THROW, which need ooRexx 5.3: the installed rexx
is 5.2.  Load it with ::requires 'wylbur.cls'.  The
routines never print; their names start with wyl (but loadModule),
so as not to clash with xmiread.cls's decode or the built-in FORM.  wylDecode and wylText return .nil for blocks that are
not WYLBUR edit format; wylEncode returns .array~of(.nil, why) for a line
it cannot store, where why is one of

  line n has k bytes, more than 232
  line number x is not above the one before it, y
  line number x is over 9999.999     (halfword form)
  line number x is over 99999.999    (fullword form)

Blocks and lines are arrays of strings; a line is .array~of(number,
EBCDIC text), the number in thousandths (wylDecode gives the raw number).
*/
  return                      -- nothing to set up

::routine wylMaxLen public    -- WYLRECLN in @SERVICE: the longest line
  return 232

::routine loadModule public   -- is a directory entry with user data ud
  use arg ud, ttrs            -- holding ttrs TTRs a load module's: 11 to
  h = ud~length % 2           -- 23 halfwords, at least one TTR (the
  return h >= 11 & h <= 23 & ttrs >= 1    -- link-edit test of @SERVICE)

::routine wylDecode public    -- WYLBUR blocks -> array of (raw number,
  use arg blocks              -- text), or .nil if a block does not parse
  numeric digits 12
  out = .array~new
  do d over blocks
    if d~length < 2 then return .nil
    used = hw(d, 1)
    nih = used >= 32768
    if nih then used = used - 32768
    if used > d~length | used < 2 then return .nil
    p = 3
    do while p - 1 < used
      if p + 4 > used then return .nil
      if nih then do                       -- NIH: line flags in the top
        fl = d~subchar(p)~c2d              -- five bits of the number
        num = ((fl // 8)~d2c(1) || d~substr(p + 1, 3))~c2d
      end
      else do
        fl = 0
        num = d~substr(p, 4)~c2d
      end
      if nih & bit(fl, 8) then do
        ln = hw(d, p + 4); t = p + 6
      end
      else do
        ln = d~subchar(p + 4)~c2d; t = p + 5
      end
      if t - 1 + ln > used then return .nil
      txt = sub(d, t, ln)
      p = t + ln
      if nih & bit(fl, 16) then do         -- raw (uncompressed) line
        out~append(.array~of(num, txt))
        iterate
      end
      line = .mutableBuffer~new
      q = 1
      do while q <= txt~length
        c = txt~subchar(q)~c2d
        nb = c // 16
        line~append('40'x~copies(c % 16) || sub(txt, q + 1, nb))
        q = q + 1 + nb
      end
      if q - 1 \= txt~length then return .nil
      out~append(.array~of(num, line~string))
    end
  end
  return out

::routine wylForm public      -- 'H' if the raw numbers are halfword pairs,
  use arg raws                -- else 'F' (see wylbur.py)
  numeric digits 12
  if raws~items = 0 then return 'F'
  anyInt = .false
  do r over raws
    hi = r % 65536; lo = r // 65536
    if lo >= 1000 | hi > 9999 then return 'F'
    if hi > 0 then anyInt = .true
  end
  if anyInt then return 'H'
  return 'F'

::routine wylNumbers public   -- the raw numbers of a member, in thousandths
  use arg raws
  numeric digits 12
  out = .array~new
  h = wylForm(raws) == 'H'
  do r over raws
    if h then out~append((r % 65536) * 1000 + r // 65536)
    else out~append(r)
  end
  return out

::routine wylText public      -- a RECFM=U member or data set (its blocks)
  use arg blocks, ud = .nil, ttrs = 0   -- as WYLBUR lines (number in
  if ud \== .nil then         -- thousandths, text), or .nil if it is not
    if loadModule(ud, ttrs) then return .nil   -- WYLBUR edit format: a
  w = wylDecode(blocks)          -- load module by its directory entry (ud,
  if w == .nil then return .nil   -- ttrs), or blocks that do not parse
  if w~items = 0 then return .nil
  raws = .array~new
  do x over w; raws~append(x[1]); end
  nums = wylNumbers(raws)
  out = .array~new
  do i = 1 to w~items; out~append(.array~of(nums[i], w[i][2])); end
  return out

::routine wylShow public      -- thousandths -> 'iiii.fff', as WYLBUR
  use arg n                   -- shows a line number
  numeric digits 12
  return n % 1000 || '.' || (n // 1000)~right(3, 0)

::routine wylParse public     -- 'iiii.fff' (or 'iiii') -> thousandths,
  use arg s                   -- or .nil
  numeric digits 12
  digits = '0123456789'
  parse value s~strip with i '.' f
  if i == '' | i~verify(digits) > 0 then return .nil
  if f~verify(digits) > 0 | f~length > 3 then return .nil
  return i * 1000 + f~left(3, '0')

::routine wylCompress public  -- EBCDIC line -> stored text (groups
  use arg text                -- bbbbnnnn), trailing blanks dropped
  text = text~strip('T', '40'x)
  out = .mutableBuffer~new
  p = 1
  do while p <= text~length
    b = 0
    do while p <= text~length & b < 15
      if text~subchar(p) \== '40'x then leave
      b = b + 1; p = p + 1
    end
    q = p
    do while q <= text~length & q - p < 15
      if text~subchar(q) == '40'x then leave
      q = q + 1
    end
    out~append((b * 16 + q - p)~d2c(1) || sub(text, p, q - p))
    p = q
  end
  return out~string

::routine wylEncode public    -- lines (thousandths, EBCDIC text) ->
  use arg lines, limit, numform = 'F'   -- .array~of(blocks of at most
  numeric digits 12
  blocks = .array~new         -- limit bytes), numbers in form numform
  cur = .mutableBuffer~new    -- ('F' or 'H'); or .array~of(.nil, why)
  prev = -1
  do n = 1 to lines~items
    num = lines[n][1]; t = lines[n][2]~strip('T', '40'x)
    if t~length > wylMaxLen() then
      return .array~of(.nil, 'line' n 'has' t~length 'bytes, more than' wylMaxLen())
    if num <= prev then
      return .array~of(.nil, 'line number' wylShow(num) 'is not above the one before it,' wylShow(prev))
    if numform == 'H' then do
      if num > 9999999 then
        return .array~of(.nil, 'line number' wylShow(num) 'is over 9999.999')
      raw = (num % 1000) * 65536 + num // 1000
    end
    else do
      if num > 99999999 then
        return .array~of(.nil, 'line number' wylShow(num) 'is over 99999.999')
      raw = num
    end
    prev = num
    st = wylCompress(t)
    rec = raw~d2c(4) || st~length~d2c(1) || st
    if cur~length > 0 & 2 + cur~length + rec~length > limit then do
      blocks~append((2 + cur~length)~d2c(2) || cur~string)
      cur = .mutableBuffer~new
    end
    cur~append(rec)
  end
  if cur~length > 0 then blocks~append((2 + cur~length)~d2c(2) || cur~string)
  return .array~of(blocks)

::requires 'toolutil.cls'
