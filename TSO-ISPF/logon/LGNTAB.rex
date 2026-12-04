/* REXX */
/*********************************************************************/
/* LGNTAB: maintain the table of logical screens (TSO/E REXX, ISPF). */
/*                                                                   */
/*   LGNTAB [STACKVAR(name)]                                         */
/*                                                                   */
/* Table LGNSCRT, kept in the user's profile library (ISPPROF), has  */
/* one row per logical screen to start with ISPF: its screen name,   */
/* its initial option, and the libraries to set up for it (see       */
/* LGNSCRN).  Panel LGNTAB0 lists the rows (line commands S, D, I;   */
/* primary commands ADD and CANCEL); panel LGNTAB1 shows one row.    */
/*                                                                   */
/* On END the table is saved, and the initial command stack is       */
/* built from it and stored in the ISR profile as variable LGNSTK    */
/* (or the name given): ISPF;TSO %LGNSCRN *;START ...;SWAP first.    */
/* LGNSTART starts ISPF with that variable (ISPF LGNSTK), so the     */
/* screens are created at the next start of ISPF.  The STACKVAR name */
/* must match LGNSTART's SET STACKVAR.                               */
/*********************************************************************/
parse source . . myname .
parse upper arg parms
stackvar = 'LGNSTK'
parse var parms 'STACKVAR(' sv ')'
if sv <> '' then stackvar = strip(sv)

address ispexec
'CONTROL ERRORS RETURN'

/* The stack variable must go in the profile that the ISPF command  */
/* uses, ISRPROF, so run under application ID ISR.                  */
'VGET (ZAPPLID)'
if zapplid <> 'ISR' then do
   'SELECT CMD(%'myname parms') NEWAPPL(ISR) PASSLIB'
   exit rc
end

lgtab = 'LGNSCRT'
cols = 'LSSEQ LSOPT LSAPPL LSDESC LSEXEC LSCLIST',
       'LSPLIB LSMLIB LSSLIB LSTLIB LSLLIB'
lgflen = 690                     /* scrollable fields: 15 data sets */

'TBOPEN' lgtab 'WRITE LIBRARY(ISPPROF)'
select
   when rc = 0 then nop
   when rc = 8 then do
      'TBCREATE' lgtab 'KEYS(LSNAME) NAMES('cols')',
                 'WRITE LIBRARY(ISPPROF)'
      if rc > 4 then call quit 'TBCREATE', rc
   end
   otherwise call quit 'TBOPEN', rc
end
'TBSORT' lgtab 'FIELDS(LSSEQ,N,A,LSNAME,C,A)'

lgmsg = ''
ztdtop = 1
cancel = 0
do forever
   lssel = ''
   'TBTOP' lgtab
   if ztdtop > 1 then do
      'TBSKIP' lgtab 'NUMBER('ztdtop - 1') NOREAD'
      if rc <> 0 then 'TBTOP' lgtab
   end
   if lgmsg = '' then 'TBDISPL' lgtab 'PANEL(LGNTAB0)'
   else 'TBDISPL' lgtab 'PANEL(LGNTAB0) MSG('lgmsg')'
   drc = rc
   lgmsg = ''
   if drc > 4 then leave
   savetop = ztdtop
   lgcmd = translate(strip(zcmd))
   zcmd = ''
   select
      when lgcmd = '' then nop
      when lgcmd = 'ADD' then lgmsg = addrow()
      when lgcmd = 'CANCEL' | lgcmd = 'CAN' then cancel = 1
      otherwise lgmsg = 'LGNM001'
   end
   if cancel then leave
   do while ztdsels > 0
      select
         when lssel = 'S' then lgmsg = editrow()
         when lssel = 'D' then 'TBDELETE' lgtab
         when lssel = 'I' then lgmsg = addrow()
         otherwise nop
      end
      lssel = ''
      if ztdsels <= 1 then leave
      'TBDISPL' lgtab
   end
   ztdtop = savetop
end

if drc > 8 then call quit 'TBDISPL', drc
if cancel then do
   'TBEND' lgtab
   exit 0
end
call buildstack
'TBCLOSE' lgtab 'LIBRARY(ISPPROF)'
if rc <> 0 then call quit 'TBCLOSE', rc
'SETMSG MSG(LGNM000)'
exit 0

/*-------------------------------------------------------------------*/
/* editrow: change the current row; returns a message ID or ''.      */
/*-------------------------------------------------------------------*/
editrow: procedure expose lgtab lgflen lsname lsseq lsopt lsappl,
         lsdesc lsexec lsclist lsplib lsmlib lsslib lstlib lsllib
