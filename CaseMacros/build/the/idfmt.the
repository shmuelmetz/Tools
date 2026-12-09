/* IDFMT -- change the format of identifiers, for THE and XEDIT.
   Written by Claude (Opus 5.5), 6 Dec 2026, for
   Seymour J. Metz (Shmuel).

   Called by the front ends CAMEL and SNAKE:
     IDFMT format [target]             command line
     IDFMT format PREFIX name SET line [count]   prefix area
   format: CAMEL  camelCase    my_var_name -> myVarName
           SNAKE  snake_case   myVarName   -> my_var_name
   Unlike CML, SNK and SNT, which change case only, these add or
   remove underscores, so a line can grow or shrink.

   Command line, as with CHANGE and UPPERCAS: the lines from the
   current line up to but not including the target line (default 1,
   the current line), within the zone; ALL for the whole file. In THE,
   the target BLOCK changes the marked block, however it was marked
   (MARK, or highlighting with the mouse): the zone of each line of a
   line block, the columns of a box block, and exactly the marked text
   of a stream, word or CUA block.

   Prefix area (with SET PREFIX SYNONYM): CAMEL changes its line,
   CAMELn n lines, and CAMELL on the first and last lines of a block
   changes the block (SNAKE, SNAKEn and SNAKEE likewise), within the
   zone.

   As with CHANGE: only identifiers that lie entirely within the zone
   (or the marked columns) are changed, and the rest of the line moves
   as an identifier grows or shrinks. A line that would pass the
   truncation column is left unchanged, with a message.

   Identifiers and their words are as for CASECNV (see Convert_id).
   The ISPF version (ispf/IDFMT.rexx) must be kept in step with
   Convert_line and Convert_id here.

   The same file runs in THE (as idfmt.the) and XEDIT (as
   IDFMT XEDIT); it tests address() for the differences.
*/

trace n
Lower  = 'abcdefghijklmnopqrstuvwxyz'
Upper  = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
Digits = '0123456789'
Idchars = Lower || Upper || Digits || '_'
Is_THE = (address() = 'THE')

parse arg Style Rest            /* a string target keeps its case */
Style = translate(Style)
if Style <> 'CAMEL' & Style <> 'SNAKE' then do
   'COMMAND EMSG IDFMT: format must be CAMEL or SNAKE'
   exit 24
   end

'COMMAND EXTRACT /LINE/SIZE/ZONE/TRUNC/'
Home = LINE.1
Too_long = 0
One_col = 0                         /* used only by the ISPF version */
Failed = 0

if translate(word(Rest, 1)) = 'PREFIX' then call Prefix_cmd
else call Command_cmd
exit result

/* Command_cmd -- CAMEL [target] */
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
         'COMMAND EMSG IDFMT: target not found:' Target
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

/* Prefix_cmd -- CAMEL, CAMELn or CAMELL in the prefix area */
Prefix_cmd:
   parse upper var Rest Pref Name Func Pline Op1 Op2 .
   if Func = 'CLEAR' then return 0
   if Func <> 'SET' then do
      'COMMAND EMSG IDFMT: prefix function' Func 'is not supported'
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
   Bname = Style || right(Style, 1)          /* CAMELL, SNAKEE */
   select
      when Name = Style then Block = 0
      when Name = Bname then Block = 1
      otherwise
         return Prefix_error('Unknown prefix command' Name)
      end
   if Block then do
      if Count <> 1 then
         return Prefix_error('No count on a block command')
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
   'COMMAND EMSG IDFMT:' arg(1)
   ':'Pline 'COMMAND SET PENDING ERROR' Name || Op1
   ':'Home
   return 5

/* Marked_block -- THE only: CAMEL BLOCK */
Marked_block:
   'COMMAND EXTRACT /BLOCK/FPATH/FILENAME/'
   if BLOCK.0 < 6 | BLOCK.1 = 'NONE' then do
      'COMMAND EMSG IDFMT: no marked block'
      return 5
      end
   if translate(BLOCK.6) <> translate(FPATH.1 || FILENAME.1) then do
      'COMMAND EMSG IDFMT: the marked block is in another file'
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
   of line Ln. As with CHANGE, the rest of the line moves; a line that
   would pass the truncation column is left unchanged. The column
   names avoid Lc and Rc: RC is set by every command. */
Do_line:
   parse arg Ln, Col_l, Col_r
   if Ln < 1 | Ln > SIZE.1 then return
   ':'Ln
   'COMMAND EXTRACT /CURLINE/'
   Text = CURLINE.3
   Line_new = Convert_line(Text, Col_l, Col_r)
   if Line_new == Text then return
   if length(Line_new) > TRUNC.1 then do
      Too_long = Too_long + 1
      return
      end
   'COMMAND REPLACE' Line_new
   return

Finish:
   ':'Home
   if Too_long = 0 then return 0
   'COMMAND EMSG IDFMT:' Too_long 'line(s) left unchanged: they',
                'would pass the truncation column'
   return 4

/* Replace -- as the CHANGE command of XEDIT and THE: the rest of the
   line moves left or right */
Replace:
   parse arg Rp_line, Rp_s, Rp_e, Rp_new
   return left(Rp_line, Rp_s - 1) || Rp_new || substr(Rp_line, Rp_e + 1)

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
