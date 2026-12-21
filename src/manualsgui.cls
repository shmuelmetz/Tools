/* manualsgui.cls -- the manuals package in a window: a list of manuals,
page search, and the settings.

Written by Claude (Opus 5.5), 2026-12-14, for Shmuel (Seymour J.) Metz.
EXPERIMENTAL: tested only on Windows 11; not tested on Linux.
Needs ooRexx 5.3 or later and ooDialog; load it with ::requires
manualsgui.cls.  manualsgui.rex is the command.

It is also a test case for ooDialog on other systems than Windows, so it
keeps to what Tom Dyer's Qt port of ooDialog does.  Not used here:
winsystm.cls and OLE, dropping files, \ in names this program makes, and
layouts that need exact pixels (controls have room for other fonts, and
ResizingAdmin places them).  Everything that is not a window is in
manuals.cls, which needs no ooDialog.

The public classes:

  ManualsDialog    the shelf: words to look for, the source, List and
                   Search pages, the manuals found, and the program to
                   show them with
  SettingsDialog   the settings: one list of names and values for each
                   section of the settings file

and the public routine

  showManuals      (settings file, optional) opens the shelf

A USER ManualsError from manuals.cls (see its comment for the messages) is
shown in a message box.  This package throws none of its own.
*/

::routine showManuals public
  use strict arg file = (.Settings~defaultFile)
  .application~setDefaults('O', , .false)
  call defineIds
  shelf = .Shelf~new(.Settings~new(file))
  dlg = .ManualsDialog~new(shelf)
  return dlg~execute('SHOWTOP')

::routine defineIds
  ids = 'IDC_WORDS IDC_SOURCE IDC_LIST IDC_SEARCH IDC_MANUALS IDC_STATUS',
        'IDC_VIEWER IDC_SHOW IDC_SETTINGS IDC_REFRESH IDC_LWORDS IDC_LSOURCE IDC_LVIEWER',
        'IDC_SECTION IDC_LSECTION IDC_HINT IDC_VALUES IDC_NAME IDC_VALUE IDC_LNAME IDC_LVALUE',
        'IDC_BROWSE IDC_SET IDC_REMOVE IDC_DEFAULT IDC_SAVE'
  do i = 1 to ids~words
    .constDir[ids~word(i)] = 1000 + i
  end

/* ------------------------------------------------------------- shelf */

::class ManualsDialog public subclass UserDialog inherit ResizingAdmin

::constant ALL 'All sources'

::method init
  expose shelf rows kind
  use arg shelf
  self~init:super
  rows = .array~new                     -- of arrays (Manual, page)
  kind = ''                             -- of the viewers now offered
  self~create(20, 20, 470, 290, 'Manuals', 'CENTER MINIMIZEBOX MAXIMIZEBOX')

::method defineDialog
  self~createStaticText(IDC_LWORDS, 8, 10, 34, 12, , 'Words:')
  self~createEdit(IDC_WORDS, 44, 8, 170, 13, 'AUTOSCROLLH')
  self~createStaticText(IDC_LSOURCE, 222, 10, 34, 12, , 'Source:')
  self~createComboBox(IDC_SOURCE, 258, 8, 80, 90, 'LIST')
  self~createPushButton(IDC_LIST, 346, 7, 50, 15, 'DEFAULT', 'List', onList)
  self~createPushButton(IDC_SEARCH, 400, 7, 62, 15, , 'Search pages', onSearch)
  self~createListView(IDC_MANUALS, 8, 28, 454, 216, 'REPORT SHOWSELALWAYS SINGLESEL')
  self~createStaticText(IDC_STATUS, 8, 249, 454, 12, , '')
  self~createStaticText(IDC_LVIEWER, 8, 270, 40, 12, , 'Show with:')
  self~createComboBox(IDC_VIEWER, 50, 268, 110, 90, 'LIST')
  self~createPushButton(IDC_SHOW, 166, 267, 50, 15, , 'Show', onShow)
  self~createPushButton(IDC_REFRESH, 290, 267, 54, 15, , 'Refresh', onRefresh)
  self~createPushButton(IDC_SETTINGS, 348, 267, 60, 15, , 'Settings...', onSettings)
  self~createPushButton(IDCANCEL, 412, 267, 50, 15, , 'Close')
  self~connectListViewEvent(IDC_MANUALS, 'ACTIVATE', onShow)
  self~connectListViewEvent(IDC_MANUALS, 'SELECTCHANGED', onSelect)

