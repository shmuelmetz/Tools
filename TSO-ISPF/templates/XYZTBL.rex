/* REXX */
/*********************************************************************/
/* XYZTBL: ISPF table dialog template (TSO/E REXX).                  */
/*                                                                   */
/* Displays table XYZTAB with panel XYZLIST and handles the line     */
/* commands S (edit the row with panel XYZROW),                     */
/* D (delete) and I (insert), and the primary command ADD.           */
/* END saves the table (TBCLOSE); CANCEL leaves it unchanged (TBEND).*/
/*                                                                   */
/* The table is keyed on XYZKEY, with column XYZDESC; it is read     */
/* from ISPTLIB and written to ISPTABL.  To keep it elsewhere, add   */
/* LIBRARY(ddname) to TBOPEN, TBCREATE and TBCLOSE (for example,     */
/* LIBRARY(ISPPROF) for the user's profile library).                 */
/*                                                                   */
/* Table-display notes (z/OS ISPF Services Guide, TBDISPL):          */
/*  - return code 4 means more than one row was selected; each       */
/*    further TBDISPL with no panel name returns the next one, and   */
/*    ZTDSELS counts the selected rows still to be processed;        */
/*  - return code 8 means END or RETURN;                             */
/*  - the display starts at the current row, so the dialog puts the  */
/*    row pointer back at ZTDTOP before each redisplay.              */
/*********************************************************************/
address ispexec
'CONTROL ERRORS RETURN'
tab = 'XYZTAB'

'TBOPEN' tab 'WRITE'
select
   when rc = 0 then nop
   when rc = 8 then do                       /* no such table: create */
      'TBCREATE' tab 'KEYS(XYZKEY) NAMES(XYZDESC) WRITE'
      if rc > 4 then call quit 'TBCREATE', rc
   end
   otherwise call quit 'TBOPEN', rc
end
'TBSORT' tab 'FIELDS(XYZKEY,C,A)'

xyzmsg = ''
ztdtop = 1
cancel = 0
do forever
   xyzsel = ''
   'TBTOP' tab
   if ztdtop > 1 then do
      'TBSKIP' tab 'NUMBER('ztdtop - 1') NOREAD'
      if rc <> 0 then 'TBTOP' tab
   end
   if xyzmsg = '' then 'TBDISPL' tab 'PANEL(XYZLIST)'
   else 'TBDISPL' tab 'PANEL(XYZLIST) MSG('xyzmsg')'
   drc = rc
   xyzmsg = ''
   if drc > 4 then leave                     /* END, RETURN or error */
   savetop = ztdtop
   xyzcmd = translate(strip(zcmd))
   zcmd = ''
   select
      when xyzcmd = '' then nop
      when xyzcmd = 'ADD' then call addrow
      when xyzcmd = 'CANCEL' then cancel = 1
      otherwise xyzmsg = 'XYZ001'
   end
   if cancel then leave
   do while ztdsels > 0                      /* each selected row */
      select
         when xyzsel = 'S' then call editrow
         when xyzsel = 'D' then 'TBDELETE' tab
         when xyzsel = 'I' then call addrow
         otherwise nop
      end
      xyzsel = ''
      if ztdsels <= 1 then leave
      'TBDISPL' tab                          /* next selected row */
   end
   ztdtop = savetop
end

if drc > 8 then call quit 'TBDISPL', drc
if cancel then 'TBEND' tab
else do
   'TBCLOSE' tab
   if rc <> 0 then call quit 'TBCLOSE', rc
end
exit 0

/*-------------------------------------------------------------------*/
/* editrow: change the current row.  TBDISPL has already read it     */
/* into the exposed column variables.  Panel XYZROW shows the key    */
/* as output when XYZMODE is EDIT.  List every column in EXPOSE.     */
/*-------------------------------------------------------------------*/
editrow: procedure expose tab xyzkey xyzdesc
xyzmode = 'EDIT'
'DISPLAY PANEL(XYZROW)'
if rc = 0 then 'TBPUT' tab 'ORDER'
return

/*-------------------------------------------------------------------*/
/* addrow: add a row; a duplicate key redisplays with XYZ002.        */
/*-------------------------------------------------------------------*/
addrow: procedure expose tab xyzkey xyzdesc
xyzmode = 'ADD'
'TBVCLEAR' tab
amsg = ''
do forever
   if amsg = '' then 'DISPLAY PANEL(XYZROW)'
   else 'DISPLAY PANEL(XYZROW) MSG('amsg')'
   if rc <> 0 then leave                     /* END: no row added */
   'TBADD' tab 'ORDER'
   if rc <> 8 then leave
   amsg = 'XYZ002'
end
return

/*-------------------------------------------------------------------*/
/* quit: report a failed service, close the table, and leave.        */
/*-------------------------------------------------------------------*/
quit: procedure expose tab
parse arg xyzsvc, xyzrc
'SETMSG MSG(XYZ003)'
'TBEND' tab
exit 12
