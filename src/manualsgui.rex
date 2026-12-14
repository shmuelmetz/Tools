/* manualsgui.rex -- the manuals on this system, in a window: list them,
search them, show them, and change the settings.

Written by Claude (Opus 5.5), 2026-12-14, for Shmuel (Seymour J.) Metz.
EXPERIMENTAL: tested only on Windows 11; not tested on Linux.
Needs ooRexx 5.3 or later and ooDialog.  This is only a wrapper: the
packages manualsgui.cls (windows) and manuals.cls (everything else) do the
work; manuals.rex is the command line.

usage: rexx manualsgui.rex

Message, after 'manuals: ' on .stderr, with return code 1: those of
manuals.cls (see its comment), if the settings file cannot be read.
*/
  do
    call showManuals
  catch user ManualsError
    .stderr~lineOut('manuals:' condition('O')~description)
    exit 1
  end
  exit 0

::requires 'manualsgui.cls'
