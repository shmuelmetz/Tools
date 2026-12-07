/* REXX */
/* SNK -- snake_case (my_var_name): edit macro for ISPF EDIT, front
   end to CASECNV. Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.
     SNK [.A .B] [startcol [endcol]]
                         command line, as with CHANGE: the lines
                         from .A to .B (or the current line), the
                         columns given (or the BOUNDS)
     SNK, SNK5, SNKK     line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE SNK'
select
   when rc = 0 then do                   /* a SNK line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'CASECNV SNK LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'CASECNV SNK' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
