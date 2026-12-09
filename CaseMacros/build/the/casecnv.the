/* CASECNV -- change the case of identifiers, for THE and XEDIT.
   Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel).

   Called by the front ends CML, SNK, SNT and TTL (one per style):
     CASECNV style [target]                      command line
     CASECNV style PREFIX name func line [op]    prefix area
   style:  CML  camel case      my_Var_Name   myVarName
           SNK  snake case      my_var_name   myvarname
           SNT  Sentence case   My_var_name   Myvarname
           TTL  Title case      My_Var_Name   MyVarName
   Only the case of letters changes: no character is added, removed
   or moved.

   Command line, as with UPPERCAS: the lines from the current line up
   to but not including the target line (default 1, the current line),
   within the zone. In THE, the target BLOCK converts the marked block,
   however it was marked (MARK, or highlighting with the mouse): the
   zone of each line of a line block, the columns of a box block, and
   exactly the marked text of a stream, word or CUA block.

   Prefix area: CML, CML5 (five lines), and CMLL on the first and last
   lines of a block, as with THE's lcc and ucc.

   As with CHANGE, only identifiers that lie entirely within the zone
   (or the marked columns) are changed.

   Identifiers: a run of letters, digits and underscores that does not
   start with a digit; their words are described at Convert_id. A
   sentence starts at the start of the converted text and after . ! or
   ? followed by a blank or ending the line.
   The ISPF version (ispf/CASECNV.rexx) must be kept in step with
   Convert_line, Gap and Convert_id here.

   The same file runs in THE (as casecnv.the) and XEDIT (as
   CASECNV XEDIT); it tests address() for the differences.
*/

trace n
Lower  = 'abcdefghijklmnopqrstuvwxyz'
Upper  = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
Digits = '0123456789'
Idchars = Lower || Upper || Digits || '_'
/* small words: TTL keeps them in lower case inside a title, as the MLA
   Handbook does: articles, coordinating conjunctions, to, and
   prepositions */
Small = 'a an the and but for nor or so yet to',
   'about above across after against along amid among around as at',
   'before behind below beneath beside besides between beyond by',
   'despite down during except from in inside into like near of off',
   'on onto out outside over past per since through throughout till',
   'toward towards under underneath unlike until up upon via with',
   'within without'
/* common initialisms, each in its own spelling: SNT and TTL write them
   so, whatever their case (url, Http, db2). Words that are also
   ordinary words are in Exact. */
Initialisms = 'ACB ACCODE ADDRSPC AI ALX ANSI APAR API ASCB ASCII ASM',
   'ASN ASSB ASVT ASXB AVGREC BLKSIZE BLP CATLG CDE CHKPT CICS CL CML',
   'CMS CMSEQDQ CMSSMF CNTL COND CONTIG CP CPU CSA CSCB CSS CSV CVT',
   'CYL DA DASD DATACLAS DB Db2 DCB DCBE DD DEB DEST DISP DLL DLM DNS',
   'DSAB DSCB DSID DSN DSNAME DSNTYPE DSORG DTL EBCDIC ECB ECSA',
   'ENDCNTL ENDIF ESWA EXPDT FAQ FB FBA FCB FRR FTP GTF GUI HLASM',
   'HTML HTTP HTTPS IBM IDE IEEE IML IMS IO IOB IOSCAT IOSLCH IOSUCB',
   'IOSYNCH IP IPCS IPL IRB ISO ISPF JCL JCLLIB JCT JES JFCB JOBLIB',
   'JSCB JSON KEYLEN KEYOFF LAN LCCA LGSTREAM LLE LLM LPAR LPDE LRECL',
   'LSQA MGMTCLAS MI MSGCLASS MSGLEVEL MVS MXIG NASA NATO NL NSL OS',
   'OSMF OUTLIM PARM PATHDISP PATHMODE PATHOPTS PC PCCA PDF PDS PDSE',
   'PGM PICA PO PRB PROC PRTY PS PSA PTF PVT QDB QNAME RAM RB RD',
   'RECFM RECORG REFDD RETPD REXX RLS RLSE RMCT ROM RPL RSM RSU',
   'SALLOC SCHENV SCT SCTP SDK SDWA SECLABEL SECMODEL SER SHR SIOT',
   'SIRB SL SMTP SQA SQL SRB SRM SSH SSIB SSL SSOB STCB STEPLIB',
   'STORCLAS SUBSYS SVRB SWA SYSABEND SYSAFF SYSIN SYSLIB SYSMDUMP',
   'SYSOUT SYSPRINT SYSUDUMP TCB TCP TCT TIMI TIOT TLS TPF TRK TSO',
   'TYPRUN UCB UCM UCS UDP UI UNCATLG URI URL USA USB UTF UUID VB VBA',
   'VM VOL VSAM WQE WWW XMIT XML XTLST YAML'