::method defineSizing         -- the list takes up the change in size
  left   = .array~of('STATIONARY', 'LEFT')
  right  = .array~of('STATIONARY', 'RIGHT')
  top    = .array~of('STATIONARY', 'TOP')
  bottom = .array~of('STATIONARY', 'BOTTOM')
  wide   = .array~of('MYLEFT', 'LEFT')            -- keeps its width
  high   = .array~of('MYTOP', 'TOP')              -- keeps its height
  self~controlSizing(IDC_LWORDS, left, top, wide, high)
  self~controlSizing(IDC_WORDS, left, top, right, high)
  do id over .array~of(IDC_LSOURCE, IDC_SOURCE, IDC_LIST, IDC_SEARCH)
    self~controlSizing(id, right, top, wide, high)
  end
  self~controlSizing(IDC_MANUALS, left, top, right, bottom)
  self~controlSizing(IDC_STATUS, left, bottom, right, high)
  do id over .array~of(IDC_LVIEWER, IDC_VIEWER, IDC_SHOW)
    self~controlSizing(id, left, bottom, wide, high)
  end
  do id over .array~of(IDC_REFRESH, IDC_SETTINGS, IDCANCEL)
    self~controlSizing(id, right, bottom, wide, high)
  end
  return 0

::method initDialog
  expose shelf list status
  list = self~newListView(IDC_MANUALS)
  list~addExtendedStyle('FULLROWSELECT GRIDLINES')
  list~insertColumn(0, 'Product', 62)
  list~insertColumn(1, 'Release', 42)
  list~insertColumn(2, 'Form', 50)
  list~insertColumn(3, 'Title', 112)
  list~insertColumn(4, 'Kind', 26)
  list~insertColumn(5, 'Source', 38)
  status = self~newStatic(IDC_STATUS)
  combo = self~newComboBox(IDC_SOURCE)
  combo~add(self~ALL)
  do s over shelf~sources; combo~add(s~name); end
  combo~selectIndex(1)
  self~offerViewers('PDF')
  self~onList

::method onList unguarded     -- the manuals that hold the words
  expose shelf list status rows
  self~busy('Looking for manuals...')
  source = self~newComboBox(IDC_SOURCE)~selected
  if source == self~ALL then source = ''
  do
    found = shelf~find(self~newEdit(IDC_WORDS)~getText, source)
  catch user ManualsError
    return self~report(condition('O')~description)
  end
  rows = .array~new
  list~deleteAll
  do m over found
    rows~append(.array~of(m, ''))
    list~addRow(, , m~product, m~release, m~form, m~listTitle, m~kind, m~source)
  end
  text = found~items 'manuals'
  problems = shelf~problems
  if problems~items > 0 then text = text'.  Not read:' problems~makeString('L', '; ')
  status~setText(text)
  return 0

::method onSearch unguarded   -- the pages that hold the words
  expose shelf list status rows
  words = self~newEdit(IDC_WORDS)~getText~strip
  if words == '' then do
    status~setText('Type the words to look for')
    return 0
  end
  self~busy('Searching...')
  do
    found = shelf~search(words)
  catch user ManualsError
    return self~report(condition('O')~description)
  end
  rows = .array~new
  list~deleteAll
  do h over found
    m = h[1]
    rows~append(.array~of(m, h[2]))
    list~addRow(, , m~product, m~release, m~form, h[3]~strip, 'p.' h[2], m~source)
  end
  status~setText(found~items 'pages in the collections')
  return 0

::method onSelect unguarded   -- offer the programs for its kind
  expose rows status
  row = self~current
  if row == .nil then return 0
  self~offerViewers(row[1]~kind)
  status~setText(row[1]~title '--' row[1]~file)
  return 0

::method onShow unguarded
  expose shelf status
  row = self~current
  if row == .nil then do
    status~setText('Select a manual first')
    return 0
  end
  self~offerViewers(row[1]~kind)
  name = self~newComboBox(IDC_VIEWER)~selected
  do
    viewer = shelf~show(row[1], row[2], name)
    text = 'Opened' row[1]~file 'with' name
    if row[2] \== '' then if \viewer~showsPage(row[1]~file) then
      text = 'Go to page' row[2]':' name 'cannot be told a page.  ' || text
    status~setText(text)
  catch user ManualsError
    return self~report(condition('O')~description)
  end
  return 0

::method onRefresh unguarded
  expose shelf
  shelf~refresh
  return self~onList

::method onSettings unguarded
  expose shelf kind
  dlg = .SettingsDialog~new(.Settings~new(shelf~settings~file), self)
  if dlg~execute('SHOWTOP') \= self~IDOK then return 0
  shelf = .Shelf~new(dlg~settings)
  kind = ''                             -- the viewers may have changed
  self~offerViewers('PDF')
  return self~onList

