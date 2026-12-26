/* lz4native.c -- LZ4 block compression as an ooRexx external function.
 *
 * The pure ooRexx encoder in lz4.cls compresses at about 0.9 MiB/s, which
 * is the one place in the package where native code is worth the trouble;
 * decoding, at 30 to 35 MiB/s, is not. This file implements the same
 * algorithm in C: a single-pass greedy matcher over a hash table of
 * four-byte sequences, emitting the LZ4 block format.
 *
 * The code is written from the published LZ4 block format, not derived
 * from the reference implementation: no vendor source is used here, and
 * the package carries no third-party code.
 *
 * Routine (see lz4.cls for the ooRexx side):
 *
 *   LZ4NativeEncodeBlock(data)   -> the compressed block, a string of bytes
 *
 * The data are bytes, never text: nothing here translates a code page.
 *
 * Exceptions. The routine raises no condition of its own. It returns the
 * ooRexx string .nil when it cannot allocate its working storage, so that
 * the caller can fall back to the Rexx encoder; every other failure is a
 * Rexx error raised by the interpreter itself (a wrong argument count or
 * type, 93.xxx, naming this routine).
 *
 * The ooRexx API is a C++ API: in C the context is a pointer to a table
 * of function pointers, and every call must pass the context again (the
 * ooRexx bug report #2242 is about exactly that), so this file is built
 * with a C++ compiler although it is written in the common subset.
 *
 * Build (Windows, MinGW-w64):
 *   g++ -O2 -shared -o lz4native.dll -x c++ lz4native.c -x none \
 *       -I"C:/Program Files/ooRexx/api" "C:/Program Files/ooRexx/api/rexx.lib"
 * Build (Linux):
 *   g++ -O2 -fPIC -shared -o lz4native.so -x c++ lz4native.c -x none \
 *       -I/usr/include -lrexx -lrexxapi
 *
 * Author: Claude (Opus 5), 2026-12-26, for Seymour J. Metz (Shmuel).
 */

#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "oorexxapi.h"

#define HASH_BITS      16
#define HASH_SIZE      (1 << HASH_BITS)
#define MIN_MATCH      4
#define LAST_LITERALS  5          /* the last five bytes are always literals */
#define MF_LIMIT       12         /* no match may start in the last twelve   */
#define MAX_OFFSET     65535

/* hash4 -- index into the table for the four bytes at p. */
static uint32_t hash4(const uint8_t *p)
{
    uint32_t v;
    memcpy(&v, p, 4);
    return (v * 2654435761U) >> (32 - HASH_BITS);
}

/* putLength -- write a length in the extension form: 255 for each full
 * byte, then the remainder. Returns the new output position. */
static uint8_t *putLength(uint8_t *out, size_t len)
{
    while (len >= 255) {
        *out++ = 255;
        len -= 255;
    }
    *out++ = (uint8_t) len;
    return out;
}

/* encodeBlock -- compress src into dst, which must hold at least
 * srcLen + srcLen/255 + 16 bytes. Returns the compressed length. */
