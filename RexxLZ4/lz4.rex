/* lz4.rex -- decode or encode an LZ4 file.

   rexx lz4.rex decode <in> [<out>]   a frame, or a Firefox mozLz40 file
   rexx lz4.rex encode <in> [<out>]   a frame of compressed blocks
   rexx lz4.rex moz    <in> [<out>]   a compressed mozLz40 file

   With no <out> the size and the rate are reported and nothing is written.
*/

  parse arg verb inFile outFile
  verb = verb~strip~lower
  if verb = '' | inFile = '' then do
     say 'lz4: rexx lz4.rex decode|encode|moz <in> [<out>]'
     return 8
  end

  raw = readBytes(inFile)
  t = time('E')
  select
     when abbrev('decode', verb, 1) then
        if raw~left(7) == 'mozLz40' then out = mozlz4Decode(raw)
                                    else out = lz4DecodeFrame(raw)
     when abbrev('encode', verb, 1) then out = lz4EncodeFrame(raw)
     when abbrev('moz',    verb, 1) then out = mozlz4Encode(raw)
     otherwise do
        say 'lz4:' verb 'is not decode, encode or moz'
        return 8
     end
  end
  secs = max(time('E'), 0.001)

  say inFile':' raw~length 'bytes ->' out~length 'bytes in' format(secs, , 2)'s' ,
      '('format(out~length / 1048576 / secs, , 2) 'MB/s)'
  if outFile \= '' then do
     call writeBytes outFile, out
     say 'wrote' outFile
  end
  return 0

readBytes:
  parse arg name
  in = .stream~new(name)
  if in~open('read binary reclength 1') \= 'READY:' then
     raise syntax 98.900 array ('lz4: cannot read "'name'"')
  bytes = in~charin(1, in~chars)
  in~close
  return bytes

writeBytes:
  parse arg name, bytes
  out = .stream~new(name)
  if out~open('write replace binary reclength 1') \= 'READY:' then
     raise syntax 98.900 array ('lz4: cannot write "'name'"')
  out~charout(bytes)
  out~close
  return

::requires 'lz4.cls'
::requires 'mozlz4.cls'
