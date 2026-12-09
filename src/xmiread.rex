/* xmiread.rex -- extract a TSO XMIT (NETDATA) file to a directory.

Written by Claude (Opus 5.5), 2026-12-03, for Shmuel (Seymour J.) Metz.
This is the command, and only a wrapper: the package xmiread.cls (the
routine extract, and the record layouts it reads) does the work.
Parallel version: xmiread.py (Python).  The two must produce identical
output; change both together (see "Keeping the versions parallel" in
tools/README.md).  Needs ooRexx 5.0 or later (.File, .MutableBuffer,
.DateTime, [] on stems and collections); not for OREXX or TSO/E REXX.

usage: rexx xmiread.rex file outdir [CP=nnn|file]
                                    [SEQ=NO|YES|ISPF] [BIN=NO|YES]

  file  a TSO XMIT file, or an AWS virtual tape (the Hercules format; see
        layout 9).  A tape's files go to outdir/file1, file2, ... in tape
        order, and its labels are listed in outdir/$TAPE.txt.  A tape file
        that is an IEBCOPY unload is extracted as a PDS; any other is
        written as SEQ.txt (SEQ.bin with BIN=YES).  A file with no labels
        (an NL tape) is read as RECFM=U, one block per record.

  CP=   EBCDIC code page: a CCSID whose table (cpNNN.txt or cpNNN.ucm)
        is in the xmiread-codepages directory next to this program, or a
        path to a table file.  Default 037.  Supplied: 037 273 277 278 280
        284 285 297 500 871 (IBM's national Latin-1 EBCDIC code pages),
        1140-1149 (the same with the euro), 424 870 875 1025 1026 (Hebrew,
        Latin-2, Greek, Cyrillic, Turkish) and 1047 (z/OS UNIX); all are
        generated from ICU's mapping files by xmiread-codepages/mkcp.rex.
  SEQ=  NO (default): records are written as they are.
        YES: sequence numbers as TSO EDIT defines them -- the last 8
        columns of an F record, the first 8 after the RDW of a V record --
        are taken out of the record and shown on the left of the line,
        followed by a blank: all 8 digits.
        ISPF: the same, as ISPF defines them: the 6-digit line number,
        with the 2-digit change level discarded.
        A member is treated as numbered only if every record has 8 digits
        in that field; otherwise it is written as with SEQ=NO.  V records
        with A or M control are not split.
  BIN=  YES: write every member as NAME.bin (raw records, no RDWs);
        SEQ= does not apply.

Output
  NAME.txt      a text member, UTF-8, one record per line.  Trailing blanks
                are removed from F records and kept in V records.  ASA
                control (RECFM A) stays as the first character; machine
                control (RECFM M) is written as two hex digits and a blank.
  NAME.txt and  a RECFM=U member in WYLBUR edit format: the text, and its
  NAME.wylnum   WYLBUR line numbers (iiii.fff), one a line.
  NAME.bin      any other RECFM=U member, a load module (raw blocks), or
                any member with BIN=YES.
  $DIRLIST.txt  the data set attributes and every directory entry: SPF
                statistics, IEBUPDTX SSI and TIMES data, other user data in
                hex, and aliases with their main member.
  SEQ.txt       the records of a sequential (INMCOPY) data set.
  $TAPE.txt     for a tape: its VOL1 label and each file's HDR1 and HDR2
                labels.
Not handled: spanned records (VS, VBS) inside an XMIT file or a member.
Spanned records on a tape (an IEBCOPY unload is RECFM=VS) are joined.
*/
  args = splitArgs(arg(1))
  opts = .directory~new
  opts['CP'] = '037'
  opts['SEQ'] = 'NO'
  opts['BIN'] = 'NO'
  pos = splitOptions(args, opts)
  opts['SEQ'] = opts['SEQ']~upper
  opts['BIN'] = opts['BIN']~upper
  if pos~items \= 2 | wordpos(opts['SEQ'], 'NO YES ISPF') = 0 |,
     wordpos(opts['BIN'], 'YES NO') = 0 then do
    .stderr~lineout('usage: rexx xmiread.rex file outdir [CP=nnn|file]')
    .stderr~lineout('                                    [SEQ=NO|YES|ISPF] [BIN=NO|YES]')
    exit 1
  end
  cp = loadCodepage(opts['CP'])            -- .nil: no table (message given)
  if cp == .nil then exit 1
  data = readFile(pos[1])
  if data == .nil then do
    .stderr~lineout('xmiread: cannot open' pos[1])
    exit 1
  end
  if extract(data, pos[2], cp, opts['BIN'] == 'YES', opts['SEQ']) > 0 then exit 1
  exit 0

::requires 'xmiread.cls'
::requires 'toolutil.cls'
