# RexxLZ4

LZ4 in ooRexx: the block and frame formats, both decoded and compressed,
with Firefox's `mozLz40` container as a separate client. No native code, no Java,
no external library.

| File | What it is |
|------|------------|
| `lz4.cls` | the mechanism: the LZ4 block and frame formats, and xxHash32 |
| `mozlz4.cls` | a client: Firefox's `mozLz40` container |
| `lz4.rex` | the command: argument parsing, file reading and writing, reporting |
| `lz4test.rex` | the checks, including a real file if one is named |

`lz4.cls` knows nothing about any application. A container that wraps an LZ4
block -- Firefox's, or one of your own -- is a client of it and belongs in a
file like `mozlz4.cls`.

## Routines

| Routine | What it takes or returns |
|---------|--------------------------|
| `lz4DecodeBlock(data, maxSize)` | decodes an LZ4 block with no header |
| `lz4DecodeFrame(data)` | decodes an LZ4 frame (magic `04224D18`), content checksum verified |
| `lz4EncodeBlock(data, level)` | returns one block: level 1 compresses, level 0 stores |
| `lz4EncodeFrame(data, blockSize, level)` | returns a frame, each block compressed or stored |
| `mozlz4Decode/Encode/Read/Write` | handle Firefox's container, in `mozlz4.cls` |
| `xxHash32(data, seed)` | returns the checksum the frame format uses |

## Speed

Decoding is fast enough for real files: Firefox's `recovery.jsonlz4`,
3,216,039 bytes compressed and 16,855,646 bytes out, decodes in **0.54 s,
about 30 MiB/s of output**, on ooRexx 5.2 (Windows 11, December 2026). LZ4 moves data
in runs rather than byte by byte, and `MutableBuffer~append` with a
preallocated buffer keeps the output cheap, so an interpreted decoder is
not the bottleneck anyone expects.

Compression is real, and it is much slower than decoding. It uses a hash
table of four-byte sequences and greedy matching in a single pass, as the
reference implementation's fast mode does. On 2 MB of the same session JSON it
produces **316,594 bytes from 2,000,000 -- 15.8%, a ratio of 6.3 to 1 -- in
5.2 s, about 0.37 MiB/s of input.** Both rates are mebibytes a second, of the
uncompressed side in each direction. Level 0 stores instead, for testing and
for data that will not compress.

So: decode freely, compress deliberately. Compression is where native code
would earn its keep, and `lz4EncodeBlock` is the one routine it would
replace. Note also that decoding is slower on a block this compressor wrote
than on one the C implementation wrote, because greedy matching emits more
and shorter sequences, and decoding costs time per sequence rather than per
byte.

## Bytes, not text

Everything here takes and returns byte strings. Nothing translates a code
page. On a system whose strings are EBCDIC the decoded bytes of a UTF-8
document are still UTF-8, and converting them is the caller's business.

## Use

```rexx
  json = mozlz4Read('recovery.jsonlz4')         /* Firefox's container */
  raw  = mozlz4Encode(json)                     /* and back again */
::requires 'mozlz4.cls'                         /* which requires lz4.cls */
```

From the command line:

```
  rexx lz4.rex decode recovery.jsonlz4 session.json
  rexx lz4.rex encode session.json session.lz4
  rexx lz4test.rex [<a file to decode as well>]
```

## Conformance

The block and frame decoders follow the LZ4 block and frame specifications,
including the frame's content checksum, which is verified rather than
skipped. Dictionary identifiers and block checksums are parsed and stepped
over; linked blocks decode because each block is appended to the same
output, but a frame that depends on a preset dictionary is not supported.

`xxHash32` reproduces the published vectors for the empty string, `a` and
`abc`; the longer cases in `lz4test.rex` were checked against an independent
transcription of the specification, no vector for them being published.

## Requires

ooRexx 5.2 or later. `SIGNAL ON` rather than the 5.3 `CATCH` clauses, so it
runs on 5.2. There is no Classic REXX version: `MutableBuffer` and the
`::routine` packaging are what make it both fast and tidy, and ooRexx does
not exist on CMS or TSO, where such a version would have been the point.

## License

MIT, as the rest of this repository. Seymour J. Metz (H: Shmuel שמואל בן
לייביש ולאה). The code was written by Claude (Opus 5) from the LZ4
specifications.