::method current private unguarded      -- the selected row, or .nil
  expose list rows
  i = list~selected
  if i < 0 | i >= rows~items then return .nil
  return rows[i + 1]

::method offerViewers private unguarded
  expose shelf kind
  use arg new
  if new == kind then return
  kind = new
  combo = self~newComboBox(IDC_VIEWER)
  combo~deleteAll
  default = shelf~settings~get(shelf~sectionFor(kind), 'default', 'system')
  names = shelf~viewerNames(kind)
  at = 1
  do i = 1 to names~items
    combo~add(names[i])
    if names[i]~caselessEquals(default) then at = i
  end
  combo~selectIndex(at)

::method busy private unguarded
  expose status
  use arg text
  status~setText(text)
  status~update

::method report private unguarded
  expose status
  use arg text
  status~setText(text)
  call messageDialog text, self~hwnd, 'Manuals', 'OK', 'WARNING'
  return 0

/* ---------------------------------------------------------- settings */

::class SettingsDialog public subclass UserDialog inherit ResizingAdmin
::attribute settings get

::method init                 -- settings is changed only in memory until
  expose settings sections    -- Save
  use arg settings, owner
  self~init:super(, , , , owner)
  s = .Settings
  sections = .array~of(,
    .array~of(s~DIRECTORIES, 'documents: the root of the layout.  catalog: where the lists of collections and downloads are.  slash: stands for / in a product name.'),,
    .array~of(s~LAYOUT, 'Where a product''s manuals go under documents, e.g. {product}/{release}.  default, or the name of a product.'),,
    .array~of(s~FOLDERS, 'Other folders to look in.  Name: what to call it.  Value: the directory.'),,
    .array~of(s~PACKAGES, 'managers: auto, none, or any of' managerNames()'.  pacman: the MSYS2 directory.  document folders: subdirectories to look in.'),,
    .array~of(s~VIEWERS, 'A command: %f is the file, %p the page, %u the file as a URL; [ ] holds what to leave out when there is no page.'),,
    .array~of(s~BROWSERS, 'A command: %u is the file as a URL, %f the file.'))
  self~create(30, 30, 420, 240, 'Settings of Manuals', 'CENTER')

::method defineDialog
  self~createStaticText(IDC_LSECTION, 8, 10, 40, 12, , 'Section:')
  self~createComboBox(IDC_SECTION, 50, 8, 110, 90, 'LIST')
  self~createStaticText(IDC_HINT, 8, 27, 404, 22, , '')
  self~createListView(IDC_VALUES, 8, 52, 404, 104, 'REPORT SHOWSELALWAYS SINGLESEL')
  self~createStaticText(IDC_LNAME, 8, 166, 30, 12, , 'Name:')
  self~createEdit(IDC_NAME, 40, 164, 130, 13, 'AUTOSCROLLH')
  self~createStaticText(IDC_LVALUE, 8, 184, 30, 12, , 'Value:')
  self~createEdit(IDC_VALUE, 40, 182, 312, 13, 'AUTOSCROLLH')
  self~createPushButton(IDC_BROWSE, 358, 181, 54, 15, , 'Browse...', onBrowse)
  self~createPushButton(IDC_SET, 8, 216, 50, 15, 'DEFAULT', 'Set', onSet)
  self~createPushButton(IDC_REMOVE, 62, 216, 54, 15, , 'Remove', onRemove)
  self~createPushButton(IDC_DEFAULT, 120, 216, 70, 15, , 'Make default', onDefault)
  self~createPushButton(IDC_SAVE, 304, 216, 50, 15, , 'Save', onSave)
  self~createPushButton(IDCANCEL, 358, 216, 54, 15, , 'Cancel')
  self~connectComboBoxEvent(IDC_SECTION, 'SELCHANGE', onSection)
  self~connectListViewEvent(IDC_VALUES, 'SELECTCHANGED', onSelect)

::method defineSizing
  left   = .array~of('STATIONARY', 'LEFT')
  right  = .array~of('STATIONARY', 'RIGHT')
  top    = .array~of('STATIONARY', 'TOP')
  bottom = .array~of('STATIONARY', 'BOTTOM')
  wide   = .array~of('MYLEFT', 'LEFT')
  high   = .array~of('MYTOP', 'TOP')
  do id over .array~of(IDC_LSECTION, IDC_SECTION)
    self~controlSizing(id, left, top, wide, high)
  end
  self~controlSizing(IDC_HINT, left, top, right, high)
  self~controlSizing(IDC_VALUES, left, top, right, bottom)
  do id over .array~of(IDC_LNAME, IDC_NAME, IDC_LVALUE, IDC_SET, IDC_REMOVE, IDC_DEFAULT)
    self~controlSizing(id, left, bottom, wide, high)
  end
  self~controlSizing(IDC_VALUE, left, bottom, right, high)
  do id over .array~of(IDC_BROWSE, IDC_SAVE, IDCANCEL)
    self~controlSizing(id, right, bottom, wide, high)
  end
  return 0

