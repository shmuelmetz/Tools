/* REXX */
/*********************************************************************/
/* XYZMAC: ISPF edit macro template (TSO/E REXX).                    */
/*                                                                   */
/* Usage, from the EDIT command line:                                */
/*   XYZMAC [parms]                                                  */
/* To work on part of the data, mark it with the line command Q      */
/* (one line), Qn (n lines) or a QQ ... QQ block before pressing     */
/* Enter; with no Q marks the macro works on every line.             */
/*                                                                   */
/* Replace the body of the loop with the real change.                */
/*********************************************************************/
address isredit
'MACRO (PARMS) NOPROCESS'
if rc <> 0 then do
   say 'XYZMAC is an ISPF edit macro;',
       'run it from the EDIT command line.'
   exit 20
end

/* PROCESS RANGE defines Q as this macro's range line command.      */
/* Return code 4 means no range was marked: .ZFRANGE and .ZLRANGE   */
/* then default to the first and last lines.                        */
'PROCESS RANGE Q'
if rc > 4 then call fail 'Line commands not valid for this macro.'
'(LAST) = LINENUM .ZLAST'
if last = 0 then call fail 'No data to process.'
'(FIRST) = LINENUM .ZFRANGE'
'(LAST) = LINENUM .ZLRANGE'

changed = 0
do lnum = first to last
   '(LINE) = LINE' lnum
   newline = line                           /* the change goes here */
   if newline <> line then do
      'LINE' lnum '= (NEWLINE)'
      changed = changed + 1
   end
end

zedsmsg = changed 'lines changed'
zedlmsg = 'XYZMAC changed' changed 'of' last - first + 1,
          'lines in the range.'
address ispexec 'SETMSG MSG(ISRZ001)'
exit 0

/*-------------------------------------------------------------------*/
/* fail: show a message through ISRZ001 and end the macro.           */
/*-------------------------------------------------------------------*/
fail: procedure
parse arg zedlmsg
zedsmsg = 'XYZMAC failed'
address ispexec 'SETMSG MSG(ISRZ001)'
exit 12