Init_up = translate(Initialisms, Upper, Lower)     /* for matching */
/* initialisms that are also ordinary words: kept only when typed as
   spelled here (PUT stays PUT; put is the verb, it the pronoun) */
Exact = 'ACT AL AMP AS BURST BYTES CARDS CHARS CLASS COPIES DATA',
   'DELETE DUMMY ELSE EXEC FLASH FREE GROUP HOLD ID IF INCLUDE IS IT',
   'JOB KEEP LABEL LIBRARY LIKE LINES LOCAL MOD MODIFY NEW NOTIFY OLD',
   'OR ORE OUTPUT PAGES PASS PATH PEND PERFORM PIE PROTECT PUT REGION',
   'RESTART ROUND SEGMENT SET SPACE SPIN THEN TIME TRACE UNIT US USER',
   'VOLUME'
/* abbreviations whose period does not end a sentence, matched in any
   case; one whose parts are joined by periods (e.g) is written with
   one capital at most */
Abbrevs = 'al approx ca cf dr e.g fig i.e jr mr mrs ms sr st viz vs'
Small_abbr = 'e.g vs'        /* abbreviations that are small words */
Closers = ')]}"''' /* may follow the end of a sentence: (as here.) */
At_end = 1          /* the line converted is the last of the text */
Is_THE = (address() = 'THE')

parse arg Style Rest            /* a string target keeps its case */
Style = translate(Style)
if wordpos(Style, 'CML SNK SNT TTL') = 0 then do
   'COMMAND EMSG CASECNV: style must be CML, SNK, SNT or TTL'
   exit 24
   end
Sentences = (wordpos(Style, 'SNT TTL') > 0)   /* track sentence starts */
Sent_ends = '.!?'                     /* characters that end a sentence */
if Style = 'TTL' then Sent_ends = '.!?:'   /* a title also ends at : */

'COMMAND EXTRACT /LINE/SIZE/ZONE/'
Home = LINE.1
Start_sentence = 1
One_col = 0                         /* used only by the ISPF version */

if translate(word(Rest, 1)) = 'PREFIX' then call Prefix_cmd
else call Command_cmd
exit result

/* Command_cmd -- CML [target] */
Command_cmd:
   Target = strip(Rest)
   if Target = '' then Target = 1
   if Is_THE & translate(Target) = 'BLOCK' then return Marked_block()
   if translate(Target) = 'ALL' then do
      First = 1
      Last = SIZE.1
      end
   else do
      'COMMAND LOCATE' Target
      Loc_rc = rc
      'COMMAND EXTRACT /LINE/'
      To = LINE.1
      ':'Home
      if Loc_rc > 1 then do
         'COMMAND EMSG CASECNV: target not found:' Target
         return 2
         end
      if To > Home then do
         First = Home
         Last = To - 1
         end
      else do
         First = To + 1
         Last = Home
         end
      end
   First = max(First, 1)
   Last = min(Last, SIZE.1)
   Range_last = Last
   do L = First to Last
      call Do_line L, ZONE.1, ZONE.2
      end
   return Finish()

/* Prefix_cmd -- CML, CMLn or CMLL in the prefix area */
Prefix_cmd:
   parse upper var Rest Pref Name Func Pline Op1 Op2 .
   if Func = 'CLEAR' then return 0
   if Func <> 'SET' then do
      'COMMAND EMSG CASECNV: prefix function' Func 'is not supported'
      return 0
      end
   ':'Pline 'COMMAND SET PENDING OFF'
   ':'Home
   Count = 1
   if datatype(Op1, 'W') then do
      Count = Op1
      Op1 = Op2
      end
   if Op1 <> '' then return Prefix_error('Invalid operand' Op1)
   select
      when Name = Style then Block = 0
      when Name = Style || right(Style, 1) then Block = 1
      otherwise
         return Prefix_error('Unknown prefix command' Name)
      end
   if Block then do
      if Count <> 1 then
         return Prefix_error('No count on a block command')
      Bname = Style || right(Style, 1)
      'COMMAND EXTRACT /PENDING BLOCK' Bname'/'
      if rc <> 0 | PENDING.0 = 0 then do
         /* the first of the pair waits for the second */
         ':'Pline 'COMMAND SET PENDING BLOCK' Bname
         ':'Home
         return 0
         end
      Other = PENDING.1
      ':'Other 'COMMAND SET PENDING OFF'
      ':'Home
      First = min(Pline, Other)
      Last = max(Pline, Other)
      end
   else do
      if Count < 1 then return Prefix_error('Invalid count' Count)
      First = Pline
      Last = min(Pline + Count - 1, SIZE.1)
      end
   Range_last = Last
   do L = First to Last
      call Do_line L, ZONE.1, ZONE.2
      end
   return Finish()

