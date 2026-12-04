/* REXX */
/*********************************************************************/
/* XYZDLG: ISPF dialog template (TSO/E REXX).                        */
/*                                                                   */
/* Shows the usual skeleton of an ISPF dialog:                       */
/*   1. On first entry, make the application's libraries known       */
/*      (LIBDEF for the ISPF libraries, ALTLIB for execs), then      */
/*      re-enter this exec under its own application ID with         */
/*      NEWAPPL ... PASSLIB, so that the libraries go with it.       */
/*   2. A DISPLAY loop: Enter processes, END leaves.                 */
/*   3. On the way out, remove the LIBDEFs and the ALTLIB.           */
/*                                                                   */
/* Usage (TSO command line, ISPF option 6, or a menu):               */
/*   XYZDLG [hlq]                                                    */
/* hlq is the high-level qualifier of the application libraries:     */
/*   hlq.PANELS  hlq.MSGS  hlq.SKELS  hlq.TABLES  hlq.EXEC           */
/* Default: the TSO prefix (or user ID) followed by .XYZ.            */
/* Libraries that do not exist are skipped.                          */
/*                                                                   */
/* Replace XYZ with the application prefix throughout.               */
/*********************************************************************/
parse source . . myname .
parse upper arg hlq .
appl = 'XYZ'                      /* application ID, 1-4 characters */

address ispexec
'CONTROL ERRORS RETURN'
'VGET (ZAPPLID)'
if zapplid <> appl then do
   if hlq = '' then do
      hlq = sysvar('SYSPREF')
      if hlq = '' then hlq = userid()
      hlq = hlq'.'appl
   end
   done = setlibs(hlq)
   'SELECT CMD(%'myname hlq') NEWAPPL('appl') PASSLIB'
   selrc = rc
   call droplibs done
   exit selrc
end

/*-------------------------------------------------------------------*/
/* Main dialog: runs under application ID XYZ.                       */
/*-------------------------------------------------------------------*/
'VGET (XYZDSN XYZMEM) PROFILE'
xyzmsg = ''
do forever
   if xyzmsg = '' then 'DISPLAY PANEL(XYZENTR)'
   else 'DISPLAY PANEL(XYZENTR) MSG('xyzmsg')'
   drc = rc
   xyzmsg = ''
   if drc = 8 then leave                           /* END or RETURN */
   if drc > 8 then do
      call svcfail 'DISPLAY', drc
      leave
   end
   xyzcmd = translate(strip(zcmd))
   zcmd = ''
   select
      when xyzcmd = '' then do
         /* Process the entered data here. */
         xyzupd = date('S') time()
         xyzmsg = 'XYZ000'
      end
      otherwise xyzmsg = 'XYZ001'
   end
end
exit 0

/*-------------------------------------------------------------------*/
/* setlibs: LIBDEF the ISPF libraries and ALTLIB the exec library    */
/* that exist under hlq.  Returns the list of what was defined, for  */
/* droplibs.  STACK keeps any definition already in effect, and      */
/* removing ours restores it.                                        */
/*-------------------------------------------------------------------*/
setlibs: procedure
parse arg hlq
done = ''
pairs = 'ISPPLIB PANELS ISPMLIB MSGS ISPSLIB SKELS ISPTLIB TABLES'
do ix = 1 to words(pairs) by 2
   ddn = word(pairs, ix)
   dsn = hlq'.'word(pairs, ix + 1)
   if sysdsn("'"dsn"'") <> 'OK' then iterate
   address ispexec "LIBDEF" ddn "DATASET ID('"dsn"') STACK"
   if rc = 0 then done = done ddn
end
dsn = hlq'.EXEC'
if sysdsn("'"dsn"'") = 'OK' then do
   address tso "ALTLIB ACTIVATE APPLICATION(EXEC)",
               "DATASET('"dsn"') UNCOND QUIET"
   if rc = 0 then done = done 'EXEC'
end
return done

/*-------------------------------------------------------------------*/
/* droplibs: undo what setlibs did.                                  */
/*-------------------------------------------------------------------*/
droplibs: procedure
parse arg done
do ix = 1 to words(done)
   ddn = word(done, ix)
   if ddn = 'EXEC' then
      address tso 'ALTLIB DEACTIVATE APPLICATION(EXEC) QUIET'
   else address ispexec 'LIBDEF' ddn
end
return

/*-------------------------------------------------------------------*/
/* svcfail: report a failed ISPF service through message XYZ003.     */
/*-------------------------------------------------------------------*/
svcfail: procedure
parse arg xyzsvc, xyzrc
address ispexec 'SETMSG MSG(XYZ003)'
return
