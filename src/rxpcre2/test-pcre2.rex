/* test-pcre2.rex -- tests of pcre2.cls; run from the directory above
 * (make test).  Says each failure and ends with a count; exit 1 if any
 * failed.  test_pcre2lib.py checks the same cases in Python.
 *
 * Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).
 */
  fails = 0
  say 'PCRE2' .PCRE2~version

  p = .PCRE2~new('(?<=CMS )Pipelines\b', 'i')
  m = p~match('What Is CMS pipelines?')
  call check 'lookbehind', m~position m~length m~text, '13 9 pipelines'
  call check 'no match', p~match('CMS Pipelinesx') == .nil, 1

  p = .PCRE2~new('(?<form>[A-Z]{2}\d{2})-(\d{4})(-(\d+))?')
  m = p~match('see SC24-6252 and GC20-0001-03')
  call check 'groups', m~text m~groups m~group('form') m~group(2) (m~group(4) == .nil) m~groupPosition(3), 'SC24-6252 4 SC24 6252 1 0'
  call check 'start', p~match('see SC24-6252 and GC20-0001-03', 6)~text, 'GC20-0001-03'
  call check 'names', p~names~items p~names['form'], '1 1'
  all = ''
  do m over p~matches('SC24-6252 GC20-0001-03 x'); all = all m~text; end
  call check 'matches', all, ' SC24-6252 GC20-0001-03'

  all = ''
  do m over .PCRE2~new('x*')~matches('axb'); all = all m~position'/'m~length; end
  call check 'empty matches', all, ' 1/0 2/1 3/0 4/0'
  all = ''
  do m over .PCRE2~new('', 'u')~matches('a' || 'C3A9'x || 'b'); all = all m~position; end
  call check 'empty matches, UTF-8', all, ' 1 2 4 5'

  call check 'caseless UTF-8', .PCRE2~new('CAF' || 'C389'x, 'iu')~match('un caf' || 'C3A9'x)~position, 4
  call check 'invalid UTF-8', .PCRE2~new('b', 'u')~match('a' || 'FF'x || 'b')~position, 3

  r = .PCRE2~new('DMS\d{4}E', 'i')~lines('x' || '0a'x || 'msg DMS1292E and dms1137e' || '0a'x || '0a'x || 'DMS0001E')
  s = ''
  do h over r; s = s h[1]'/'h[2]'/'h[3]; end
  call check 'lines', s, ' 2/5/DMS1292E 4/1/DMS0001E'
  call check 'lines, final line feed', .PCRE2~new('^$')~lines('a' || '0a'x || '0a'x)~items, 1

  call expect "a(", '', "cannot compile pattern 'a(': at offset 2: missing closing parenthesis"
  call expect "a", 'iq', "cannot compile pattern 'a': flag 'q' is not one of i m s x n u"
  call expectGroup "pattern '(a)' has no group 2"
  call expectGroup "pattern '(a)' has no group zz"

  say fails 'failed'
  exit fails > 0

check:
  parse arg what, got, want
  if got \== want then do
    say 'FAIL' what': got "'got'", want "'want'"'
    fails += 1
  end
  return

expect:                        -- compiling pattern with flags raises text
  parse arg pattern, flags, text
  got = ''
  do
    .PCRE2~new(pattern, flags)
  catch user PCRE2Error
    got = condition('O')~description
  end
  call check 'error' text, got, text
  return

expectGroup:                   -- the group named in text raises text
  parse arg text
  g = text~word(text~words)
  got = ''
  do
    .PCRE2~new('(a)')~match('a')~group(g)
  catch user PCRE2Error
    got = condition('O')~description
  end
  call check 'error' text, got, text
  return

::requires 'pcre2.cls'
