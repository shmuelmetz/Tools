/* REXX */
/* TTL -- Title case (My Var Name): edit macro for ISPF EDIT, front
   end to CASECNV. Written by Claude (Opus 5.5), 8 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.
     TTL [.A .B] [startcol [endcol]]
                         command line, as with CHANGE: the lines
                         from .A to .B (or the current line), the
                         columns given (or the BOUNDS)
     TTL, TTL5, TTLL     line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE TTL'
select
   when rc = 0 then do                   /* a TTL line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'CASECNV TTL LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'CASECNV TTL' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
