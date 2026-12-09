/* REXX */
/* IDFMT -- change the format of identifiers, for ISPF EDIT.
   Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel). Not yet run on z/OS.

   Called by the edit macros CAMEL and SNAKE:
     IDFMT format [.lab1 .lab2] [startcol [endcol]]
     IDFMT format LINES first last   (from a line command)
   format: CAMEL  camelCase    my_var_name -> myVarName
           SNAKE  snake_case   myVarName   -> my_var_name
   Unlike CML, SNK and SNT, which change case only, these add or
   remove underscores, so a line can grow or shrink.

   Everything follows CHANGE (z/OS 3.2 ISPF Edit and Edit Macros,
   SC19-3621-70):
   - Lines: from .lab1 to .lab2; with no labels, the current line (the
     cursor line, or the first data line on the screen when the cursor
     is on the command line). Labels and columns in either order.
   - Columns override the BOUNDS: with startcol and endcol, the
     identifiers that lie entirely within those columns; with startcol
     alone, only an identifier that starts in that column; with no
     columns, the identifiers entirely within the BOUNDS.
   - Length changes (routine Replace): a shorter name moves the data
     to its right left up to the next blank or the right bound; a
     longer name takes room from blanks to its right before the right
     bound. If there is no room, that name is not changed and the
     macro ends with "Change error".

   Convert_line and Convert_id must be kept in step with
   src/idfmt.rex (THE and XEDIT).
*/

trace n
address ISREDIT
'MACRO (PARMS)'

Lower  = 'abcdefghijklmnopqrstuvwxyz'
Upper  = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
Digits = '0123456789'
Idchars = Lower || Upper || Digits || '_'

parse var PARMS Style Ops
Style = translate(Style, Upper, Lower)
if Style <> 'CAMEL' & Style <> 'SNAKE' then
   call Fail 'Invalid format', ,
             'IDFMT: the format must be CAMEL or SNAKE.'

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
                      'IDFMT: "'Op'" is not a label or a column.'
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
   call Fail 'Invalid range', 'IDFMT: no lines to convert.'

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
                'IDFMT: columns' Col_from 'to' Col_to 'are not',
                'within the data width (1 to' DW') or are reversed.'
   end

Rbound = min(RB, DW)               /* CHANGE shifts within BOUNDS */
Failed_lines = 0
do L = FIRST to LAST
   if L < 1 then iterate
   '(TEXT) = LINE' L
   Failed = 0
   Line_new = Convert_line(TEXT, Col_from, Col_to)
   if Failed then Failed_lines = Failed_lines + 1
   if Line_new == TEXT then iterate
   'LINE' L '= (LINE_NEW)'
   end

if Failed_lines > 0 then do
   ZEDSMSG = 'Change error'
   ZEDLMSG = 'IDFMT: in' Failed_lines 'line(s), a longer name did not',
             'fit before the right bound and was not changed.'
   address ISPEXEC 'SETMSG MSG(ISRZ001)'
   exit 4
   end
exit 0

/* Replace -- as ISPF CHANGE does when the lengths differ (z/OS 3.2
   ISPF Edit and Edit Macros, "Finding, seeking, changing, and
   excluding data"): a shorter name moves the data to its right left
   only up to the next blank or the right bound, where blanks are
   inserted; a longer name takes its room from the blanks to its
   right before the right bound, leaving one blank between words.
   Returns '' when there is not room. */
