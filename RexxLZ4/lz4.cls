/* lz4.cls -- LZ4 decoding and encoding in ooRexx.

   Public routines
     lz4DecodeBlock(data, maxSize)  an LZ4 block (no header) -> the bytes
     lz4DecodeInto(buffer, data)    the same, appended to a MutableBuffer, so
                                    that a match can reach into earlier output
                                    (the frame format's linked blocks)
     lz4DecodeFrame(data)           an LZ4 frame (magic 04224D18) -> the bytes
     lz4EncodeBlock(data, level)    the bytes -> one LZ4 block
     lz4EncodeFrame(data, size, level)  the bytes -> an LZ4 frame
     xxHash32(data, seed)           the checksum the LZ4 frame format uses

   The data are byte strings, never text: nothing here translates a code
   page. Where strings are EBCDIC the caller converts the result itself.

   Encoding at level 1 compresses: a hash table of four-byte sequences finds
   the most recent match, which is then extended. The search is greedy and
   makes one pass, as the reference implementation's fast mode does, so the
   ratio is close to that one and well short of lz4hc. Level 0 stores the
   data instead, which suits testing and data that will not compress.

   A container -- Firefox's mozLz40, say -- is a CLIENT of this package and
   lives in a file of its own, as mozlz4.cls does. Nothing here knows about
   any application.

   Conditions are raised with RAISE SYNTAX 98.900, the message naming the
   offset or the value at fault. SIGNAL ON rather than CATCH: this runs on
   ooRexx 5.2.

   Seymour J. Metz (H: Shmuel). MIT, as the rest of this repository.
   Written by Claude (Opus 5) from the LZ4 block and frame specifications.
*/

::routine lz4DecodeBlock public
/* Decode one block on its own. */
  use strict arg data, maxSize = 0

  if maxSize = 0 then maxSize = data~length * 8
  out = .MutableBuffer~new('', maxSize + 64)
  call lz4DecodeInto out, data
  return out~string

::routine lz4DecodeInto public
/* Decode one block, appending to a buffer that may already hold output. A
   match may then reach back into what is there, which is what the frame
   format calls linked blocks: the reference lz4 command writes them by
   default, and a block of such a frame does not decode on its own. */
  use strict arg out, data

  numeric digits 12
  size = data~length
  pos = 1

  do while pos <= size
     token = data~subchar(pos)~c2d
     pos = pos + 1

     litLen = token % 16                         /* high nibble */
     if litLen = 15 then do forever
        if pos > size then
           raise syntax 98.900 array ('LZ4 block: a literal length runs past the end at' pos)
        b = data~subchar(pos)~c2d ; pos = pos + 1
        litLen = litLen + b
        if b < 255 then leave
     end

     if litLen > 0 then do
        if pos + litLen - 1 > size then
           raise syntax 98.900 array ('LZ4 block:' litLen 'literal bytes at' pos ,
                                      'run past the end,' size)
        out~append(data~substr(pos, litLen))
        pos = pos + litLen
     end

     if pos > size then leave                    /* last sequence: literals only */
     if pos + 1 > size then
        raise syntax 98.900 array ('LZ4 block: a match offset is cut off at' pos)

     offset = data~subchar(pos)~c2d + data~subchar(pos + 1)~c2d * 256
     pos = pos + 2
     if offset = 0 then
        raise syntax 98.900 array ('LZ4 block: match offset 0 at' (pos - 2))

     matchLen = token // 16                      /* low nibble */
     if matchLen = 15 then do forever
        if pos > size then
           raise syntax 98.900 array ('LZ4 block: a match length runs past the end at' pos)
        b = data~subchar(pos)~c2d ; pos = pos + 1
        matchLen = matchLen + b
        if b < 255 then leave
     end
     matchLen = matchLen + 4                     /* the minimum match */

     start = out~length - offset + 1
     if start < 1 then
        raise syntax 98.900 array ('LZ4 block: match offset' offset 'reaches before the',
                                   'start of the output, at input' pos)
     if offset >= matchLen then out~append(out~substr(start, matchLen))
     else do                                     /* overlapping: repeat the run */
        piece = out~substr(start, offset)
        out~append(copies(piece, matchLen % offset + 1)~left(matchLen))
     end
  end
  return

