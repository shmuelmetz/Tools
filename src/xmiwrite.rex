/* xmiwrite.rex -- write a TSO XMIT (NETDATA) file of a partitioned data set.

Written by Claude (Opus 5.5), 2026-12-08, for Seymour J. Metz (Shmuel).
The ooRexx version of xmiwrite.py; the two write the same files.  This
is the command, and only a wrapper: the package xmiwrite.cls (the routine
xmit) does the work, with xmiread.cls and toolutil.cls; all three must be
in the same directory as this file.  Needs ooRexx 5 (no classic REXX).

usage: rexx xmiwrite.rex source out.xmi [DSN=name] [FILE=n] [ADD=dir]
                         [CP=nnn|file] [LRECL=80] [BLKSIZE=3120] [RECFM=FB]
                         [STATS=YES|NO] [FROM=node.user] [TO=node.user]
                         [ID=userid]

  source  either
          - a directory of members, one file each, as xmiread writes
            them: member.txt is a text member (one line per record),
            member.bin a member of raw records (xmiread BIN=YES), for
            members such as object decks that hold bytes a text line
            cannot (CR, LF).  In $DIRLIST.txt, each line that ends
            "alias of MAIN" (as xmiread writes them) makes the name it
            starts with an alias of member MAIN, with MAIN's directory
            user data; its other lines, and any other file, are skipped.
            Each line is encoded with CP= and padded with blanks to
            LRECL; a line too long, or with a character the code page
            lacks, is reported and the member is not written.  Each
            member gets ISPF statistics (version 01.00, today's date,
            its line count, ID= as the user ID), or none with STATS=NO.
            RECFM= F or FB only.
          - an XMIT file of a PDS (as xmiread reads), or an AWS virtual
            tape with FILE=n: the file (for an XMIT file, the one
            IEBCOPY unload in it, or file n of the transmission with
            FILE=n) must be an IEBCOPY unload; its records are wrapped
            unchanged, so the directory, statistics and user data are
            kept as they are.
  ADD=    with an XMIT file or a tape, a directory of members (as above)
          to add to its unload.  The unload is then rebuilt, keeping each
          original member's records and directory user data (ISPF
          statistics, IEBUPDTX SSI and TIMES ...) as they were; the added
          members get statistics as above, or none with STATS=NO.  The
          unload's RECFM must be F, FB, or U in WYLBUR edit format (no load
          modules), with no keys or notes.  Into a WYLBUR unload, each
          member.txt is encoded, numbered from member.wylnum if there is
          one, else 1, 2, 3 ..., in blocks up to the unload's BLKSIZE;
          .bin members are refused there.  The unload's
          aliases are kept, pointing to their members; the directory's
          $DIRLIST.txt can add more, as above.  An added member whose
          name is already in the unload is not written.
  DSN=    the data set name recorded in the file (INMDSNAM); RECEIVE
          offers it as the default name.  Default: for an XMIT file,
          the name it was sent with; else the source's name up to its
          first dot.
  FROM=, TO=  origin and destination node.user (INMR01); default
          NODE.USER for both.  RECEIVE does not check them.

Return code 1 if any member was not written.
*/
  args = splitArgs(arg(1))
  opts = .directory~new
  opts['DSN'] = ''; opts['FILE'] = ''; opts['ADD'] = ''; opts['STATS'] = 'YES'
  opts['CP'] = '037'; opts['LRECL'] = '80'; opts['BLKSIZE'] = '3120'
  opts['RECFM'] = 'FB'; opts['FROM'] = 'NODE.USER'; opts['TO'] = 'NODE.USER'
  opts['ID'] = ''
  pos = splitOptions(args, opts)
  if pos~items \= 2 then do
    .stderr~lineout('usage: rexx xmiwrite.rex source out.xmi [DSN=name] [FILE=n] [ADD=dir]')
    .stderr~lineout('                         [CP=nnn|file] [LRECL=80] [BLKSIZE=3120] [RECFM=FB]')
    .stderr~lineout('                         [STATS=YES|NO] [FROM=node.user] [TO=node.user]')
    .stderr~lineout('                         [ID=userid]')
    exit 1
  end
  cp = loadCodepage(opts['CP'])
  if cp == .nil then exit 1
  res = xmit(pos[1], opts, cp)
  if res == .nil then exit 1
  if writeBin(pos[2], .array~of(res[1])) == .nil then do
    .stderr~lineout('xmiwrite: cannot open' pos[2])
    exit 1
  end
  if res[2] > 0 then exit 1
  exit 0

::requires 'xmiwrite.cls'
::requires 'xmiread.cls'
::requires 'toolutil.cls'
