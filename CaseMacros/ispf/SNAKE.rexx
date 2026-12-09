/* REXX */
/* SNAKE -- change identifiers to snake_case (myVarName -> my_var_name):
   edit macro for ISPF EDIT, front end to IDFMT. Written by Claude
   (Opus 5.5), 6 Dec 2026, for Seymour J. Metz (Shmuel). Not yet run
   on z/OS.
     SNAKE [.A .B] [startcol [endcol]]
                    command line, as with CHANGE: the lines from .A
                    to .B (or the current line), the columns given
                    (or the BOUNDS)
     SNAKE, SNAKE5, SNAKEE
                    line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE SNAKE'
select
   when rc = 0 then do                   /* a SNAKE line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'IDFMT SNAKE LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'IDFMT SNAKE' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
