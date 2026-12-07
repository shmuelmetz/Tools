/* SNAKE -- change identifiers to snake_case (myVarName -> my_var_name):
   front end to IDFMT, for THE and XEDIT. Written by Claude
   (Opus 5.5), 6 Dec 2026, for Seymour J. Metz (Shmuel).
     SNAKE [target]     as with CHANGE: the lines from the current line
                       up to the target line, within the zone; in THE,
                       SNAKE BLOCK changes the marked (highlighted) text
   See IDFMT for the details.
*/
parse arg Args
'COMMAND MACRO IDFMT SNAKE' Args
exit rc
