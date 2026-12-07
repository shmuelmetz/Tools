/* REXX */
/* CML -- camelCase (myVarName): edit macro for ISPF EDIT, front
   end to CASECNV. Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.
     CML [.A .B] [startcol [endcol]]
                         command line, as with CHANGE: the lines
                         from .A to .B (or the current line), the
                         columns given (or the BOUNDS)
     CML, CML5, CMLL     line command, from an edit line command table
*/
address ISREDIT
'MACRO (PARMS) NOPROCESS'
'PROCESS RANGE CML'
select
   when rc = 0 then do                   /* a CML line command */
      '(FIRST) = LINENUM .ZFRANGE'
      '(LAST) = LINENUM .ZLRANGE'
      'CASECNV CML LINES' FIRST LAST
      end
   when rc = 4 then                      /* the command line */
      'CASECNV CML' PARMS
   otherwise
      exit rc                            /* ISPF has shown the error */
   end
exit rc
