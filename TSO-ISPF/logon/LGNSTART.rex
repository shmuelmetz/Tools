/* REXX */
/*********************************************************************/
/* LGNSTART: user customization of a TSO/E LOGON (TSO/E REXX).       */
/*                                                                   */
/* Run from the READY prompt, normally from the LOGON procedure      */
/* (PARM='%LGNSTART') or from the installation's own LOGON exec:     */
/*   LGNSTART [config-dsn]                                           */
/* Default config-dsn: prefix.ISPF.LOGON(LGNCFG), where prefix is    */
/* the TSO prefix, or the user ID if there is none.                  */
/*                                                                   */
/* For each LIB statement in the configuration it tests whether the  */
/* data sets exist, and then either concatenates them ahead of the   */
/* data sets already under the named (system) ddname, or, if that    */
/* ddname is not allocated, allocates it.  A data set whose record   */
/* format does not match the ddname's (fixed and variable cannot be  */
/* concatenated; nor can fixed with different LRECLs) goes under the */
/* ddname's user-level alternative instead: SYSUEXEC for SYSEXEC,    */
/* ISPPUSR for ISPPLIB, and so on (USERDD statements change these).  */
/*                                                                   */
/* TSOLIB is valid only from READY, and from REXX only by way of the */
/* data stack, so LGNSTART QUEUEs TSOLIB ACTIVATE and then the ISPF  */
/* start command; TSO/E runs them when the outermost exec ends,      */
/* before the READY prompt.                                          */
/*                                                                   */
/* Allocation uses BPXWDYN (ALLOC, CONCAT, FREE, INFO); record       */
/* formats come from LISTDSI, since BPXWDYN INFO does not return     */
/* them.  See ../README.md for the configuration statements.         */
/*********************************************************************/
parse upper arg cfgdsn .
cfgdsn = strip(cfgdsn, 'B', "'")

if sysvar('SYSISPF') = 'ACTIVE' then do
   say 'LGNSTART: run this from the READY prompt, not under ISPF.'
   exit 8
end

prefix = sysvar('SYSPREF')
if prefix = '' then prefix = userid()
if cfgdsn = '' then cfgdsn = prefix'.ISPF.LOGON(LGNCFG)'

/* Symbols that configuration statements may use */
symn.0 = 0
call defsym 'PREFIX',  prefix
call defsym 'USERID',  userid()
call defsym 'SYSNAME', mvsvar('SYSNAME')
call defsym 'SYSPLEX', mvsvar('SYSPLEX')

/* Defaults, which SET and USERDD statements may change */
stackvar = 'LGNSTK'           /* ISPF profile variable: screen stack */
tsolibdd = 'LGNLOAD'          /* ddname for TSOLIB load libraries    */
startcmd = 'ISPF &STACK'      /* queued after everything else        */
verbose  = 0
fb. = ''
fb.SYSEXEC = 'SYSUEXEC'
fb.SYSPROC = 'SYSUPROC'
fb.ISPPLIB = 'ISPPUSR'
fb.ISPMLIB = 'ISPMUSR'
fb.ISPSLIB = 'ISPSUSR'
fb.ISPTLIB = 'ISPTUSR'
fb.ISPLLIB = 'ISPLUSR'
tsolibs = ''
nq = 0

/*-------------------------------------------------------------------*/
/* Read the configuration.                                           */
/*-------------------------------------------------------------------*/
if readcfg(cfgdsn) <> 0 then exit 8

stmt = ''
do lno = 1 to cfg.0
   line = cfg.lno
   if cfgfixed then line = left(line, 72)       /* sequence numbers */
   line = strip(line)
   if line = '' | left(line, 1) = '*' | left(line, 2) = '/*' then
      iterate
   if word(line, words(line)) = '-' then do          /* continued */
      stmt = stmt delword(line, words(line))
      iterate
   end
   stmt = strip(stmt line)
   call dostmt stmt
   stmt = ''
end
if stmt <> '' then call dostmt stmt

