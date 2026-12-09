/* cbtfile.rex -- build a CBT Tape submission: a PDS of 80-byte records,
archived as an XMIT file, with @FILENNN, $README, $LICENSE and release
zips folded into FB-80 members (see cbtfile.cls).

Written by Claude (Opus 5.5), 2026-12-09, for Seymour J. Metz (Shmuel).
Needs ooRexx 5.0 or later with RexxUtil.

usage: rexx cbtfile.rex out.xmi DSN=name DESC=file LICENSE=file
                        [README=member=file ...] [ZIP=member=file ...]
                        [CP=037] [WORK=dir]
       rexx cbtfile.rex out.txt BOX=file

The second form writes only the @FILENNN text of description source
file, for the CBT Tape's editor.

  DSN=      the data set name recorded in the XMIT file
  DESC=     the description source, made into member @FILENNN
  LICENSE=  the license, as member $LICENSE
  README=   a readme as member (e.g. README=$README=TAPETOOLS.md); repeat
            for more than one
  ZIP=      a zip folded into member (e.g. ZIP=TAPEZIP=TAPETOOLS-1.1.zip);
            repeat for more than one
  CP=       the EBCDIC code page (default 037)
  WORK=     scratch directory for the staged members (default out.xmi's
            name with .members in place of its extension); emptied first

Return code 0, or 1 on an error or if a member was left out.
*/
  args = splitArgs(arg(1))
  opts = .directory~new
  opts['DSN'] = ''; opts['DESC'] = ''; opts['LICENSE'] = ''; opts['CP'] = '037'
  opts['WORK'] = ''; opts['BOX'] = ''
  readmes = .array~new
  zips = .array~new
  rest = .array~new
  do a over args
    parse var a key '=' val
    select
      when a~pos('=') = 0 then rest~append(a)
      when key~upper == 'README' | key~upper == 'ZIP' then do
        parse var val mem '=' file
        if mem == '' | file == '' then do
          .stderr~lineout('cbtfile:' a 'is not' key'=member=file')
          exit 1
        end
        if key~upper == 'README' then readmes~append(.array~of(mem, file))
        else zips~append(.array~of(mem, file))
      end
      when opts~hasIndex(key~upper) then opts[key~upper] = val
      otherwise rest~append(a)
    end
  end
  if rest~items = 1 & opts['BOX'] \== '' then do
    box = fileBox(opts['BOX'])
    if box == .nil then exit 1
    call putLines rest[1], box
    exit 0
  end
  if rest~items \= 1 | opts['DSN'] == '' | opts['DESC'] == '' | opts['LICENSE'] == '' then do
    .stderr~lineout('usage: rexx cbtfile.rex out.xmi DSN=name DESC=file LICENSE=file')
    .stderr~lineout('                        [README=member=file ...] [ZIP=member=file ...]')
    .stderr~lineout('                        [CP=037] [WORK=dir]')
    .stderr~lineout('       rexx cbtfile.rex out.txt BOX=file')
    exit 1
  end
  out = rest[1]
  work = opts['WORK']
  if work == '' then do
    dot = out~lastPos('.')
    if dot > out~lastPos(.File~separator) & dot > out~lastPos('/') then work = out~left(dot - 1)
    else work = out
    work = work'.members'
  end
  rc = build(out, opts['DSN'], opts['DESC'], readmes, opts['LICENSE'], zips, opts['CP'], work)
  if rc == .nil then exit 1
  exit rc

::requires 'cbtfile.cls'
