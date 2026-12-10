/* pcre2.cls -- Perl-compatible regular expressions for ooRexx
 *
 * The PCRE2 library (https://www.pcre.org/), through the native library
 * rxpcre2 (rxpcre2\rxpcre2.cpp; build and install it with
 * rxpcre2\GNUmakefile).  Patterns and subjects are byte strings; with
 * flag u they are UTF-8.  Positions are 1-based byte positions.
 *
 *   p = .PCRE2~new(pattern [, flags])
 *       flags: any of i (ignore case), m (^ and $ at line ends), s (. also
 *       matches a line feed), x (blanks and # comments in the pattern are
 *       ignored), n (plain parentheses do not capture), u (UTF-8; invalid
 *       UTF-8 in a subject never matches but is no error)
 *   p~match(subject [, start])   the first match at or after start: a
 *                                PCRE2Match, else .nil
 *   p~matches(subject)           every match, not overlapping: an array of
 *                                PCRE2Match
 *   p~lines(text)                the lines of text the pattern matches,
 *                                each matched alone (lines end at a line
 *                                feed): an array of arrays (line number,
 *                                position in the line, matched text), the
 *                                first match in each line
 *   p~names                      named groups: a directory name -> number
 *   p~pattern, p~flags           as given
 *   .PCRE2~version               the PCRE2 library's version
 *
 *   m~position, m~length, m~text      the match
 *   m~group(n | name)                 group n (0 is the match) or the named
 *                                     group: its text, else .nil if it did
 *                                     not take part
 *   m~groupPosition(n | name), m~groupLength(n | name)   0 if it did not
 *   m~groups                          the number of groups, the match not
 *                                     counted
 *
 * Exceptions (condition USER PCRE2Error, the text in the description):
 *   cannot compile pattern 'p': flag 'c' is not one of i m s x n u
 *   cannot compile pattern 'p': at offset n: PCRE2's message
 *   pattern 'p': matching failed: PCRE2's message
 *                                     (a match or resource limit, e.g.)
 *   pattern 'p': matching failed on line n: PCRE2's message      (lines)
 *   pattern 'p' has no group g        (group, groupPosition, groupLength)
 * If ooRexx cannot load rxpcre2, the ::requires fails with ooRexx's own
 * message.
 *
 * Requires ooRexx 5.0 or later.
 *
 * Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).
 */

::requires 'rxpcre2' LIBRARY

::class PCRE2 public

::attribute pattern get
::attribute flags get

::method init
  expose pattern flags names
  use strict arg pattern, flags = ''
  r = self~compileNative(pattern, flags)
  if r \== '' then
    throw user PCRE2Error description ("cannot compile pattern '"pattern"':" r~substr(2))
  names = .nil

::method compileNative private external 'LIBRARY rxpcre2 pcre2_compile_method'
::method execNative private external 'LIBRARY rxpcre2 pcre2_exec_method'
::method linesNative private external 'LIBRARY rxpcre2 pcre2_lines_method'
::method namesNative private external 'LIBRARY rxpcre2 pcre2_names_method'
::method uninit external 'LIBRARY rxpcre2 pcre2_free_method'
::method version class external 'LIBRARY rxpcre2 pcre2_version_method'

::method failed private        -- raise the failure f from a native method
  expose pattern
  use arg f
  throw user PCRE2Error description ("pattern '"pattern"':" f~substr(2))

::method isFailure private     -- whether r is a failure from a native method
  use arg r                    -- (& does not short-circuit)
  if \r~isA(.string) then return .false
  return r~left(1) == '00'x

::method names
  expose names
  if names == .nil then do
    names = .directory~new
    a = self~namesNative
    do i = 1 to a~items by 2
      names[a[i]] = a[i + 1]
    end
  end
  return names~copy

::method match
  use strict arg subject, start = 1
  r = self~execNative(subject, start)
  if r == .nil then return .nil
  if self~isFailure(r) then self~failed(r)
  return .PCRE2Match~new(self, subject, r)

::method matches
  use strict arg subject
  out = .array~new
  start = 1
  do while start <= subject~length + 1
    m = self~match(subject, start)
    if m == .nil then leave
    out~append(m)
    if m~length > 0 then start = m~position + m~length
    else do                   -- an empty match: go on after the character
      start = m~position + 1  -- it is at (in UTF-8 mode, the whole of it)
      if self~flags~caselessPos('u') > 0 then
        do while start <= subject~length
          c = subject~subchar(start)~c2d
          if c < 128 | c >= 192 then leave
          start += 1
        end
    end
  end
  return out

::method lines
  use strict arg text
  r = self~linesNative(text)
  if self~isFailure(r) then self~failed(r)
  return r


::class PCRE2Match public

::attribute pattern get        -- the PCRE2 that matched
::attribute string get         -- the subject

::method init
  expose pattern string spans
  use arg pattern, string, spans   -- position, length of the match and
                                   -- of each group
::method position
  expose spans
  return spans[1]

::method length
  expose spans
  return spans[2]

::method text
  expose string spans
  return string~substr(spans[1], spans[2])

::method groups
  expose spans
  return spans~items % 2 - 1

::method index private         -- the index in spans of group g (number or
  expose pattern spans         -- name)
  use strict arg g
  if \g~dataType('W') then do
    n = pattern~names
    if \n~hasIndex(g) then
      throw user PCRE2Error description ("pattern '"pattern~pattern"' has no group" g)
    g = n[g]
  end
  if g < 0 | g > spans~items % 2 - 1 then
    throw user PCRE2Error description ("pattern '"pattern~pattern"' has no group" g)
  return 2 * g + 1

::method group
  expose string spans
  use strict arg g
  i = self~index(g)
  if spans[i] = 0 then return .nil
  return string~substr(spans[i], spans[i + 1])

::method groupPosition
  expose spans
  use strict arg g
  return spans[self~index(g)]

::method groupLength
  expose spans
  use strict arg g
  return spans[self~index(g) + 1]
