/* SNT -- Sentence case (My var name): front end to CASECNV, for THE and
   XEDIT. Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel).
     SNT [target]        command line; in THE, SNT BLOCK converts the
                        marked (highlighted) text
     SNT, SNT5, SNTT    prefix area (with SET PREFIX SYNONYM)
   See CASECNV for the details.
*/
parse source . . . . . Syn .
parse arg Args
/* XEDIT gives a prefix macro its synonym only through PARSE SOURCE;
   THE gives it in the arguments, after PREFIX */
if address() <> 'THE' & translate(word(Args, 1)) = 'PREFIX' then
   Args = 'PREFIX' translate(Syn) subword(Args, 2)
'COMMAND MACRO CASECNV SNT' Args
exit rc
