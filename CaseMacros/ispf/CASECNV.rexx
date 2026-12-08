/* REXX */
/* CASECNV -- change the case of identifiers, for ISPF EDIT.
   Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.

   Called by the edit macros CML, SNK, SNT and TTL (one per style):
     CASECNV style [.lab1 .lab2] [startcol [endcol]]
     CASECNV style LINES first last   (from a line command)
   style:  CML  camel case      my_Var_Name   myVarName
           SNK  snake case      my_var_name   myvarname
           SNT  Sentence case   My_var_name   Myvarname
           TTL  Title case      My_Var_Name   MyVarName
   Only the case of letters changes: no character is added, removed
   or moved.
   Everything follows CHANGE (z/OS 3.2 ISPF Edit and Edit Macros,
   SC19-3621-70):
   - Lines: from .lab1 to .lab2; with no labels, the current line (the
     cursor line, or the first data line on the screen when the cursor
     is on the command line). Labels and columns in either order.
   - Columns override the BOUNDS: with startcol and endcol, the
     identifiers that lie entirely within those columns; with startcol
     alone, only an identifier that starts in that column; with no
     columns, the identifiers entirely within the BOUNDS.

   Identifier rules as in src/casecnv.rex (THE and XEDIT); Convert_line,
   Gap and Convert_id must be kept in step with it.
*/

trace n
address ISREDIT
'MACRO (PARMS)'

Lower  = 'abcdefghijklmnopqrstuvwxyz'
Upper  = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
Digits = '0123456789'
Idchars = Lower || Upper || Digits || '_'
/* TTL keeps these in lower case, except at the start of a sentence */
Small = 'a an the and but or nor for as at by in of on to'

parse var PARMS Style Ops
Style = translate(Style, Upper, Lower)
if wordpos(Style, 'CML SNK SNT TTL') = 0 then
   call Fail 'Invalid style', ,
             'CASECNV: the style must be CML, SNK, SNT or TTL.'
Sentences = (wordpos(Style, 'SNT TTL') > 0)   /* track sentences */

/* operands: LINES first last, or labels and columns in any order */
Labs = ''
Cols = ''
if translate(word(Ops, 1), Upper, Lower) = 'LINES' then
   parse var Ops . FIRST LAST .
else do
   do n = 1 to words(Ops)
      Op = word(Ops, n)
      select
         when left(Op, 1) = '.' then Labs = Labs Op
         when datatype(Op, 'W') then Cols = Cols Op
         otherwise
            call Fail 'Invalid operand', ,
                      'CASECNV: "'Op'" is not a label or a column.'
         end
      end
   select
      when words(Labs) = 0 then do        /* the current line */
         '(CLINE,CCOL) = CURSOR'
         FIRST = CLINE + 0
         LAST = FIRST
         end
      when words(Labs) = 2 then do
         Lab1 = word(Labs, 1)
         Lab2 = word(Labs, 2)
         '(FIRST) = LINENUM' Lab1
         if rc <> 0 then call Fail 'Invalid label', ,
                                   'Label' Lab1 'is not defined.'
         '(LAST) = LINENUM' Lab2
         if rc <> 0 then call Fail 'Invalid label', ,
                                   'Label' Lab2 'is not defined.'
         if FIRST > LAST then parse value LAST FIRST with FIRST LAST
         end
      otherwise
         call Fail 'Invalid range', ,
                   'Give two labels, for example .A .B, or none.'
      end
   if words(Cols) > 2 then
      call Fail 'Invalid columns', ,
                'Give a start column, or start and end columns.'
   end
if datatype(FIRST, 'W') = 0 | datatype(LAST, 'W') = 0 then
   call Fail 'Invalid range', 'CASECNV: no lines to convert.'

'(LB,RB) = BOUNDS'
'(DW) = DATA_WIDTH'
Col_from = LB + 0
Col_to = min(RB, DW)
One_col = (words(Cols) = 1)
if words(Cols) > 0 then do
   /* explicit columns override the BOUNDS, as with CHANGE */
   Col_from = word(Cols, 1) + 0
   if One_col then Col_to = DW
   else Col_to = word(Cols, 2) + 0
   if Col_from < 1 | Col_to > DW | Col_from > Col_to then
      call Fail 'Invalid columns', ,
                'CASECNV: columns' Col_from 'to' Col_to 'are not',
                'within the data width (1 to' DW') or are reversed.'
   end

Start_sentence = 1
do L = FIRST to LAST
   if L < 1 then iterate
   '(TEXT) = LINE' L
   Line_new = Convert_line(TEXT, Col_from, Col_to)
   if Line_new == TEXT then iterate
   'LINE' L '= (LINE_NEW)'
   end
exit 0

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

Fail:
   parse arg ZEDSMSG, ZEDLMSG
   address ISPEXEC 'SETMSG MSG(ISRZ001)'
   exit 12
