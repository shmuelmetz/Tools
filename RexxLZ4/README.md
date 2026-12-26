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
| `lz4DecodeInto(buffer, data)` | decodes a block onto earlier output, for linked blocks |
| `lz4DecodeFrame(data)` | decodes an LZ4 frame (magic `04224D18`), content checksum verified |
| `lz4EncodeBlock(data, level)` | returns one block: level 1 compresses, level 0 stores |
| `lz4EncodeFrame(data, blockSize, level)` | returns a frame, each block compressed or stored |
| `mozlz4Decode/Encode/Read/Write` | handle Firefox's container, in `mozlz4.cls` |
| `xxHash32(data, seed)` | returns the checksum the frame format uses |

## Speed

Measured on ooRexx 5.2, Windows 11, December 2026; rates are mebibytes a
second of the uncompressed side, best of three runs, each in its own process.

| Operation | Rate |
|-----------|------|
| decoding a block | 30 to 35 MiB/s |
| compressing a block, level 1 | about 0.9 MiB/s |
| `xxHash32` | about 0.8 MiB/s |
| a frame whose content checksum is verified | about 0.4 MiB/s |

Decoding is fast enough for real files: Firefox's `recovery.jsonlz4`,
3,217,658 bytes compressed and 16,854,255 bytes out, decodes in **0.46 to
0.52 s**. LZ4 moves data in runs rather than byte by byte, and
`MutableBuffer~append` with a preallocated buffer keeps the output cheap, so
an interpreted decoder is not the bottleneck anyone expects.

**A frame is checksum-bound, not decode-bound.** The same 2 MB of session
JSON, compressed by the reference `lz4 -1`, decodes in 0.05 s with the
content checksum skipped and in 2.5 s with it verified: hashing costs forty
times what decoding does, because `xxHash32` works four bytes at a time
while a match copies a run. Verifying stays the default here, because a
checksum nobody checks is decoration.

Compression produces **316,431 bytes from 2,000,000 -- 15.8%, a ratio of
6.3 to 1 -- in 1.9 to 2.2 s.** A frame of the same data takes 4 to 5.5 s,
nearly all of the difference being the content checksum. Level 0 stores
instead, for testing and for data that will not compress.

So: decode freely, compress deliberately.

## The optional native encoder

Compression is the one routine where native code pays, and `native/` holds
it: `lz4native.c`, an ooRexx external function package of some 200 lines
that encodes a block in C. It is written from the published block format,
not derived from the reference implementation, so no third-party code
enters this repository.

Same 2,000,000 bytes of JSON, same machine:

| Encoder | Time | Output |
|---------|------|--------|
| ooRexx `lz4EncodeBlock` | 4.07 s | 674,990 bytes |
| `lz4native.dll` | 0.008 s | 675,731 bytes |

About **500 times faster, for 0.1% more output**, and the block it produces
decodes to the input and passes the frame, checksum and `mozLz40` checks in
`lz4test.rex`.

The library is optional. `lz4EncodeBlock` asks `lz4Native()` once whether it
can be loaded; where it cannot, the Rexx encoder does the work, and nothing
a caller does changes. The Rexx code stays the definition of the output,
and `native/lz4nativetest.rex` checks every block the C routine makes
against the Rexx decoder.

Build it, with the library beside the package or anywhere on the library
path:

```
cd native
g++ -O2 -shared -o lz4native.dll -x c++ lz4native.c -x none \
    -I"C:/Program Files/ooRexx/api" "C:/Program Files/ooRexx/api/rexx.lib"
rexx lz4nativetest.rex
```

On Linux the same line builds `lz4native.so` with `-fPIC` and
`-lrexx -lrexxapi`. The ooRexx API is a C++ API -- in C the context is a
pointer to a table of function pointers and every call must pass the
context again -- so it is built with a C++ compiler although it is written
in the common subset.

Decoding is left in Rexx: at 30 to 35 MiB/s it is not what anyone waits
for, and a frame is checksum-bound in any case.

## Against the reference implementation

lz4 v1.12.0 was built here with gcc 16.2 (MSYS2 MinGW-w64) and run on the
same 2,000,000 bytes:

| | bytes out | time | rate |
|---|---|---|---|
| this package, level 1 | 316,431 | 1.9 s | 0.9 MiB/s |
| `lz4 -1`, fast mode | 317,852 | 0.023 s | 82 MiB/s |
| `lz4 -9`, lz4hc | 236,150 | 0.035 s | 55 MiB/s |

The ratio is the news: against the same fast mode this package is 1,421
bytes **smaller**, because it takes the most recent match and extends it
where the C fast mode skips ahead after a failed probe. The cost is a factor
of about 90 in time. `lz4 -9` is a different algorithm, and a quarter
smaller than either.

Native code would therefore buy speed, not ratio, and `lz4EncodeBlock` is
the one routine it would replace. Decoding needs no help: 30 MiB/s in
interpreted ooRexx is enough for the files these containers hold.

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
over; a frame that depends on a preset dictionary is not supported.

**Linked blocks** -- the reference `lz4` command's default, where a match in
one block reaches back into the one before -- are decoded: `lz4DecodeFrame`
decodes every block into one buffer through `lz4DecodeInto`, and a frame
from `lz4 -1 -B4` is embedded in `lz4test.rex` as a check. Until
26 December 2026 the frame decoder called `lz4DecodeBlock` once per block
and failed on any such frame with "match offset ... reaches before the start
of the output": the package had been tested only against its own output and
Firefox's, which use independent blocks or a single one. What this package
writes still uses independent blocks.

`xxHash32` reproduces the published vectors for the empty string, `a` and
`abc`; the longer cases in `lz4test.rex` were checked against an independent
transcription of the specification, no vector for them being published.

## Requires

ooRexx 5.2 or later. `SIGNAL ON` rather than the 5.3 `CATCH` clauses, so it
runs on 5.2. Nothing else is required: the native encoder of `native/` is
optional, and the package runs without it. There is no Classic REXX version: `MutableBuffer` and the
`::routine` packaging are what make it both fast and tidy, and ooRexx does
not exist on CMS or TSO, where such a version would have been the point.

## License

MIT, as the rest of this repository. Seymour J. Metz (H: Shmuel שמואל בן
לייביש ולאה). The code was written by Claude (Opus 5) from the LZ4
specifications.
