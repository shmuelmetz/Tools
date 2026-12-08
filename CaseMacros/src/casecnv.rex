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
/* TTL keeps these in lower case, except at the start of a sentence */
Small = 'a an the and but or nor for as at by in of on to'
Is_THE = (address() = 'THE')

parse arg Style Rest            /* a string target keeps its case */
Style = translate(Style)
if wordpos(Style, 'CML SNK SNT TTL') = 0 then do
   'COMMAND EMSG CASECNV: style must be CML, SNK, SNT or TTL'
   exit 24
   end
Sentences = (wordpos(Style, 'SNT TTL') > 0)   /* track sentence starts */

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
   With One_col, only an identifier that starts in column Col_l. Keep
   in step with the other version (src/casecnv.rex and
   ispf/CASECNV.rexx). */
Convert_line:
   parse arg Line, Col_l, Col_r
   Cl_p = Col_l
   do forever
      Cl_s = verify(Line, Idchars, 'M', Cl_p)
      if Cl_s = 0 | Cl_s > Col_r then leave
      if Sentences then call Gap substr(Line, Cl_p, Cl_s - Cl_p), 0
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
      Line = overlay(Convert_id(Id), Line, Cl_s)
      Start_sentence = 0
      end
   if Sentences then do
      Cl_n = max(0, min(Col_r, length(Line)) - Cl_p + 1)
      call Gap substr(Line, Cl_p, Cl_n), 1
      end
   return Line

/* Gap -- text between identifiers: a sentence ends at . ! or ?
   followed by a blank, or at the end of the converted text */
Gap:
   parse arg Gap_text, Gap_last
   do Gap_k = 1 to length(Gap_text)
      if pos(substr(Gap_text, Gap_k, 1), '.!?') > 0 then do
         Gap_next = substr(Gap_text, Gap_k + 1, 1)
         if Gap_next == ' ' | (Gap_next == '' & Gap_last) then
            Start_sentence = 1
         end
      end
   return

/* Convert_id -- the case of one identifier in Style. Its words
   start after an underscore, at a capital that follows a lower case
   letter or digit (myVar), and at the last capital of a run of
   capitals followed by a lower case letter (XMLHttp = XML Http).
     CML  first word lower case, later words capitalized (my_Var_Name)
     SNK  all lower case                                 (my_var_name)
     SNT  first word capitalized at the start of a sentence, the rest
          lower case                                     (My_var_name)
     TTL  every word capitalized, except the small words (see Small)
          not at the start of a sentence                 (My_Var_Name)
   Digits and underscores are kept as they are. */
Convert_id:
   parse arg Id
   R = ''
   Wn = 0                     /* number of the current word */
   Ws = 1                 /* 1: next letter or digit starts a word */
   do n = 1 to length(Id)
      c = substr(Id, n, 1)
      if c = '_' then do
         R = R || c
         Ws = 1
         iterate
         end
      if Ws = 0 & n > 1 & pos(c, Upper) > 0 then do
         p = substr(Id, n-1, 1)
         q = substr(Id, n+1, 1)
         if pos(p, Lower || Digits) > 0 then Ws = 1
         else if pos(p, Upper) > 0 & q <> '' & pos(q, Lower) > 0 then
            Ws = 1
         end
      First = Ws
      if Ws then do
         Wn = Wn + 1
         Ws = 0
         end
      Cap_it = 0
      if Style = 'CML' & Wn > 1 & First then Cap_it = 1
      if Style = 'SNT' & Wn = 1 & First & Start_sentence then Cap_it = 1
      if Style = 'TTL' & First then do
         Cap_it = 1
         if Wn > 1 | Start_sentence = 0 then
            if Is_small(Id, n) then Cap_it = 0
         end
      if Cap_it then R = R || translate(c, Upper, Lower)
      else R = R || translate(c, Lower, Upper)
      end
   return R

/* Is_small -- 1 if the word of Sm_id that starts at Sm_n is in Small;
   its end is found by the word rules of Convert_id. */
Is_small:
   parse arg Sm_id, Sm_n
   Sm_e = Sm_n + 1                   /* the column after the word */
   do while Sm_e <= length(Sm_id)
      Sm_c = substr(Sm_id, Sm_e, 1)
      if Sm_c = '_' then leave
      if pos(Sm_c, Upper) > 0 then do
         Sm_p = substr(Sm_id, Sm_e - 1, 1)
         Sm_q = substr(Sm_id, Sm_e + 1, 1)
         if pos(Sm_p, Lower || Digits) > 0 then leave
         if pos(Sm_p, Upper) > 0 & Sm_q <> '' then
            if pos(Sm_q, Lower) > 0 then leave
         end
      Sm_e = Sm_e + 1
      end
   Sm_w = translate(substr(Sm_id, Sm_n, Sm_e - Sm_n), Lower, Upper)
   return (wordpos(Sm_w, Small) > 0)
