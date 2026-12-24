/* webzip.cls -- find the local files that a set of web pages needs, by
following their links.

Written by Claude (Opus 5.6), 2026-12-23, for Seymour J. Metz (Shmuel),
generalized from his webzip.cmd for OS/2.  Needs ooRexx 5.0 or later
with RexxUtil; not for OREXX or TSO/E REXX.  The command is webzip.rex.

Load it with ::requires 'webzip.cls'.  Public routines:

  webFiles(masters [, root [, problems]])
    masters   an array of paths of HTML files
    root      the directory that is the top of the web site, or '' (the
              default) if it is not known.  A link that starts with / is
              taken from here, and a link to a file outside it is refused.
    problems  an array, to which a line is added for each link that was
              not followed (texts below)
    Returns an array of paths: the masters and every file they lead to,
    each once, in the order found.  A path below the current directory is
    given relative to it, any other in full.

  htmlLinks(text)  the links in an HTML text, as an array of URLs
  cssLinks(text)   the links in a style sheet, as an array of URLs

Links are the values of href, src, poster, srcset and (in <object>) data,
quoted either way or not at all, in any letter case, even when a tag runs
over several lines; and url(...) and @import in style sheets, <style>
elements and style attributes.  HTML pages and style sheets are read for
more links; other files are only listed.  Comments and the text of
scripts are ignored, so a file that only a script names is not found.
A link to a directory means its index.html or index.htm.  A URL with a
scheme (http:, mailto: ...) or a host (//host/...) is not local and is
skipped; a query or fragment is dropped.  <base href> is not handled, and
on Windows neither are file names with characters outside ASCII.

No routine prints or raises a condition of its own.  Problem texts:

  file: not found                        (a master)
  file: cannot be read                   (a page or style sheet)
  page: no such file: link
  page: no index.html or index.htm in: link
  page: outside root: link
  page: starts with / but the root is not known: link
*/

  return                      -- nothing to set up

::routine webFiles public
  use strict arg masters, root = '', problems = (.array~new)
  found = .array~new
  seen = .set~new
  todo = .queue~new
  if root \== '' then root = normalPath(root)
  do master over masters
    path = normalPath(master)
    if \SysIsFile(path) then problems~append(master': not found')
    else call note path, found, seen, todo
  end
  do while todo~items > 0
    page = todo~pull
    text = readFile(page)
    if text == .nil then do
      problems~append(shortPath(page)': cannot be read')
      iterate
    end
    if kind(page) == 'CSS' then links = cssLinks(text)
    else links = htmlLinks(text)
    tried = .set~new                       -- report each link once a page
    do link over links
      if tried~hasIndex(link) then iterate
      tried~put(link)
      path = localPath(link, page, root)
      if path == '' then iterate           -- not a local file
      if path == .nil then do
        problems~append(shortPath(page)': starts with / but the root is not known:' link)
        iterate
      end
      if root \== '' then if \isBelow(path, root) then do
        problems~append(shortPath(page)': outside' root':' link)
        iterate
      end
      if SysIsFileDirectory(path) then do
        dir = path
        path = joinPath(dir, 'index.html')
        if \SysIsFile(path) then path = joinPath(dir, 'index.htm')
        if \SysIsFile(path) then do
          problems~append(shortPath(page)': no index.html or index.htm in:' link)
          iterate
        end
      end
      if SysIsFile(path) then call note path, found, seen, todo
      else problems~append(shortPath(page)': no such file:' link)
    end
  end
  return found

::routine htmlLinks public
  use strict arg text
  links = .array~new
  p = 1
  do forever
    p = text~pos('<', p)
    if p = 0 then leave
    if text~match(p, '<!--') then do
      e = text~pos('-->', p + 4)
      if e = 0 then leave
      p = e + 3
      iterate
    end
    n = text~verify(.string~alnum, , p + 1)
    if n = 0 then leave
    tag = text~substr(p + 1, n - p - 1)~lower
    if tag == '' then do                   -- an end tag, <!doctype>, text
      p = p + 1
      iterate
    end
    p = attributes(text, n, tag, links)
    if tag == 'script' | tag == 'style' then do
      e = text~caselessPos('</'tag, p)
      if e = 0 then e = text~length + 1
      if tag == 'style' then links~appendAll(cssLinks(text~substr(p, e - p)))
      p = e
    end
  end
  return links

::routine cssLinks public
  use strict arg text
  links = .array~new
  do forever                               -- take out the comments
    p = text~pos('/*')
    if p = 0 then leave
    e = text~pos('*/', p + 2)
    if e = 0 then e = text~length
    text = text~delStr(p, e + 2 - p)
  end
  p = 1
  do forever
    p = text~caselessPos('url(', p)
    if p = 0 then leave
    p = p + 4
    url = text~substr(p)~strip('L', white())
    q = url~left(1)
    if q == '"' | q == "'" then parse var url (q) url (q)
    else do
      parse var url url ')'
      url = url~strip('B', white())
    end
    if url \== '' then links~append(url)
  end
  p = 1
  do forever                               -- @import "file"; the form with
    p = text~caselessPos('@import', p)     -- url() was found above
    if p = 0 then leave
    p = p + 7
    url = text~substr(p)~strip('L', white())
    q = url~left(1)
    if q == '"' | q == "'" then do
      parse var url (q) url (q)
      if url \== '' then links~append(url)
    end
  end
  return links

