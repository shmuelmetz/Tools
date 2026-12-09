/* fdrread.rex -- rebuild a disk volume from an FDR full-volume dump on an
   AWS tape and extract its data sets.

Written by Claude (Opus 5.5), 2026-12-08, for Seymour J. Metz (Shmuel).
The ooRexx version of fdrread.py; the two write the same files.  This is
the command, and only a wrapper: the package fdrread.cls (the routines
volume and extractVolume) does the work, with xmiread.cls and
toolutil.cls; all three must be in the same directory as this file.
Needs ooRexx 5 (no classic REXX).

Acknowledgement.  This program rests on the work of Gerhard Postpischil
z"l (1943-2019): the FDR dump format is taken from his @FDRREAD, and the
WYLBUR edit format from his WDCOM decompression routine in @SERVICE,
both in CBT Tape File 860 (https://www.cbttape.org/).  In memoriam:
https://edp.org/GerhardPostpischil/

FDR dump (@FDRREAD, 2013 version): block 1 is a 24-byte header (length
word, 'xTHATS ALL FOLKS', CCHH of the VTOC); the rest are track images,
several to a block: halfword block length (0 after the first in a
block), halfword track length + 4, then the track's records as count
(CC HH R KL DL), key, data -- R0 first.

Output: outdir/$FDRMAP.txt lists each data set (organization, RECFM,
LRECL, BLKSIZE, tracks); each data set goes to outdir/dsname/, a PDS as
member.txt files with $DIRLIST.txt, a sequential one as SEQ.txt.
RECFM=U data in WYLBUR edit format is decoded to member.txt, with the
WYLBUR line numbers in member.wylnum; other RECFM=U data (load modules)
is written raw as member.bin.  Not handled: ISPF statistics, VSAM.

usage: rexx fdrread.rex tape.aws outdir
*/
  parse arg tape outdir .
  if outdir == '' then do
    .stderr~lineout('usage: rexx fdrread.rex tape.aws outdir')
    exit 1
  end
  cp = loadCodepage('037')
  if cp == .nil then exit 1
  data = readFile(tape)
  if data == .nil then do
    .stderr~lineout('fdrread: cannot open' tape)
    exit 1
  end
  vol = volume(data, cp, tape)
  if vol == .nil then exit 1
  say 'header:' vol['LABEL'] vol['VTOC']
  say vol['TRK']~items 'tracks rebuilt,' vol['LEFTOVER'] 'track images with leftover bytes'
  if vol['CYLS'] \== .nil then
    say 'F4: volume' vol['CYLS'] 'cylinders,' vol['TRKCYL'] 'tracks per cylinder'
  call extractVolume vol, outdir, cp
  exit 0

::requires 'fdrread.cls'
::requires 'xmiread.cls'
::requires 'toolutil.cls'
