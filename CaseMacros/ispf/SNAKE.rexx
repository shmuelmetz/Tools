/* REXX */
/* SNAKE -- change identifiers to snake_case (myVarName -> my_var_name):
   edit macro for ISPF EDIT, front end to IDFMT. Written by Claude
   (Opus 5.5), 6 Dec 2026, for Seymour J. Metz (Shmuel). Not yet run
   on z/OS.
     SNAKE [.A .B] [startcol [endcol]]
                    as with CHANGE: the lines from .A to .B (or the
                    current line), the columns given (or the BOUNDS)
*/
address ISREDIT
'MACRO (PARMS)'
'IDFMT SNAKE' PARMS
exit rc