/* ------------------------------------------------------------ parsing */

::routine attributes          -- add the links in one tag's attributes to
  use arg text, p, tag, links -- links; return the position after the tag
  n = text~length
  do forever
    p = text~verify(white()'/', , p)
    if p = 0 then return n + 1
    if text~subChar(p) == '>' then return p + 1
    e = text~verify(white()'/>=', 'M', p + 1)
    if e = 0 then return n + 1
    name = text~substr(p, e - p)~lower
    p = text~verify(white(), , e)
    if p = 0 then return n + 1
    if text~subChar(p) \== '=' then iterate    -- it has no value
    p = text~verify(white(), , p + 1)
    if p = 0 then return n + 1
    q = text~subChar(p)
    if q == '"' | q == "'" then do
      e = text~pos(q, p + 1)
      if e = 0 then return n + 1
      value = text~substr(p + 1, e - p - 1)
      p = e + 1
    end
    else do
      e = text~verify(white()'>', 'M', p)
      if e = 0 then e = n + 1
      value = text~substr(p, e - p)
      p = e
    end
    value = unescape(value)
    select
      when name == 'href' & tag == 'base' then nop
      when wordPos(name, 'href src poster') > 0 then links~append(value)
      when name == 'data' & tag == 'object' then links~append(value)
      when name == 'srcset' then links~appendAll(srcset(value))
      when name == 'style' then links~appendAll(cssLinks(value))
      otherwise nop
    end
  end

::routine srcset              -- "url descriptor, url descriptor" -> URLs
  use arg value
  urls = .array~new
  value = value~translate(' ', white())
  do while value~strip \== ''
    parse var value url value
    if url~endsWith(',') then url = url~strip('T', ',')
    else parse var value ',' value
    if url \== '' then urls~append(url)
  end
  return urls

::routine white               -- the characters HTML and CSS call white space
  return '20090A0C0D'x

/* ------------------------------------------------------------ paths */

::routine note                -- list a file once; queue it if it may have
  use arg path, found, seen, todo                       -- links of its own
  key = fileKey(path)
  if seen~hasIndex(key) then return
  seen~put(key)
  found~append(shortPath(path))
  if kind(path) \== '' then todo~queue(path)
  return

::routine kind                -- HTML, CSS or '' (not read for links)
  use arg path
  ext = path~substr(path~lastPos('.') + 1)~lower
  if wordPos(ext, 'html htm xhtml shtml') > 0 then return 'HTML'
  if ext == 'css' then return 'CSS'
  return ''

::routine localPath           -- the full path a link on a page means; '' if
  use arg link, page, root    -- it is not local, .nil if it needs a root
  link = link~strip('B', white())
  parse var link link '#'
  parse var link link '?'
  if link == '' | link~startsWith('//') then return ''
  colon = link~pos(':')
  if colon > 1 then
    if link~left(colon - 1)~verify(.string~alnum'+-.') = 0 then return ''
  link = unpercent(link)
  if link~startsWith('/') then do
    if root == '' then return .nil
    return joinPath(root, link~substr(2))
  end
  return joinPath(.File~new(page)~parent, link)

::routine unpercent           -- %xx -> the character
  use arg s
  out = .mutableBuffer~new
  do forever
    p = s~pos('%')
    if p = 0 then leave
    out~append(s~left(p - 1))
    hex = s~substr(p + 1, 2)
    if hex~verify('0123456789abcdefABCDEF') = 0 then do
      out~append(hex~x2c)
      s = s~substr(p + 3)
    end
    else do                                -- a bare %
      out~append('%')
      s = s~substr(p + 1)
    end
  end
  return out~append(s)~string

::routine joinPath
  use arg dir, name
  return normalPath(dir || .File~separator || name)

::routine normalPath          -- a full path, with no . or .. in it
  use arg path
  sep = .File~separator
  if sep == '\' then path = path~changeStr('/', '\')
  path = .File~new(path)~absolutePath
  start = ''                               -- what .. cannot remove: \\ of
  if sep == '\' & path~startsWith('\\') then do             -- a UNC name
    start = '\\'
    path = path~substr(3)
  end
  parts = .array~new
  do part over path~makeArray(sep)
    if part == '' | part == '.' then iterate
    if part == '..' then do
      if parts~items > 1 | (parts~items = 1 & sep == '/') then parts~delete(parts~items)
    end
    else parts~append(part)
  end
  if sep == '/' then start = '/'
  path = start || parts~toString('L', sep)
  if path~length = 2 & path~endsWith(':') then path = path'\'
  return path

::routine shortPath           -- relative to the current directory if below
  use arg path                -- it (zip stores the name as it is given)
  here = normalPath(directory())
  if \isBelow(path, here) then return path
  return path~substr(here~length + 1)~strip('L', .File~separator)

::routine isBelow
  use arg path, dir
  sep = .File~separator
  if \dir~endsWith(sep) then dir = dir || sep
  return fileKey(path)~startsWith(fileKey(dir))

::routine fileKey             -- equal for two names of the same file: the
  use arg path                -- Windows file systems ignore letter case
  if .File~isCaseSensitive then return path
  return path~upper

::requires 'toolutil.cls'