::routine lz4DecodeFrame public
  use strict arg data

  numeric digits 20
  if data~length < 7 then
     raise syntax 98.900 array ('LZ4 frame: only' data~length 'bytes, too short for a header')
  if data~left(4) \== '04224D18'x then
     raise syntax 98.900 array ('LZ4 frame: the magic number is' c2x(data~left(4))',',
                                'expected 04224D18')

  flg = data~subchar(5)~c2d
  version = flg % 64
  if version \= 1 then
     raise syntax 98.900 array ('LZ4 frame: version' version', only 1 is defined')
  blockCksum   = (flg % 16) // 2
  contentSize  = (flg %  8) // 2
  contentCksum = (flg %  4) // 2
  dictId       =  flg       // 2

  pos = 7
  if contentSize then pos = pos + 8
  if dictId      then pos = pos + 4
  pos = pos + 1                                  /* the header checksum byte */

  out = .MutableBuffer~new('', 65536)
  do forever
     if pos + 3 > data~length then
        raise syntax 98.900 array ('LZ4 frame: a block size runs past the end at' pos)
     bsize = u32le(data, pos) ; pos = pos + 4
     if bsize = 0 then leave                     /* the end mark */
     stored = bsize >= 2147483648                /* the high bit: uncompressed */
     if stored then bsize = bsize - 2147483648
     if pos + bsize - 1 > data~length then
        raise syntax 98.900 array ('LZ4 frame: a block of' bsize 'bytes at' pos ,
                                   'runs past the end,' data~length)
     block = data~substr(pos, bsize)
     pos = pos + bsize
     if blockCksum then pos = pos + 4
     if stored then out~append(block)
            else call lz4DecodeInto out, block
  end

  if contentCksum, pos + 3 <= data~length then do
     want = u32le(data, pos)
     got  = xxHash32(out~string, 0)
     if want \= got then
        raise syntax 98.900 array ('LZ4 frame: the content checksum is' got',',
                                   'the frame says' want)
  end
  return out~string

