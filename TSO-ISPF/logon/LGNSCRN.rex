/* REXX */
/*********************************************************************/
/* LGNSCRN: set up one ISPF logical screen (TSO/E REXX).             */
/*                                                                   */
/*   LGNSCRN name   set up the screen named in table LGNSCRT, then   */
/*                  select its initial option; when that ends, the   */
/*                  screen's libraries are removed again.            */
/*   LGNSCRN *      user-level ALTLIB only, then return: for the     */
/*                  first logical screen, which ISPF itself starts.  */
/*                                                                   */
/* The command stack that LGNTAB builds runs LGNSCRN in each screen: */
/*   ISPF;TSO %LGNSCRN *;START 'CMD(%LGNSCRN name) NEWAPPL(ISR)';... */
/*                                                                   */
/* Why each screen: ALTLIB search orders are kept per application    */
/* and per logical screen under ISPF, and an ALTLIB issued in line   */
/* mode before ISPF starts is not in effect inside ISPF.  LIBDEF is  */
/* likewise per application.                                         */
/*                                                                   */
/* Table LGNSCRT (in ISPPROF), one row per screen:                   */
/*   LSNAME  screen name (key)       LSSEQ   order of starting       */
/*   LSOPT   initial option          LSAPPL  NEWAPPL ID, optional    */
/*   LSDESC  description                                             */
/*   LSEXEC  LSCLIST                 ALTLIB APPLICATION(EXEC|CLIST)  */
/*   LSPLIB  LSMLIB  LSSLIB  LSTLIB  LSLLIB   LIBDEF ISPxLIB         */
/* LSOPT is either an option of the ISPF primary option menu (3.4),  */
/* or a dialog: PANEL(...), CMD(...) or PGM(...), with operands.     */
/*********************************************************************/
parse upper arg scr .
address ispexec
'CONTROL ERRORS RETURN'

/* User-level libraries: SYSUEXEC and SYSUPROC, if allocated */
if bpxwdyn('info fi(SYSUEXEC) msg(s99m.)') = 0 then
   address tso 'ALTLIB ACTIVATE USER(EXEC) QUIET'
if bpxwdyn('info fi(SYSUPROC) msg(s99m.)') = 0 then
   address tso 'ALTLIB ACTIVATE USER(CLIST) QUIET'
if scr = '*' | scr = '' then exit 0

/* The screen's row */
lgtab = 'LGNSCRT'
'TBOPEN' lgtab 'NOWRITE LIBRARY(ISPPROF)'
if rc <> 0 then do
   lgsvc = 'TBOPEN'
   lgrc = rc
   'SETMSG MSG(LGNM006)'
   exit 8
end
lsname = scr
'TBGET' lgtab
getrc = rc
'TBEND' lgtab
if getrc <> 0 then do
   'SETMSG MSG(LGNM007)'
   exit 8
end

/* Application-level libraries */
done = ''
if altlib('EXEC', lsexec) then done = done 'EXEC'
if altlib('CLIST', lsclist) then done = done 'CLIST'
if libdef('ISPPLIB', lsplib) then done = done 'ISPPLIB'
if libdef('ISPMLIB', lsmlib) then done = done 'ISPMLIB'
if libdef('ISPSLIB', lsslib) then done = done 'ISPSLIB'
if libdef('ISPTLIB', lstlib) then done = done 'ISPTLIB'
if libdef('ISPLLIB', lsllib) then done = done 'ISPLLIB'

/* The initial option */
opt = strip(lsopt)
uopt = translate(opt)
select
   when abbrev(uopt, 'PANEL(') | abbrev(uopt, 'CMD('),
      | abbrev(uopt, 'PGM(') then sel = opt
   when opt = '' then sel = 'PANEL(ISR@PRIM)'
   otherwise sel = 'PANEL(ISR@PRIM) OPT('opt')'
end
if strip(lsappl) <> '' then
   sel = sel 'NEWAPPL('strip(lsappl)') PASSLIB'
'SELECT' sel 'SCRNAME('scr')'
selrc = rc

/* Remove the screen's libraries */
do ix = words(done) to 1 by -1
   lib = word(done, ix)
   if lib = 'EXEC' | lib = 'CLIST' then
      address tso 'ALTLIB DEACTIVATE APPLICATION('lib') QUIET'
   else 'LIBDEF' lib
end
exit selrc

/*-------------------------------------------------------------------*/
/* altlib: ALTLIB ACTIVATE APPLICATION(type) for the data sets that  */
/* exist and match the first one's record format.  Only the top      */
/* application-level request is searched, so a list cannot be split  */
/* over two requests of the same type; the others are reported.      */
/* Returns 1 if a request was made.                                  */
/*-------------------------------------------------------------------*/
altlib: procedure
parse arg type, list
use = usable(type, list)
if use = '' then return 0
address tso 'ALTLIB ACTIVATE APPLICATION('type') DATASET('use')',
            'UNCOND QUIET'
return (rc = 0)

/*-------------------------------------------------------------------*/
/* libdef: LIBDEF ddn with the usable data sets; STACK keeps any     */
/* definition already in effect, and LIBDEF ddn restores it.         */
/*-------------------------------------------------------------------*/
libdef: procedure
parse arg ddn, list
use = usable(ddn, list)
if use = '' then return 0
address ispexec 'LIBDEF' ddn 'DATASET ID('use') STACK'
return (rc = 0)

/*-------------------------------------------------------------------*/
/* usable: the data sets of list that exist and have the record      */
/* format of the first such one, quoted for ALTLIB and LIBDEF.       */
/* Fixed and variable libraries cannot share one ddname; LGNTAB      */
/* rejects mixed lists, and LGNM008 reports any found here.          */
/*-------------------------------------------------------------------*/
usable: procedure
parse arg lgfld, list
list = space(translate(list, '  ', "',"))
use = ''
lgrecf1 = ''
do ix = 1 to words(list)
   lgdsn = word(list, ix)
   if sysdsn("'"lgdsn"'") <> 'OK' then iterate
   if listdsi("'"lgdsn"'") > 4 then iterate
   lgrecfm = sysrecfm
   cls = left(sysrecfm, 1)
   if cls = 'F' then cls = 'F'syslrecl
   if lgrecf1 = '' then do
      lgrecf1 = lgrecfm
      cls1 = cls
   end
   if cls \== cls1 then do
      address ispexec 'SETMSG MSG(LGNM008)'
      iterate
   end
   use = use "'"lgdsn"'"
end
return strip(use)