Prefix_error:
   'COMMAND EMSG CASECNV:' arg(1)
   ':'Pline 'COMMAND SET PENDING ERROR' Name || Op1
   ':'Home
   return 5

/* Marked_block -- THE only: CML BLOCK */
Marked_block:
   'COMMAND EXTRACT /BLOCK/FPATH/FILENAME/'
   if BLOCK.0 < 6 | BLOCK.1 = 'NONE' then do
      'COMMAND EMSG CASECNV: no marked block'
      return 5
      end
   if translate(BLOCK.6) <> translate(FPATH.1 || FILENAME.1) then do
      'COMMAND EMSG CASECNV: the marked block is in another file'
      return 5
      end
   B1 = min(BLOCK.2, BLOCK.4)
   B2 = min(max(BLOCK.2, BLOCK.4), SIZE.1)
   Range_last = B2
   C1 = BLOCK.3
   C2 = BLOCK.5
   select
      when BLOCK.1 = 'LINE' then
         do L = B1 to B2
            call Do_line L, ZONE.1, ZONE.2
            end
      when BLOCK.1 = 'BOX' | BLOCK.1 = 'COLUMN' then
         do L = B1 to B2
            call Do_line L, min(C1, C2), max(C1, C2)
            end
      otherwise                          /* STREAM, WORD, CUA */
         if BLOCK.2 > BLOCK.4 | ,
            (BLOCK.2 = BLOCK.4 & BLOCK.3 > BLOCK.5) then do
            C1 = BLOCK.5                 /* marked backward */
            C2 = BLOCK.3
            end
         do L = B1 to B2
            Col_l = 1
            Col_r = 999999
            if L = B1 then Col_l = C1
            if L = B2 then Col_r = C2
            call Do_line L, Col_l, Col_r
            end
      end
   return Finish()

/* Do_line -- change the identifiers within columns Col_l to Col_r
   of line Ln. The column names avoid Lc and Rc: RC is set by every
   command. */
Do_line:
   parse arg Ln, Col_l, Col_r
   if Ln < 1 | Ln > SIZE.1 then return
   ':'Ln
   'COMMAND EXTRACT /CURLINE/'
   Text = CURLINE.3
   At_end = (Ln = Range_last)
   Line_new = Convert_line(Text, Col_l, Col_r)
   if Line_new == Text then return
   'COMMAND REPLACE' Line_new
   return

Finish:
   ':'Home
   return 0

/* Convert_line -- change the case of the identifiers that lie
   entirely within columns Col_l to Col_r of Line. Only the case of
   letters changes, so the line keeps its length and nothing moves.
   With One_col, only an identifier that starts in column Col_l. The
   caller sets At_end to 1 for the last line of the changed text. Keep
   in step with the other version (src/casecnv.rex and
   ispf/CASECNV.rexx). */
Convert_line:
   parse arg Line, Col_l, Col_r
   Cl_p = Col_l
   do forever
      Cl_s = verify(Line, Idchars, 'M', Cl_p)
      if Cl_s = 0 | Cl_s > Col_r then leave
      if Sentences then
         call Gap substr(Line, Cl_p, Cl_s - Cl_p), 0, Cl_p
      Cl_e = verify(Line, Idchars, 'N', Cl_s)
      if Cl_e = 0 then Cl_e = length(Line) + 1
      Cl_e = Cl_e - 1
      if One_col & Cl_s <> Col_l then leave
      if Cl_e > Col_r then leave          /* not entirely within */
      Cl_p = Cl_e + 1
      if Cl_s > 1 then                    /* starts before Col_l */
         if pos(substr(Line, Cl_s - 1, 1), Idchars) > 0 then iterate
      Id = substr(Line, Cl_s, Cl_e - Cl_s + 1)
      if pos(left(Id, 1), Digits) > 0 then iterate     /* a number */
      Title_end = 0
      if Style = 'TTL' then Title_end = Ends_title(Cl_p, Col_r)
      Abbr_part = 0
      if Sentences then call Abbr_of Cl_s, Cl_e
      Line = overlay(Convert_id(Id), Line, Cl_s)
      Start_sentence = 0
      end
   if Sentences then do
      Cl_n = max(0, min(Col_r, length(Line)) - Cl_p + 1)
      call Gap substr(Line, Cl_p, Cl_n), 1, Cl_p
      end
   return Line

