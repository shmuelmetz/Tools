/* REXX */
/* SNT -- Sentence case (My var name): edit macro for ISPF EDIT, front
   end to CASECNV. Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.
     SNT [.A .B] [startcol [endcol]]
                         command line, as with CHANGE: the lines
                         from .A to .B (or the current line), the
                         columns given (or the BOUNDS)
     SNT, SNT5, SNTT     line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE SNT'
select
   when rc = 0 then do                   /* a SNT line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'CASECNV SNT LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'CASECNV SNT' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