static size_t encodeBlock(const uint8_t *src, size_t srcLen, uint8_t *dst)
{
    int32_t *table;
    const uint8_t *anchor = src;
    const uint8_t *ip = src;
    const uint8_t *limit;
    uint8_t *op = dst;
    size_t i;

    if (srcLen < MF_LIMIT + 1) {          /* too short to hold a match */
        size_t litLen = srcLen;
        if (litLen < 15) {
            *op++ = (uint8_t) (litLen << 4);
        } else {
            *op++ = (uint8_t) (15 << 4);
            op = putLength(op, litLen - 15);
        }
        memcpy(op, src, srcLen);
        return (size_t) (op - dst) + srcLen;
    }

    table = (int32_t *) malloc(HASH_SIZE * sizeof(int32_t));
    if (table == NULL) return 0;          /* caller falls back to Rexx */
    for (i = 0; i < HASH_SIZE; i++) table[i] = -1;

    limit = src + srcLen - MF_LIMIT;

    while (ip < limit) {
        uint32_t h = hash4(ip);
        int32_t candidate = table[h];
        const uint8_t *match;
        size_t offset, matchLen, litLen;

        table[h] = (int32_t) (ip - src);

        if (candidate < 0) { ip++; continue; }
        match = src + candidate;
        offset = (size_t) (ip - match);
        if (offset == 0 || offset > MAX_OFFSET) { ip++; continue; }
        if (memcmp(match, ip, MIN_MATCH) != 0) { ip++; continue; }

        /* The match may overlap itself: compare byte by byte, and stop
         * five bytes from the end, which are always literals. */
        matchLen = MIN_MATCH;
        while (ip + matchLen < src + srcLen - LAST_LITERALS
               && match[matchLen] == ip[matchLen]) {
            matchLen++;
        }

        litLen = (size_t) (ip - anchor);
        if (litLen < 15) {
            *op = (uint8_t) (litLen << 4);
        } else {
            *op = (uint8_t) (15 << 4);
        }
        if (matchLen - MIN_MATCH < 15) {
            *op++ |= (uint8_t) (matchLen - MIN_MATCH);
            if (litLen >= 15) op = putLength(op, litLen - 15);
        } else {
            *op++ |= 15;
            if (litLen >= 15) op = putLength(op, litLen - 15);
        }
        memcpy(op, anchor, litLen);
        op += litLen;
        *op++ = (uint8_t) (offset & 0xFF);
        *op++ = (uint8_t) ((offset >> 8) & 0xFF);
        if (matchLen - MIN_MATCH >= 15) op = putLength(op, matchLen - MIN_MATCH - 15);

        ip += matchLen;
        anchor = ip;
    }

    /* the tail: everything left is literal */
    {
        size_t litLen = (size_t) (src + srcLen - anchor);
        if (litLen < 15) {
            *op++ = (uint8_t) (litLen << 4);
        } else {
            *op++ = (uint8_t) (15 << 4);
            op = putLength(op, litLen - 15);
        }
        memcpy(op, anchor, litLen);
        op += litLen;
    }

    free(table);
    return (size_t) (op - dst);
}

/* LZ4NativeEncodeBlock(data) -- one LZ4 block, compressed. */
RexxRoutine1(RexxObjectPtr, LZ4NativeEncodeBlock, RexxStringObject, data)
{
    const uint8_t *src = (const uint8_t *) context->StringData(data);
    size_t srcLen = context->StringLength(data);
    size_t bound = srcLen + srcLen / 255 + 16;
    uint8_t *dst;
    size_t outLen;
    RexxObjectPtr result;

    if (srcLen == 0) return (RexxObjectPtr) context->NewString("", 0);

    dst = (uint8_t *) malloc(bound);
    if (dst == NULL) return context->Nil();

    outLen = encodeBlock(src, srcLen, dst);
    if (outLen == 0) {                     /* no table: let Rexx do it */
        free(dst);
        return context->Nil();
    }
    result = (RexxObjectPtr) context->NewString((CSTRING) dst, outLen);
    free(dst);
    return result;
}

RexxRoutineEntry lz4native_routines[] =
{
    REXX_TYPED_ROUTINE(LZ4NativeEncodeBlock, LZ4NativeEncodeBlock),
    REXX_LAST_ROUTINE()
};

RexxPackageEntry lz4native_package_entry =
{
    STANDARD_PACKAGE_HEADER
    REXX_CURRENT_INTERPRETER_VERSION,   /* minimum interpreter version */
    "lz4native",
    "1.0.0",
    NULL,                                  /* no package load   */
    NULL,                                  /* no package unload */
    lz4native_routines,
    NULL                                   /* no methods        */
};

OOREXX_GET_PACKAGE(lz4native);