/* Gap -- text between identifiers, starting in column Gap_col: a
   sentence ends at a character of Sent_ends (. ! ?, and for TTL also
   :) followed, after any Closers, by a blank or the end of the
   converted text, but not at the period of an abbreviation in
   Abbrevs */
Gap:
   parse arg Gap_text, Gap_last, Gap_col
   do Gap_k = 1 to length(Gap_text)
      if pos(substr(Gap_text, Gap_k, 1), Sent_ends) > 0 then do
         Gap_j = Gap_k + 1             /* past closing ) and quotes */
         do while Gap_j <= length(Gap_text)
            if pos(substr(Gap_text, Gap_j, 1), Closers) = 0 then leave
            Gap_j = Gap_j + 1
            end
         Gap_next = ''      /* substr would pad with a blank */
         if Gap_j <= length(Gap_text) then
            Gap_next = substr(Gap_text, Gap_j, 1)
         if Gap_next == ' ' | (Gap_next == '' & Gap_last) then
            if Abbr_period(Gap_col + Gap_k - 1) = 0 then
               Start_sentence = 1
         end
      end
   return

/* Abbr_period -- 1 if column Ap_p of Line holds the period of an
   abbreviation in Abbrevs */
Abbr_period:
   parse arg Ap_p
   if Ap_p < 2 then return 0
   if substr(Line, Ap_p, 1) <> '.' then return 0
   if pos(substr(Line, Ap_p - 1, 1), Idchars) = 0 then return 0
   call Abbr_of Ap_p - 1, Ap_p - 1
   return (Abbr_part > 0)

/* Abbr_of -- whether the identifier in columns Ab_s to Ab_e of Line
   is part of an abbreviation in Abbrevs followed by its period; parts
   are joined by periods (e.g). Sets Abbr_part to 0 if not, 1 for the
   first part, 2 for a later part, and Abbr_lc to the abbreviation in
   lower case. */
Abbr_of:
   parse arg Ab_s, Ab_e
   Ab_l = Ab_s
   do forever                    /* back to the abbreviation's start */
      do while Ab_l > 1
         if pos(substr(Line, Ab_l - 1, 1), Idchars) = 0 then leave
         Ab_l = Ab_l - 1
         end
      if Ab_l < 3 then leave
      if substr(Line, Ab_l - 1, 1) <> '.' then leave
      if pos(substr(Line, Ab_l - 2, 1), Idchars) = 0 then leave
      Ab_l = Ab_l - 2
      end
   Ab_r = Ab_e
   do forever                              /* on to its end */
      do while pos(substr(Line, Ab_r + 1, 1), Idchars) > 0
         Ab_r = Ab_r + 1
         end
      if substr(Line, Ab_r + 1, 1) <> '.' then leave
      if pos(substr(Line, Ab_r + 2, 1), Idchars) = 0 then leave
      Ab_r = Ab_r + 2
      end
   Abbr_lc = substr(Line, Ab_l, Ab_r - Ab_l + 1)
   Abbr_lc = translate(Abbr_lc, Lower, Upper)
   Abbr_part = 0
   if substr(Line, Ab_r + 1, 1) <> '.' then return
   if wordpos(Abbr_lc, Abbrevs) > 0 then Abbr_part = 1 + (Ab_s > Ab_l)
   return

/* Ends_title -- 1 if the identifier that ends before column Et_p
   ends a title: the next character within the columns other than a
   blank and not the period of an abbreviation is in Sent_ends and is
   followed, after any Closers, by a blank or the end of the line, or
   there is none and the line is the last of the changed text. */
Ends_title:
   parse arg Et_p, Et_r
   Et_r = min(Et_r, length(Line))
   do Et_k = Et_p to Et_r
      Et_c = substr(Line, Et_k, 1)
      if Et_c == ' ' then iterate
      if Abbr_period(Et_k) then iterate              /* vs. */
      if pos(Et_c, Sent_ends) = 0 then return 0
      Et_j = Et_k + 1                  /* past closing ) and quotes */
      do while Et_j <= length(Line)
         if pos(substr(Line, Et_j, 1), Closers) = 0 then leave
         Et_j = Et_j + 1
         end
      Et_n = substr(Line, Et_j, 1)
      return (Et_n == ' ' | Et_n == '')
      end
   return At_end

