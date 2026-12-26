/* mozlz4.cls -- Mozilla's container around an LZ4 block.

   Firefox writes "mozLz40", a zero byte and the decompressed size, then one
   bare LZ4 block: the session store (sessionstore.jsonlz4, recovery.jsonlz4),
   bookmark backups (.jsonlz4) and some caches. It is not an LZ4 frame, so a
   general LZ4 tool will not read it.

   This is the client; lz4.cls is the mechanism and knows nothing about
   Firefox. Another container (an LZ4 frame, a Chromium store, something of
   one's own) is another file like this one.

     mozlz4Decode(data)             a mozLz40 file -> the bytes
     mozlz4Encode(data, level)      the bytes -> a mozLz40 file
     mozlz4Read(file)               read and decode
     mozlz4Write(file, data, level) encode and write

   level 0 stores, level 1 compresses; see lz4.cls.

   Seymour J. Metz (H: Shmuel). MIT, as the rest of this repository.
   Written by Claude (Opus 5).
*/

::routine mozlz4Decode public
  use strict arg data

  if data~length < 12 then
     raise syntax 98.900 array ('mozlz4: only' data~length 'bytes, too short for a header')
  if data~left(8) \== 'mozLz40' || '00'x then
     raise syntax 98.900 array ('mozlz4: the file starts' c2x(data~left(8))', not mozLz40')
  size = u32le(data, 9)
  return lz4DecodeBlock(data~substr(13), size + 64)

::routine mozlz4Encode public
  use strict arg data, level = 1

  out = .MutableBuffer~new('mozLz40' || '00'x)
  out~append(d2le(data~length, 4))
  /* One block, as Firefox writes: its reader takes the size from the header
     and decodes a single block. */
  out~append(lz4EncodeBlock(data, level))
  return out~string

::routine mozlz4Read public
  use strict arg file

  in = .stream~new(file)
  if in~open('read binary reclength 1') \= 'READY:' then
     raise syntax 98.900 array ('mozlz4: cannot read "'file'"')
  raw = in~charin(1, in~chars)
  in~close
  return mozlz4Decode(raw)

::routine mozlz4Write public
  use strict arg file, data, level = 1

  out = .stream~new(file)
  if out~open('write replace binary reclength 1') \= 'READY:' then
     raise syntax 98.900 array ('mozlz4: cannot write "'file'"')
  out~charout(mozlz4Encode(data, level))
  out~close
  return data~length

::requires 'lz4.cls'
