/* SNAKE -- change identifiers to snake_case (myVarName -> my_var_name):
   front end to IDFMT, for THE and XEDIT. Written by Claude
   (Opus 5.5), 6 Dec 2026, for Seymour J. Metz (Shmuel).
     SNAKE [target]     as with CHANGE: the lines from the current line
                       up to the target line, within the zone; in THE,
                       SNAKE BLOCK changes the marked (highlighted) text
     SNAKE, SNAKE5, SNAKEE   prefix area (with SET PREFIX SYNONYM)
   See IDFMT for the details.
*/
parse source . . . . . Syn .
parse arg Args
/* XEDIT gives a prefix macro its synonym only through PARSE SOURCE;
   THE gives it in the arguments, after PREFIX */
if address() <> 'THE' & translate(word(Args, 1)) = 'PREFIX' then
   Args = 'PREFIX' translate(Syn) subword(Args, 2)
'COMMAND MACRO IDFMT SNAKE' Args
exit rc
