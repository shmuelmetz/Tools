/* lz4test.rex -- check lz4.cls: xxHash32 vectors, round trips, a real file.

   Usage: rexx lz4test.rex [<a .jsonlz4 or .lz4 file to decode as well>]
*/

  parse arg extra
  fails = 0

  /* xxHash32. The first three are the published vectors; the last two were
     produced by an independent transcription of the specification that
     reproduces those three, since no vector for them is published. */
  fails = fails + check('xxHash32 of ""',        xxHash32(''), 46947589)
  fails = fails + check('xxHash32 of "a"',       xxHash32('a'), 1426945110)
  fails = fails + check('xxHash32 of "abc"',     xxHash32('abc'), 852579327)
  fails = fails + check('xxHash32 of 24 bytes',  xxHash32('abcdefghijklmnopqrstuvwx'), 322961314)
  fails = fails + check('xxHash32 seeded',       xxHash32('abc', 2654435761), 2712565513)

  /* Round trips through the frame and the Mozilla container. */
  samples = .array~of('', 'a', copies('x', 14), copies('x', 15), copies('x', 300), -
                      copies('abcdefghij', 5000), xrange('00'x, 'ff'x))
  do s over samples
     back = lz4DecodeFrame(lz4EncodeFrame(s))
     fails = fails + check('frame round trip,' s~length 'bytes', back == s, .true)
     back = mozlz4Decode(mozlz4Encode(s))
     fails = fails + check('mozlz4 round trip,' s~length 'bytes', back == s, .true)
     back = lz4DecodeBlock(lz4EncodeBlock(s), max(s~length, 64))
     fails = fails + check('compressed block,' s~length 'bytes', back == s, .true)
  end

  /* More than one block in a frame: 5 MB against a 1 MB block size. */
  big = copies(xrange('00'x, 'ff'x), 20480)
  fails = fails + check('frame of 5 blocks,' big~length 'bytes', -
                        lz4DecodeFrame(lz4EncodeFrame(big, 1048576)) == big, .true)

  /* A compressed block with an overlapping match: token 3A is three literals
     and a match length of 10 + 4, at offset 3, so "abc" grows by 14 bytes. */
  block = '3a'x || 'abc' || '0300'x
  fails = fails + check('overlapping match', lz4DecodeBlock(block), 'abc' || copies('abc', 5)~left(14))

  if extra \= '' then do
     in = .stream~new(extra)
     if in~open('read binary reclength 1') \= 'READY:' then do
        say 'cannot open' extra
        fails = fails + 1
     end
     else do
        raw = in~charin(1, in~chars) ; in~close
        t = time('E')
        if raw~left(7) == 'mozLz40' then out = mozlz4Decode(raw)
                                    else out = lz4DecodeFrame(raw)
        secs = time('E')
        say 'decoded' extra':' raw~length 'bytes ->' out~length 'bytes in' ,
            format(secs, , 2) 's ('format(out~length / 1048576 / max(secs, 0.01), , 2) 'MB/s)'
        say '  starts:' out~left(60)
     end
  end

  if fails = 0 then say 'all checks passed'
               else say fails 'CHECK(S) FAILED'
  return fails

check:
  parse arg what, got, want
  if got == want then return 0
  say 'FAILED' what': got' got', wanted' want
  return 1

::requires 'lz4.cls'
::requires 'mozlz4.cls'