Replace:
   parse arg Rp_line, Rp_s, Rp_e, Rp_new
   Rp_b = Rbound
   if Rp_b < Rp_e then Rp_b = DW      /* explicit columns past BOUNDS */
   Rp_d = length(Rp_new) - (Rp_e - Rp_s + 1)
   Rp_z = substr(Rp_line, Rp_e + 1, Rp_b - Rp_e)  /* to the bound */
   Rp_tail = substr(Rp_line, Rp_b + 1)
   if Rp_d < 0 then do
      Rp_k = pos(' ', Rp_z)
      if Rp_k = 0 then Rp_k = length(Rp_z) + 1
      Rp_z = insert(copies(' ', -Rp_d), Rp_z, Rp_k - 1)
      end
   if Rp_d > 0 then do
      Rp_need = Rp_d
      Rp_out = ''
      Rp_k = 1
      do while Rp_k <= length(Rp_z)
         if substr(Rp_z, Rp_k, 1) <> ' ' then do
            Rp_out = Rp_out || substr(Rp_z, Rp_k, 1)
            Rp_k = Rp_k + 1
            iterate
            end
         Rp_j = verify(Rp_z, ' ', 'N', Rp_k)
         if Rp_j = 0 then Rp_j = length(Rp_z) + 1
         Rp_run = Rp_j - Rp_k
         if Rp_j > length(Rp_z) then Rp_free = Rp_run   /* at bound */
         else Rp_free = Rp_run - 1
         Rp_take = min(Rp_need, Rp_free)
         Rp_out = Rp_out || copies(' ', Rp_run - Rp_take)
         Rp_need = Rp_need - Rp_take
         Rp_k = Rp_j
         end
      if Rp_need > 0 then return ''
      Rp_z = Rp_out
      end
   Rp_res = left(Rp_line, Rp_s - 1) || Rp_new || Rp_z || Rp_tail
   if right(Rp_line, 1) <> ' ' then Rp_res = strip(Rp_res, 'T')
   return Rp_res

/* Convert_line -- change the format of the identifiers that lie
   entirely within columns Col_l to Col_r of Line, as the editor's
   CHANGE would: each replaced by routine Replace, left to right.
   With One_col, only an identifier that starts in column Col_l.
   Replace returns '' when a replacement does not fit; Failed is then
   set. Keep in step with the other version (src/idfmt.rex and
   ispf/IDFMT.rexx). */
Convert_line:
   parse arg Line, Col_l, Col_r
   Cl_p = Col_l
   do forever
      Cl_s = verify(Line, Idchars, 'M', Cl_p)
      if Cl_s = 0 | Cl_s > Col_r then leave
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
      New = Convert_id(Id)
      if New == Id then iterate
      Cl_r = Replace(Line, Cl_s, Cl_e, New)
      if Cl_r == '' then do
         Failed = 1
         iterate
         end
      Line = Cl_r
      Cl_p = Cl_s + length(New)
      end
   return Line

/* Convert_id -- one identifier in Style. Its words start after an
   underscore, at a capital that follows a lower case letter or digit
   (myVar), and at the last capital of a run of capitals followed by a
   lower case letter (XMLHttp = XML Http). Leading and trailing
   underscores are kept.
     CAMEL  words joined, first lower case, the rest capitalized
     SNAKE  words in lower case, joined by underscores */
Convert_id:
   parse arg Id
   v = verify(Id, '_')
   if v = 0 then return Id                 /* only underscores */
   Lead = left(Id, v - 1)
   Core = substr(Id, v)
   k = verify(reverse(Core), '_')
   Trail = right(Core, k - 1)
   Core = left(Core, length(Core) - k + 1)
   W = ''                                  /* words, blank separated */
   do n = 1 to length(Core)
      c = substr(Core, n, 1)
      if c = '_' then do
         W = W' '
         iterate
         end
      if n > 1 & pos(c, Upper) > 0 then do
         p = substr(Core, n-1, 1)
         q = substr(Core, n+1, 1)
         if pos(p, Lower || Digits) > 0 then W = W' '
         else if pos(p, Upper) > 0 & q <> '' & pos(q, Lower) > 0 then
            W = W' '
         end
      W = W || c
      end
   W = translate(space(W), Lower, Upper)
   if Style = 'SNAKE' then R = translate(W, '_', ' ')
   else do
      R = word(W, 1)
      do n = 2 to words(W)
         Wd = word(W, n)
         R = R || translate(left(Wd, 1), Upper, Lower) || substr(Wd, 2)
         end
      end
   return Lead || R || Trail

Fail:
   parse arg ZEDSMSG, ZEDLMSG
   address ISPEXEC 'SETMSG MSG(ISRZ001)'
   exit 12