lgmode = 'EDIT'
emsg = ''
do forever
   if emsg = '' then 'DISPLAY PANEL(LGNTAB1)'
   else 'DISPLAY PANEL(LGNTAB1) MSG('emsg')'
   if rc <> 0 then return ''                  /* END: not changed */
   emsg = checkrow()
   if emsg = '' | emsg = 'LGNM004' then leave
end
'TBPUT' lgtab 'ORDER'
return emsg

/*-------------------------------------------------------------------*/
/* addrow: add a row; returns a message ID or ''.                    */
/*-------------------------------------------------------------------*/
addrow: procedure expose lgtab lgflen lsname lsseq lsopt lsappl,
        lsdesc lsexec lsclist lsplib lsmlib lsslib lstlib lsllib
lgmode = 'ADD'
'TBVCLEAR' lgtab
lsseq = nextseq()
amsg = ''
do forever
   if amsg = '' then 'DISPLAY PANEL(LGNTAB1)'
   else 'DISPLAY PANEL(LGNTAB1) MSG('amsg')'
   if rc <> 0 then return ''                  /* END: no row added */
   amsg = checkrow()
   if amsg <> '' & amsg <> 'LGNM004' then iterate
   'TBADD' lgtab 'ORDER'
   if rc = 0 then return amsg
   amsg = 'LGNM002'                           /* duplicate name */
end

/*-------------------------------------------------------------------*/
/* checkrow: validate the row on the panel.  Returns '' if all is    */
/* well, LGNM004 (warning: a data set does not exist; the row is     */
/* still saved, since it may exist later or on another system), or   */
/* an error message ID (the row is not saved).                       */
/*-------------------------------------------------------------------*/
checkrow: procedure expose lgdsn lgfld lgrecfm lgrecf1 lsname lsexec,
          lsclist lsplib lsmlib lsslib lstlib lsllib
if length(lsname) < 2 | wordpos(lsname, 'NEXT PREV LIST') > 0 then
   return 'LGNM003'
warn = ''
fields = 'LSEXEC LSCLIST LSPLIB LSMLIB LSSLIB LSTLIB LSLLIB'
do fx = 1 to words(fields)
   lgfld = word(fields, fx)
   list = space(translate(value(lgfld), '  ', "',"))
   lgrecf1 = ''
   do ix = 1 to words(list)
      lgdsn = word(list, ix)
      if sysdsn("'"lgdsn"'") <> 'OK' then do
         warn = 'LGNM004'
         iterate
      end
      if listdsi("'"lgdsn"'") > 4 then iterate
      lgrecfm = sysrecfm
      cls = left(sysrecfm, 1)
      if cls = 'F' then cls = 'F'syslrecl
      if lgrecf1 = '' then do
         lgrecf1 = lgrecfm
         cls1 = cls
      end
      else if cls \== cls1 then return 'LGNM005'
   end
end
return warn

/*-------------------------------------------------------------------*/
/* nextseq: 10 more than the highest sequence number in the table.   */
/* The table is sorted on LSSEQ, so the last row has the highest.    */
/* TBBOTTOM reads that row into this procedure's own variables.      */
/*-------------------------------------------------------------------*/
nextseq: procedure expose lgtab
'TBBOTTOM' lgtab
if rc <> 0 then return 10
if \datatype(lsseq, 'W') then return 10
return lsseq + 10

/*-------------------------------------------------------------------*/
/* buildstack: build the initial command stack from the table, in    */
/* sequence order, and store it in the profile.                      */
/*-------------------------------------------------------------------*/
buildstack: procedure expose lgtab stackvar
'VGET (ZDEL)'
if rc <> 0 | zdel = '' then zdel = ';'
stk = 'ISPF'zdel'TSO %LGNSCRN *'
first = ''
'TBTOP' lgtab
do forever
   'TBSKIP' lgtab
   if rc <> 0 then leave
   stk = stk || zdel || "START 'CMD(%LGNSCRN" lsname") NEWAPPL(ISR)'"
   if first = '' then first = lsname
end
if first <> '' then stk = stk || zdel || 'SWAP' first
call value stackvar, stk
'VPUT ('stackvar') PROFILE'
return

/*-------------------------------------------------------------------*/
/* quit: report a failed table service and leave.                    */
/*-------------------------------------------------------------------*/
quit: procedure expose lgtab
parse arg lgsvc, lgrc
'SETMSG MSG(LGNM006)'
'TBEND' lgtab
exit 12
