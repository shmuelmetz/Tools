/* toolutil.cls -- routines shared by the tools: command-line parsing,
whole-file I/O, directories, binary fields, UTF-8, sorting, HTML
entities.

Written by Claude (Opus 5.5), 2026-12-09, for Shmuel (Seymour J.) Metz,
from routines first written for xmiread.rex, fdrread.rex and pdfxref.cls.
Parallel version: toolutil.py (Python), for the routines Python's own
library does not already provide.  Needs ooRexx 5.0 or later (.File,
.MutableBuffer, [] on stems and collections) with RexxUtil; not for OREXX
or TSO/E REXX.  It does not use CATCH or THROW, which need ooRexx 5.3:
the installed rexx is 5.2.

Load it with ::requires 'toolutil.cls'.  The routines return values and
never print; a routine that can fail returns .nil, and the caller reports
the error. */

  return                      -- nothing to set up

/* ------------------------------------------------------------ command line */

::routine splitArgs public    -- command line -> words, by the rules the
  use arg line                -- Microsoft C runtime uses for argv (so the
  words = .array~new          -- .rex commands see the words Python does):
  w = .nil                    -- blanks and tabs outside quotes separate
  inq = .false                -- words; a " anywhere starts or ends quoting
  p = 1                       -- and is dropped; inside quotes "" is one ";
  n = line~length             -- 2k backslashes before a " are k
  ws = ' ' || '09'x           -- backslashes (and the " quotes), 2k+1 are
  do while p <= n             -- k and a literal "; other backslashes are
    c = line~subchar(p)       -- literal
    if \inq & ws~pos(c) > 0 then do
      if w \== .nil then words~append(w~string)
      w = .nil
      p = p + 1
      iterate
    end
    if w == .nil then w = .mutableBuffer~new
    if c == '\' then do
      k = line~verify('\', , p) - p
      if k < 0 then k = n - p + 1          -- backslashes to the end
      if line~subchar(p + k) == '"' then do
        w~append('\'~copies(k % 2))
        p = p + k
        if k // 2 = 1 then do; w~append('"'); p = p + 1; end
      end
      else do
        w~append('\'~copies(k)); p = p + k
      end
      iterate
    end
    if c == '"' then do
      if inq & line~subchar(p + 1) == '"' then do
        w~append('"'); p = p + 2
      end
      else do
        inq = \inq; p = p + 1
      end
      iterate
    end
    w~append(c)
    p = p + 1
  end
  if w \== .nil then words~append(w~string)
  return words

::routine splitOptions public  -- arguments NAME=value whose NAME (any case)
  use arg args, opt             -- is an index of opt (a stem or directory)
  words = .array~new            -- set opt[NAME]; the other arguments are
  do a over args                -- returned, in order
    parse var a name '=' val
    if a~pos('=') > 0 & opt~hasIndex(name~upper) then opt[name~upper] = val
    else words~append(a)
  end
  return words

/* ------------------------------------------------------------ files */

::routine readFile public     -- the whole file as one string; .nil if it
  use arg path                -- cannot be opened
  f = .stream~new(path)
  if f~open('read') \== 'READY:' then return .nil
  s = f~charin(1, f~chars)
  f~close
  return s

::routine writeBin public     -- write strings to a binary file; .true,
  use arg path, items         -- or .nil if it cannot be opened
  call SysFileDelete path
  s = .stream~new(path)
  if s~open('write replace') \= 'READY:' then return .nil
  do it over items
    s~charout(it)
  end
  s~close
  return .true

::routine putLines public     -- write lines (UTF-8) with the platform's
  use arg path, lines         -- line ends
  call SysFileDelete path
  s = .stream~new(path)
  s~open('write replace')
  s~arrayOut(lines)
  s~close

::routine mkdirs public       -- make a directory and its parents
  use arg path
  if SysIsFileDirectory(path) then return
  parent = .File~new(path)~parent
  if parent \== .nil, parent \== '', parent \== path then call mkdirs parent
  call SysMkDir path

/* ------------------------------------------------------------ binary data */

::routine sub public          -- substr that never pads (like a Python slice)
  use arg s, start, len = (-1)
  avail = s~length - start + 1
  if avail <= 0 then return ''
  if len < 0 | len > avail then len = avail
  return s~substr(start, len)

::routine hw public           -- big-endian binary field -> number
  use arg s, start, len = 2
  return sub(s, start, len)~c2d

::routine bit public          -- is any bit of mask on in byte value n?
  use arg n, mask
  return n~d2c(1)~bitAnd(mask~d2c(1)) \== '00'x

/* ------------------------------------------------------------ UTF-8 */

::routine utf8 public         -- code point -> UTF-8 string
  use arg c
  if c < 128 then return c~d2c(1)
  if c < 2048 then return (192 + c % 64)~d2c(1) || (128 + c // 64)~d2c(1)
  if c < 65536 then
    return (224 + c % 4096)~d2c(1) || (128 + c % 64 // 64)~d2c(1) || (128 + c // 64)~d2c(1)
  return (240 + c % 262144)~d2c(1) || (128 + c % 4096 // 64)~d2c(1) ||,
         (128 + c % 64 // 64)~d2c(1) || (128 + c // 64)~d2c(1)

::routine utf8Len public      -- characters in a UTF-8 string: bytes that
  use arg s                   -- are not continuation bytes (X'80'-X'BF')
  n = 0
  do i = 1 to s~length
    if s~subchar(i) << '80'x | s~subchar(i) >> 'BF'x then n = n + 1
  end
  return n

::routine lpad public         -- pad on the right, never truncate; the width
  use arg s, w                -- is in characters (s is UTF-8)
  n = w - utf8Len(s)
  if n <= 0 then return s
  return s || ''~left(n)

::routine rpad public         -- pad on the left, never truncate; the width
  use arg s, w                -- is in characters (s is UTF-8)
  n = w - utf8Len(s)
  if n <= 0 then return s
  return ''~left(n) || s

/* ------------------------------------------------------------ text */

::routine sortKeyed public    -- items sorted by the strings keys (same
  use arg items, keys         -- order); stable
  keyed = .array~new
  do i = 1 to items~items
    keyed~append(keys[i] || '00'x || i~right(9, 0))
  end
  keyed~sort
  out = .array~new
  do k over keyed
    out~append(items[k~substr(k~lastPos('00'x) + 1) + 0])
  end
  return out

::routine unescape public     -- the HTML entities nbsp quot amp lt gt apos
  use arg s                   -- and &#nnn; below 128; others stay as they are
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