/*-------------------------------------------------------------------*/
/* User-level exec and CLIST libraries: activate them for READY.     */
/* (In ISPF each logical screen needs its own ALTLIB; LGNSCRN does   */
/* that.)                                                            */
/*-------------------------------------------------------------------*/
if ddlist('SYSUEXEC') <> '' then
   address tso 'ALTLIB ACTIVATE USER(EXEC) QUIET'
if ddlist('SYSUPROC') <> '' then
   address tso 'ALTLIB ACTIVATE USER(CLIST) QUIET'

/*-------------------------------------------------------------------*/
/* Queue the READY-mode commands: TSOLIB, QUEUE statements, ISPF.    */
/*-------------------------------------------------------------------*/
if tsolibs <> '' then
   if settsolib(tsolibdd, tsolibs) then
      queue 'TSOLIB ACTIVATE FILE('tsolibdd')'

do ix = 1 to nq
   queue qcmd.ix
end

if translate(startcmd) <> 'NONE' then do
   stack = ''
   profdsn = word(ddlist('ISPPROF'), 1)
   if profdsn <> '' then
      if sysdsn("'"profdsn"(LGNSCRT)'") = 'OK' then stack = stackvar
   queue strip(replace(startcmd, '&STACK', stack))
end
exit 0

/*===================================================================*/
/* Subroutines                                                       */
/*===================================================================*/

/*-------------------------------------------------------------------*/
/* dostmt: carry out one configuration statement.                    */
/*-------------------------------------------------------------------*/
dostmt: procedure expose fb. verbose tsolibs nq qcmd. startcmd,
                        stackvar tsolibdd symn. symv.
parse arg stmtline
stmtline = subst(stmtline)
parse var stmtline keyword rest
keyword = translate(keyword)
select
   when keyword = 'LIB' then do
      parse upper var rest ddn dsns
      call lib ddn, cleanlist(dsns)
   end
   when keyword = 'USERDD' then do
      parse upper var rest ddn altdd .
      if altdd = 'NONE' then altdd = ''
      fb.ddn = altdd
   end
   when keyword = 'TSOLIB' then
      tsolibs = tsolibs cleanlist(translate(rest))
   when keyword = 'TSO' then do
      address tso rest
      if rc <> 0 then call note 'TSO' rest 'ended with return code' rc
   end
   when keyword = 'QUEUE' then do
      nq = nq + 1
      qcmd.nq = rest
   end
   when keyword = 'ISPF' then startcmd = rest
   when keyword = 'SET' then do
      parse upper var rest opt val .
      select
         when opt = 'STACKVAR' then stackvar = val
         when opt = 'TSOLIBDD' then tsolibdd = val
         when opt = 'VERBOSE'  then verbose = (val = 'YES')
         otherwise call note 'unknown SET option:' opt
      end
   end
   otherwise call note 'unknown statement:' stmtline
end
return

/*-------------------------------------------------------------------*/
/* lib: put existing data sets under ddn, or under its user-level    */
/* alternative when the record format does not match.                */
/*-------------------------------------------------------------------*/
lib: procedure expose fb. verbose
parse arg ddn, dsns
cur = ddlist(ddn)
if cur = '?' then do
   call note ddn 'has an entry that is not a data set; not changed.'
   return
end
base = ''
if cur <> '' then do
   base = dsclass(word(cur, 1))
   if base = '' then do
      call note 'cannot get the record format of' word(cur, 1)'; ',
                ddn 'not changed.'
      return
   end
end
match = ''
other = ''
do ix = 1 to words(dsns)
   dsn = word(dsns, ix)
   if wordpos(dsn, cur match other) > 0 then iterate   /* have it */
   state = sysdsn("'"dsn"'")
   if state <> 'OK' then do
      if verbose then call note dsn 'not used for' ddn':' state
      iterate
   end
   cls = dsclass(dsn)
   if cls = '' then do
      call note 'cannot get the record format of' dsn'; not used.'
      iterate
   end
   if base = '' then base = cls        /* the first one decides */
   if cls == base then match = match dsn
   else other = other dsn
end
if match <> '' then do
   if setdd(ddn, match cur) = 0 & verbose then
      call note ddn':' space(match cur)
end
if other <> '' then do
   if fb.ddn = '' then
      call note space(other) 'not used: record format does not',
                'match' ddn', which has no user-level alternative.'
   else call lib fb.ddn, other
