/* REXX */
/* CAMEL -- change identifiers to camelCase (my_var_name -> myVarName):
   edit macro for ISPF EDIT, front end to IDFMT. Written by Claude
   (Opus 5.5), 6 Dec 2026, for Seymour J. Metz (Shmuel). Not yet run
   on z/OS.
     CAMEL [.A .B] [startcol [endcol]]
                    command line, as with CHANGE: the lines from .A
                    to .B (or the current line), the columns given
                    (or the BOUNDS)
     CAMEL, CAMEL5, CAMELL
                    line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE CAMEL'
select
   when rc = 0 then do                   /* a CAMEL line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'IDFMT CAMEL LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'IDFMT CAMEL' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