/* Convert_id -- the case of one identifier in Style. Its words
   start after an underscore, at a capital that follows a lower case
   letter or digit (myVar), and at the last capital of a run of
   capitals followed by a lower case letter (XMLHttp = XML Http).
     CML  first word lower case, later words capitalized (my_Var_Name)
     SNK  all lower case                                 (my_var_name)
     SNT  first word capitalized at the start of a sentence, the rest
          lower case                                     (My_var_name)
     TTL  every word capitalized, as the MLA Handbook capitalizes
          titles: a small word (see Small) stays lower case, unless
          it starts or ends a title or starts at a capital inside the
          identifier (the Of of endOfFile)               (My_Var_Name)
   SNT and TTL keep a word of two or more capitals as it is (XML),
   unless the identifier has no lower case letter and has an
   underscore (MY_VAR), and the pronoun I; they write a word in
   Initialisms as it is spelled there (url, Http, db2). Digits and
   underscores are kept as they are. */
Convert_id:
   parse arg Id
   R = ''
   Wn = 0                     /* number of the current word */
   Ws = 1                 /* 1: next letter or digit starts a word */
   Hump = 0           /* 1: the word starts at a capital inside Id */
   Keep_to = 0          /* the last column of a word kept as it is */
   Const = (verify(Id, Lower, 'M') = 0 & pos('_', Id) > 0)
   do n = 1 to length(Id)
      c = substr(Id, n, 1)
      if c = '_' then do
         R = R || c
         Ws = 1
         Hump = 0
         iterate
         end
      if Ws = 0 & n > 1 & pos(c, Upper) > 0 then do
         p = substr(Id, n-1, 1)
         q = substr(Id, n+1, 1)
         if pos(p, Lower || Digits) > 0 then Ws = 1
         else if pos(p, Upper) > 0 & q <> '' & pos(q, Lower) > 0 then
            Ws = 1
         Hump = Ws
         end
      First = Ws
      if Ws then do
         Wn = Wn + 1
         Ws = 0
         Wd = Word_at(Id, n)
         if Sentences & Const = 0 & length(Wd) > 1 then
            if verify(Wd, Upper) = 0 then Keep_to = n + length(Wd) - 1
         if Sentences & Id == 'I' then Keep_to = 1    /* the pronoun */
         if Sentences & wordpos(Wd, Exact) > 0 then
            Keep_to = n + length(Wd) - 1
         Keep_form = ''   /* the spelling of a word in Initialisms */
         if Sentences then do
            Iw = wordpos(translate(Wd, Upper, Lower), Init_up)
            if Iw > 0 then do
               Keep_to = n + length(Wd) - 1
               Keep_form = word(Initialisms, Iw)
               Keep_from = n
               end
            end
         end
      if n <= Keep_to then do              /* an acronym: XML */
         if Keep_form == '' then R = R || c
         else R = R || substr(Keep_form, n - Keep_from + 1, 1)
         iterate
         end
      Cap_it = 0
      if Style = 'CML' & Wn > 1 & First then Cap_it = 1
      if Style = 'SNT' & Wn = 1 & First & Start_sentence then Cap_it = 1
      if Style = 'TTL' & First then do
         Cap_it = 1
         Is_small = (wordpos(translate(Wd, Lower, Upper), Small) > 0)
         if Abbr_part > 0 then
            Is_small = (wordpos(Abbr_lc, Small_abbr) > 0)
         if Hump = 0 & Is_small then do
            if Wn > 1 | Start_sentence = 0 then Cap_it = 0
            Wd_rest = substr(Id, n + length(Wd))
            if Title_end & verify(Wd_rest, '_') = 0 then Cap_it = 1
            end
         if Abbr_part = 2 then Cap_it = 0   /* the g of e.g. */
         end
      if Cap_it then R = R || translate(c, Upper, Lower)
      else R = R || translate(c, Lower, Upper)
      end
   return R

/* Word_at -- the word of Wa_id that starts at Wa_n; its end is found
   by the word rules of Convert_id. */
Word_at:
   parse arg Wa_id, Wa_n
   Wa_e = Wa_n + 1                   /* the column after the word */
   do while Wa_e <= length(Wa_id)
      Wa_c = substr(Wa_id, Wa_e, 1)
      if Wa_c = '_' then leave
      if pos(Wa_c, Upper) > 0 then do
         Wa_p = substr(Wa_id, Wa_e - 1, 1)
         Wa_q = substr(Wa_id, Wa_e + 1, 1)
         if pos(Wa_p, Lower || Digits) > 0 then leave
         if pos(Wa_p, Upper) > 0 & Wa_q <> '' then
            if pos(Wa_q, Lower) > 0 then leave
         end
      Wa_e = Wa_e + 1
      end
   return substr(Wa_id, Wa_n, Wa_e - Wa_n)
