/* TTL -- Title case (My Var Name): front end to CASECNV, for THE and
   XEDIT. Written by Claude (Opus 5.5), 8 Dec 2026, for
   Seymour J. Metz (Shmuel).
     TTL [target]        command line; in THE, TTL BLOCK converts the
                        marked (highlighted) text
     TTL, TTL5, TTLL    prefix area (with SET PREFIX SYNONYM)
   See CASECNV for the details.
*/
parse source . . . . . Syn .
parse arg Args
/* XEDIT gives a prefix macro its synonym only through PARSE SOURCE;
   THE gives it in the arguments, after PREFIX */
if address() <> 'THE' & translate(word(Args, 1)) = 'PREFIX' then
   Args = 'PREFIX' translate(Syn) subword(Args, 2)
'COMMAND MACRO CASECNV TTL' Args
exit rc
