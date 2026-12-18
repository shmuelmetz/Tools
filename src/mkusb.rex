/* mkusb -- build bootable install media on USB thumb drives.
 *
 * Usage (from an administrator console):
 *   mkusb list
 *   mkusb arcaos   [<disk>] <ArcaOS archive .7z>
 *   mkusb opensuse [<disk>] <openSUSE .iso>
 *   mkusb both     <ArcaOS archive .7z> <openSUSE .iso>
 *
 * Without <disk>, mkusb asks you to insert the stick and uses the USB
 * disk that appears; "both" does that for ArcaOS, then for openSUSE.
 * <disk> is the Windows disk number that "mkusb list" shows. The target is
 * wiped; see mkusb.cls for the checks made first and the environment
 * variables (MKUSB_PROTECT above all).
 *
 * File names with blanks must be in double quotes.
 *
 * Exit codes: 0 done; 1 refused or failed (the message says why);
 *             2 usage.
 *
 * Written by Claude (Opus 5.5), 2026-12-17.
 */
parse arg verb rest
signal on syntax
args = splitArgs(rest)
select
   when verb~caselessEquals('list') then do
      disks = mkusbList()
      if disks~items = 0 then say 'No USB disks found.'
      do d over disks
         say right(d~number, 3) ' ' left(d~model, 22) left(d~serial, 24) ,
             right(format(d~bytes / 1e9,,1), 7) 'GB ' d~labels~makeString('L', ', ')
      end
   end
   when verb~caselessEquals('arcaos') | verb~caselessEquals('opensuse') then do
      select
         when args~items = 2 then do; disk = args[1]; file = args[2]; end
         when args~items = 1 then do; disk = ''; file = args[1]; end
         otherwise signal usage
      end
      if verb~caselessEquals('arcaos') then do
         if disk == '' then disk = mkusbWaitInsert('ArcaOS')
         call mkusbArcaOS disk, file
      end
      else do
         if disk == '' then disk = mkusbWaitInsert('openSUSE')
         call mkusbOpenSUSE disk, file
      end
   end
   when verb~caselessEquals('both') then do
      if args~items \= 2 then signal usage
      call mkusbArcaOS mkusbWaitInsert('ArcaOS'), args[1]
      call mkusbOpenSUSE mkusbWaitInsert('openSUSE'), args[2]
   end
   otherwise signal usage
end
exit 0

usage:
   say 'usage: mkusb list'
   say '       mkusb arcaos   [<disk>] <ArcaOS archive .7z>'
   say '       mkusb opensuse [<disk>] <openSUSE .iso>'
   say '       mkusb both     <ArcaOS archive .7z> <openSUSE .iso>'
   exit 2

syntax:
   c = condition('O')
   if c~code == 98.900 then say c~additional[1]
   else say 'mkusb: error' c~code 'at line' c~position':' c~errortext c~message
   exit 1

/* splitArgs(string) -- blank-separated words; "double quoted" words may
 * contain blanks. */
::routine splitArgs
   use strict arg s
   out = .array~new
   s = s~strip
   do while s \== ''
      if s~left(1) == '"' then parse var s '"' w '"' s
      else parse var s w s
      out~append(w)
      s = s~strip
   end
   return out

::requires 'mkusb.cls'