end
return

/*-------------------------------------------------------------------*/
/* settsolib: allocate the TSOLIB ddname from load libraries         */
/* (RECFM U).  Returns 1 if TSOLIB ACTIVATE should be queued.        */
/*-------------------------------------------------------------------*/
settsolib: procedure expose verbose
parse arg ddn, dsns
use = ''
do ix = 1 to words(dsns)
   dsn = word(dsns, ix)
   if wordpos(dsn, use) > 0 then iterate
   if sysdsn("'"dsn"'") <> 'OK' then do
      if verbose then
         call note dsn 'not used for TSOLIB:' sysdsn("'"dsn"'")
      iterate
   end
   if dsclass(dsn) <> 'U' then do
      call note dsn 'not used for TSOLIB: record format is not U.'
      iterate
   end
   use = use dsn
end
if use = '' then return 0
cur = ddlist(ddn)
if cur <> '' then do
   /* Already set up, by an earlier run: leave it alone. */
   if cur \== space(use) then
      call note ddn 'is already allocated;',
                'TSOLIB data sets not changed.'
   call outtrap 'tsl.'
   address tso 'TSOLIB DISPLAY'
   call outtrap 'OFF'
   do ix = 1 to tsl.0                       /* already active? */
      if pos(ddn, translate(tsl.ix)) > 0 then return 0
      if pos(word(use, 1), translate(tsl.ix)) > 0 then return 0
   end
   return 1
end
return (setdd(ddn, use) = 0)

/*-------------------------------------------------------------------*/
/* setdd: make ddn the concatenation of dsns, in order.  If ddn was  */
/* allocated and the new allocation fails, the old one is restored.  */
/* Returns 0 if all went well.                                       */
/*-------------------------------------------------------------------*/
setdd: procedure expose verbose
parse arg ddn, dsns
dsns = space(dsns)
old = ddlist(ddn)
if old == dsns then return 0
if old <> '' then
   if bpxwdyn('free fi('ddn') msg(s99m.)') <> 0 then do
      call note 'cannot free' ddn'; not changed.'
      call s99show
      return 8
   end
newrc = alloclist(ddn, dsns)
if newrc <> 0 & old <> '' then do
   call note 'restoring' ddn
   if alloclist(ddn, old) <> 0 then
      call note 'could not restore' ddn':' old
end
return newrc

/*-------------------------------------------------------------------*/
/* alloclist: allocate ddn to the first data set, each further one   */
/* to a system-generated ddname, then concatenate them all under     */
/* ddn (BPXWDYN allocates one data set per request).                 */
/*-------------------------------------------------------------------*/
alloclist: procedure
parse arg ddn, dsns
if bpxwdyn("alloc fi("ddn") da('"word(dsns, 1)"') shr reuse",
           "msg(s99m.)") <> 0 then do
   call note 'cannot allocate' word(dsns, 1) 'to' ddn
   call s99show
   return 8
end
temps = ''
do ix = 2 to words(dsns)
   if bpxwdyn("alloc da('"word(dsns, ix)"') shr rtddn(tdd)",
              "msg(s99m.)") <> 0 then do
      call note 'cannot allocate' word(dsns, ix)
      call s99show
      call freeall ddn temps
      return 8
   end
   temps = temps tdd
end
if temps = '' then return 0
if bpxwdyn('concat ddlist('ddn','translate(space(temps), ',', ' ')')',
           'msg(s99m.)') <> 0 then do
   call note 'cannot concatenate under' ddn
   call s99show
   call freeall ddn temps
   return 8
end
return 0

/*-------------------------------------------------------------------*/
/* freeall: free a list of ddnames, ignoring errors.                 */
/*-------------------------------------------------------------------*/
freeall: procedure
parse arg ddns
do ix = 1 to words(ddns)
   call bpxwdyn 'free fi('word(ddns, ix)') msg(s99m.)'
end
return