::routine lz4EncodeFrame public
  use strict arg data, blockSize = 4194304, level = 1

  numeric digits 20
  out = .MutableBuffer~new('', data~length + 1024)
  out~append('04224D18'x)                        /* the magic number */
  flg = 64 + 32 + 4                              /* version 1, independent blocks, content checksum */
  bd  = 112                                      /* a 4 MB maximum block size */
  hdr = flg~d2c(1) || bd~d2c(1)
  out~append(hdr)
  out~append(((xxHash32(hdr, 0) % 256) // 256)~d2c(1))

  pos = 1
  do while pos <= data~length
     n = min(blockSize, data~length - pos + 1)
     raw = data~substr(pos, n)
     packed = lz4EncodeBlock(raw, level)
     if packed~length < n then do                /* it compressed */
        out~append(d2le(packed~length, 4))
        out~append(packed)
     end
     else do                                     /* stored: the high bit */
        out~append(d2le(n + 2147483648, 4))
        out~append(raw)
     end
     pos = pos + n
  end
  out~append('00000000'x)                        /* the end mark */
  out~append(d2le(xxHash32(data, 0), 4))
  return out~string

::routine lz4Native public
/* Is the native encoder available? The library is optional: it is looked
   for once, and its absence is not an error, since the Rexx encoder does
   the same work. .local['LZ4.NATIVE'] holds 1 or 0 after the first call.
   Raises no condition: a failure to load is an answer, not a fault. */
  if .local~hasIndex('LZ4.NATIVE') then return .local['LZ4.NATIVE']
  loaded = 0
  signal on syntax name lz4NativeDone
  if .context~package~loadLibrary('lz4native') then loaded = 1
lz4NativeDone:
  .local['LZ4.NATIVE'] = loaded
  return loaded

::routine lz4EncodeBlock public
/* Compress to one LZ4 block. level 0 stores the data as literals; level 1
   compresses: a hash of four bytes finds the most recent position with the
   same four, the match is extended, and the sequence is emitted.
   The format reserves the end of a block: no match may start in the last 12
   bytes, and the last five bytes are always literals.
   Where the native library of native/lz4native.c has been built and can be
   loaded, level 1 is encoded by it instead, some two orders of magnitude
   faster; the Rexx code below stays the fallback and the definition of the
   output, and the two are checked against each other by lz4nativetest.rex. */
  use strict arg data, level = 1

  numeric digits 12
  len = data~length
  if level = 0 | len < 13 then return lz4StoredSequence(data)

  if lz4Native() then do
     block = LZ4NativeEncodeBlock(data)
     if block \= .nil then return block         /* .nil: no storage, use Rexx */
  end

  out = .MutableBuffer~new('', len + len % 255 + 16)
  tab. = ''                                      /* hash -> the last position */
  anchor = 1
  pos    = 1
  mfLimit    = len - 12                          /* no match starts past here */
  matchLimit = len - 5                           /* no match reaches past here */

  do while pos <= mfLimit
     h = lz4Hash4(data~substr(pos, 4))
     ref = tab.h
     tab.h = pos
     if ref \== '', pos - ref < 65536, data~substr(ref, 4) == data~substr(pos, 4) then do
        n = 4 + lz4MatchRun(data, ref + 4, pos + 4, matchLimit)
        call lz4Sequence out, data~substr(anchor, pos - anchor), pos - ref, n
        pos = pos + n
        anchor = pos
     end
     else pos = pos + 1
  end

  out~append(lz4StoredSequence(data~substr(anchor)))   /* the last literals */
  return out~string

::routine lz4Hash4                               /* four bytes -> 16 bits */
  use strict arg four
  numeric digits 20
  return ((four~c2d * 2654435761) % 65536) // 65536

::routine lz4MatchRun                            /* equal bytes at a and at b */
  use strict arg data, a, b, limit
  n = 0
  chunk = 32
  do forever
     room = limit - (b + n) + 1
     if room <= 0 then leave
     take = min(chunk, room)
     c = compare(data~substr(b + n, take), data~substr(a + n, take))
     if c = 0 then do
        n = n + take
        chunk = min(chunk * 2, 4096)
     end
     else do
        n = n + c - 1
        leave
     end
  end
  return n

::routine lz4Sequence                            /* literals, then a match */
  use strict arg out, lit, offset, matchLen
  litLen = lit~length
  extra  = matchLen - 4
  token  = min(litLen, 15) * 16 + min(extra, 15)
  out~append(token~d2c(1))
  if litLen >= 15 then call lz4Extend out, litLen - 15
  out~append(lit)
  out~append(d2le(offset, 2))
  if extra >= 15 then call lz4Extend out, extra - 15
  return

::routine lz4Extend                              /* a length beyond the nibble */
  use strict arg out, rest
  do while rest >= 255
     out~append('ff'x)
     rest = rest - 255
  end
  out~append(rest~d2c(1))
  return

::routine lz4StoredSequence public               /* literals only, no match */
  use strict arg lit
  n = lit~length
  if n < 15 then return (n * 16)~d2c(1) || lit
  out = .MutableBuffer~new((15 * 16)~d2c(1))
  call lz4Extend out, n - 15
  out~append(lit)
  return out~string

::routine xxHash32 public
  use strict arg data, seed = 0

  numeric digits 20
  p1 = 2654435761 ; p2 = 2246822519 ; p3 = 3266489917
  p4 =  668265263 ; p5 =  374761393
  m  = 4294967296
  len = data~length
  pos = 1

  if len >= 16 then do
     v1 = (seed + p1 + p2) // m ; v2 = (seed + p2) // m
     v3 = seed // m             ; v4 = (seed - p1 + m) // m
     do while pos + 15 <= len
        v1 = xxRound(v1, u32le(data, pos     ))
        v2 = xxRound(v2, u32le(data, pos +  4))
        v3 = xxRound(v3, u32le(data, pos +  8))
        v4 = xxRound(v4, u32le(data, pos + 12))
        pos = pos + 16
     end
     h = (rotl(v1, 1) + rotl(v2, 7) + rotl(v3, 12) + rotl(v4, 18)) // m
  end
  else h = (seed + p5) // m

  h = (h + len) // m
  do while pos + 3 <= len
     h = (rotl((h + u32le(data, pos) * p3) // m, 17) * p4) // m
     pos = pos + 4
  end
  do while pos <= len
     h = (rotl((h + data~subchar(pos)~c2d * p5) // m, 11) * p1) // m
     pos = pos + 1
  end

  h = xor32(h, h % 32768)                        /* h = h xor (h >> 15) */
  h = (h * p2) // m
  h = xor32(h, h % 8192)                         /* h = h xor (h >> 13) */
  h = (h * p3) // m
  h = xor32(h, h % 65536)                        /* h = h xor (h >> 16) */
  return h

::routine xxRound
  use strict arg acc, lane
  numeric digits 20
  return (rotl((acc + lane * 2246822519) // 4294967296, 13) * 2654435761) // 4294967296

::routine rotl                                   /* rotate left, 32 bits */
  use strict arg v, n
  numeric digits 20
  return (v * (2 ** n) + v % (2 ** (32 - n))) // 4294967296

::routine xor32
  use strict arg a, b
  numeric digits 20                              /* d2c needs a whole number here */
  return bitxor(a~d2c(4), b~d2c(4))~c2d

::routine u32le public                           /* four bytes, little-endian */
  use strict arg s, at
  numeric digits 20                              /* a routine has its own setting */
  return s~substr(at, 4)~reverse~c2d

::routine d2le public                            /* a number as little-endian bytes */
  use strict arg n, width
  numeric digits 20
  return n~d2c(width)~reverse