::method initDialog
  expose sections list combo
  list = self~newListView(IDC_VALUES)
  list~addExtendedStyle('FULLROWSELECT GRIDLINES')
  list~insertColumn(0, 'Name', 80)
  list~insertColumn(1, 'Value', 212)
  combo = self~newComboBox(IDC_SECTION)
  do s over sections
    combo~add(s[1]~left(1)~upper || s[1]~substr(2))
  end
  combo~selectIndex(1)
  self~onSection

::method section private unguarded      -- the array (section, hint) shown
  expose sections combo
  return sections[combo~selectedIndex]

::method isViewers private unguarded
  name = self~section[1]
  return name == .Settings~viewers | name == .Settings~browsers

::method onSection unguarded  -- show a section's names and values
  expose settings list
  section = self~section
  self~newStatic(IDC_HINT)~setText(section[2])
  list~deleteAll
  do n over settings~names(section[1])
    list~addRow(, , n, settings~get(section[1], n))
  end
  self~newEdit(IDC_NAME)~setText('')
  self~newEdit(IDC_VALUE)~setText('')
  button = self~newPushButton(IDC_DEFAULT)
  if self~isViewers then button~enable
  else button~disable
  return 0

::method onSelect unguarded   -- a row's name and value, to change
  expose list
  i = list~selected
  if i < 0 then return 0
  self~newEdit(IDC_NAME)~setText(list~itemText(i, 0))
  self~newEdit(IDC_VALUE)~setText(list~itemText(i, 1))
  return 0

::method onSet unguarded
  expose settings
  name = self~newEdit(IDC_NAME)~getText~strip
  value = self~newEdit(IDC_VALUE)~getText~strip
  problem = ''
  select
    when name == '' then problem = 'Type a name first'
    when name~pos('=') > 0 then problem = 'A name cannot have = in it:' name
    when '[;#'~pos(name~left(1)) > 0 then problem = 'A name cannot begin with' name~left(1)':' name
    otherwise nop
  end
  if problem \== '' then do
    call messageDialog problem, self~hwnd, 'Settings', 'OK', 'WARNING'
    return 0
  end
  settings~set(self~section[1], name, value)
  return self~onSection

::method onRemove unguarded
  expose settings
  settings~drop(self~section[1], self~newEdit(IDC_NAME)~getText)
  return self~onSection

::method onDefault unguarded  -- use the named viewer or browser unless
  expose settings             -- another is asked for
  name = self~newEdit(IDC_NAME)~getText~strip
  if name \== '' & \name~caselessEquals('default') then settings~set(self~section[1], 'default', name)
  return self~onSection

::method onBrowse unguarded   -- a program for a viewer, else a directory
  edit = self~newEdit(IDC_VALUE)
  if self~isViewers then do
    if onWindows() then filter = 'Programs (*.exe)' || '0'x || '*.exe' || '0'x
    else filter = 'All files (*)' || '0'x || '*' || '0'x
    file = fileNameDialog('', self~hwnd, filter, 'LOAD', 'Choose the program')
    if file = 0 then return 0
    if self~section[1] == .Settings~browsers then edit~setText('"'file'" %u')
    else edit~setText('"'file'" %f')
    name = self~newEdit(IDC_NAME)
    if name~getText~strip == '' then do
      base = filespec('N', file)
      if base~right(4)~lower == '.exe' then base = base~left(base~length - 4)
      name~setText(base)
    end
    return 0
  end
  dir = simpleFolderBrowse('Choose a directory', , , , , self)
  if dir \== .nil then if dir \== '' then edit~setText(dir)
  return 0

::method onSave unguarded
  expose settings
  do
    settings~save
  catch user ManualsError
    call messageDialog condition('O')~description, self~hwnd, 'Settings', 'OK', 'WARNING'
    return 0
  end
  return self~ok

::routine managerNames        -- for the hint
  out = .array~new
  do c over managerClasses(); out~append(c~managerName); end
  return out~makeString('L', ', ')

::requires 'manuals.cls'
::requires 'ooDialog.cls'
