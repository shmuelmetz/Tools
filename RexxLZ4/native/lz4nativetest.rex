/* lz4nativetest.rex -- check the native encoder against the Rexx decoder.
 *
 * Run from the native directory, with lz4native.dll (or .so) beside it:
 *     rexx lz4nativetest.rex
 *
 * Every block the native routine produces is decoded by lz4DecodeBlock
 * from the pure ooRexx package: if the two disagree, the native encoder
 * is wrong, since the decoder is the one tested against the reference
 * implementation's own frames.
 *
 * Author: Claude (Opus 5), 2026-12-26, for Seymour J. Metz (Shmuel).
 */

  call checkRound 'empty', ''
  call checkRound 'one byte', 'a'
  call checkRound 'short', 'abcdefghij'
  call checkRound 'all literal', 'The quick brown fox jumps over the lazy dog.'
  call checkRound 'repeated', copies('The quick brown fox. ', 500)
  call checkRound 'overlapping', 'ab'copies('c', 300)'ab'
  call checkRound 'binary', xrange('00'x, 'ff'x)copies(xrange('00'x, 'ff'x), 40)

  /* a size that crosses the length-extension forms both ways */
  call checkRound 'long literals', makeRandom(70000)
  call checkRound 'long matches', copies('x', 70000)

  say 'all native checks passed'
exit 0

/* checkRound -- compress with the native routine, decode with the Rexx
 * decoder, and compare. Reports the ratio of each case. */
checkRound:
  use strict arg label, data
  block = LZ4NativeEncodeBlock(data)
  if block = .nil then do
     say 'FAILED' label '-- the native routine could not allocate'
     exit 1
  end
  back = lz4DecodeBlock(block, max(data~length, 1))
  if back \== data then do
     say 'FAILED' label '-- decoded' back~length 'bytes, expected' data~length
     exit 1
  end
  if data~length = 0 then ratio = '--'
                     else ratio = format(data~length / max(block~length, 1), , 2)
  say 'ok' label~left(16) data~length~right(7) 'bytes ->' block~length~right(7) ,
      '  ratio' ratio
return

/* makeRandom -- bytes that do not compress well, to exercise the
 * literal-length extension. */
makeRandom:
  use strict arg size
  numeric digits 20
  out = .MutableBuffer~new('', size)
  seed = 12345
  do size
     seed = (seed * 1103515245 + 12345) // 2147483648
     out~append(d2c((seed % 65536) // 256))
  end
return out~string

::requires 'lz4native' LIBRARY
::requires '../lz4.cls'