/*-------------------------------------------------------------------*/
/* ddlist: the data set names allocated to ddn, in concatenation     */
/* order; '' if ddn is not allocated; '?' if some entry has no data  */
/* set name (a z/OS UNIX file, DUMMY, SYSOUT, a terminal...).        */
/* Walks the allocations with BPXWDYN INFO INRELNO: the second and   */
/* later data sets of a concatenation have no ddname of their own.   */
/*-------------------------------------------------------------------*/
ddlist: procedure
parse upper arg ddn
list = ''
inside = 0
do relno = 1
   if bpxwdyn('info inrelno('relno') inrtddn(xddn) inrtdsn(xdsn)',
              'inrtlst(xlast) msg(s99m.)') <> 0 then leave
   xddn = strip(xddn)
   if xddn <> '' then do
      if inside then leave                  /* past the concatenation */
      inside = (xddn = ddn)
   end
   if inside then do
      if strip(xdsn) = '' then return '?'
      list = list strip(xdsn)
   end
   if xlast = 128 then leave
end
return strip(list)

/*-------------------------------------------------------------------*/
/* dsclass: the concatenation class of a data set: 'F' plus the      */
/* LRECL for fixed (fixed data sets concatenate only with the same   */
/* LRECL), 'V' for variable, 'U' for undefined; '' if LISTDSI fails. */
/*-------------------------------------------------------------------*/
dsclass: procedure
parse arg dsn
if listdsi("'"dsn"'") > 4 then return ''
cls = left(sysrecfm, 1)
if cls = 'F' then cls = 'F'syslrecl
return cls

/*-------------------------------------------------------------------*/
/* readcfg: read the configuration data set into cfg.; sets cfgfixed */
/* (fixed 80-byte records carry sequence numbers in columns 73-80).  */
/*-------------------------------------------------------------------*/
readcfg: procedure expose cfg. cfgfixed
parse arg cfgname
parse var cfgname cfgbase '(' .
if sysdsn("'"cfgname"'") <> 'OK' then do
   call note 'no configuration:' cfgname '('sysdsn("'"cfgname"'")')'
   return 8
end
cfgfixed = (dsclass(cfgbase) = 'F80')
if bpxwdyn("alloc da('"cfgname"') shr rtddn(cfgdd) msg(s99m.)") <> 0,
   then do
   call note 'cannot allocate' cfgname
   call s99show
   return 8
end
address tso 'EXECIO * DISKR' cfgdd '(STEM CFG. FINIS'
readrc = rc
call bpxwdyn 'free fi('cfgdd') msg(s99m.)'
if readrc <> 0 then do
   call note 'cannot read' cfgname '(EXECIO return code' readrc')'
   return 8
end
return 0

/*-------------------------------------------------------------------*/
/* cleanlist: drop quotes and commas from a list of data set names.  */
/*-------------------------------------------------------------------*/
cleanlist: procedure
parse arg list
return space(translate(list, '  ', "',"))

/*-------------------------------------------------------------------*/
/* defsym / subst: configuration symbols.  &NAME. or &NAME is        */
/* replaced by the value; a period right after the name ends the     */
/* name and is dropped, as in CLIST and ISPF (&PREFIX..EXEC).        */
/*-------------------------------------------------------------------*/
defsym: procedure expose symn. symv.
parse arg symname, symval
nsym = symn.0 + 1
symn.nsym = '&'symname
symv.nsym = symval
symn.0 = nsym
return

subst: procedure expose symn. symv.
parse arg text
do ix = 1 to symn.0
   text = replace(text, symn.ix'.', symv.ix)
   text = replace(text, symn.ix, symv.ix)
end
return text

/*-------------------------------------------------------------------*/
/* replace: replace every occurrence of old in text by new.          */
/*-------------------------------------------------------------------*/
replace: procedure
parse arg text, old, new
out = ''
do forever
   at = pos(old, text)
   if at = 0 then leave
   out = out || left(text, at - 1) || new
   text = substr(text, at + length(old))
end
return out || text

/*-------------------------------------------------------------------*/
/* note / s99show: messages.                                         */
/*-------------------------------------------------------------------*/
note: procedure
parse arg msgtext
say 'LGNSTART:' msgtext
return

s99show: procedure expose s99m.
if datatype(s99m.0, 'W') then
   do ix = 1 to s99m.0
      say '   ' s99m.ix
   end
return
