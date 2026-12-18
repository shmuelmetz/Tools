/* mkusb.cls -- build bootable install media on USB thumb drives:
 * ArcaOS (Arca Noae's own USB kit, run through DFSee) and openSUSE Leap
 * (a hybrid ISO, written raw). Windows host; run as administrator.
 *
 * Public routines:
 *   mkusbList()                          -> Array of disk Directory objects
 *   mkusbArcaOS(disk, archive)           -> 0 on success
 *   mkusbOpenSUSE(disk, iso)             -> 0 on success
 *   mkusbWaitInsert(what)                -> Windows disk number of the
 *                                           USB disk plugged in after the
 *                                           prompt for <what>
 *
 * Every write path goes through checkTarget, which refuses a disk that is
 * not USB, is a boot or system disk, is larger than MKUSB_MAXGB, or holds a
 * volume whose label is in MKUSB_PROTECT; then it shows the disk and asks
 * for its serial number (or, if it reports none, its size in bytes) to be
 * typed back before anything is written.
 *
 * Environment:
 *   MKUSB_PROTECT  blank-separated volume labels never to overwrite
 *                  (e.g. the thumb drives that carry data)
 *   MKUSB_MAXGB    largest disk accepted, in GB; default 128
 *   MKUSB_WAIT     seconds to wait for an inserted stick; default 60
 *   MKUSB_WORK     work folder for the extracted ArcaOS kit;
 *                  default %TEMP%\mkusb-arcaos
 *   SEVENZIP       7-Zip's 7z.exe; default C:\Program Files\7-Zip\7z.exe
 *
 * Conditions raised (SYNTAX 98.900 via raiseErr), with their text:
 *   "mkusb: not running as administrator (net session rc=<rc>)"
 *   "mkusb: disk <n> holds protected volume <label>; refused"
 *   "mkusb: disk <n> is <size> GB, over MKUSB_MAXGB=<max>; refused"
 *   "mkusb: disk <n>: <helper message>"           (helper refusals)
 *   "mkusb: confirmation for disk <n> did not match; nothing written"
 *   "mkusb: <file> not found"
 *   "mkusb: 7-Zip at <path> not found (set SEVENZIP)"
 *   "mkusb: extracting <archive> ended with rc=<rc>"
 *   "mkusb: <archive> holds no ArcaOS-*.iso / no *.imz / no aosboot.dfs"
 *   "mkusb: <iso> SHA-512 <got> differs from <sha512 file> <want>"
 *   "mkusb: helper <action> for disk <n> ended with rc=<rc>"
 *   "mkusb: DFSee ended with rc=<rc>; disk <n> may be partly written"
 *   "mkusb: no drive letter for disk <n> after rescan; eject and reinsert it"
 *   "mkusb: copy of <iso> to <dest> does not match (SHA-512)"
 *   "mkusb: no new USB disk appeared within <n> seconds of the prompt for <what>"
 *   "mkusb: <k> new USB disks appeared (<numbers>) after the prompt for <what>; insert one at a time"
 *
 * Open caveat: DFSee numbers disks itself. This passes it Windows disk
 * number + 1, which matches DFSee's usual order (PhysicalDrive0 = disk 1),
 * but DFSee shows its own disk list and asks before writing: check the size
 * it names. Not yet run against a real stick.
 *
 * Needs ooRexx 5 (address ... with, ::routine public); keeps SIGNAL ON
 * rather than TRY/CATCH, since the PC has ooRexx 5.2.
 *
 * Written by Claude (Opus 5.5), 2026-12-17.
 */

::routine mkusbList public
   out = helper('list')
   disks = .array~new
   do line over out
      disks~append(parseDisk(line))
   end
   return disks

/* mkusbWaitInsert(what) -- ask for the stick for <what> to be inserted,
 * and return the Windows disk number of the one USB disk that was not
 * there before the prompt. Waits up to MKUSB_WAIT seconds (default 60). */
::routine mkusbWaitInsert public
   use strict arg what
   before = .set~new
   do d over mkusbList(); before~put(d~number); end
   say ''
   say 'Insert the thumb drive for' what', then press Enter.'
   say '(Use a drive you are willing to wipe. Leave the others where they are.)'
   parse pull .
   limit = envOr('MKUSB_WAIT', 60)
   start = .dateTime~new
   do forever
      new = .array~new
      do d over mkusbList()
         if \before~hasIndex(d~number) then new~append(d~number)
      end
      if new~items = 1 then do
         say 'Found it: disk' new[1]'.'
         return new[1]
      end
      if new~items > 1 then
         call raiseErr 'mkusb:' new~items 'new USB disks appeared ('new~makeString('L', ' ')') after the prompt for' what'; insert one at a time'
      if (.dateTime~new - start)~totalSeconds >= limit then leave
      call SysSleep 2
   end
   call raiseErr 'mkusb: no new USB disk appeared within' limit 'seconds of the prompt for' what

::routine mkusbArcaOS public
   use strict arg disk, archive
   call needAdmin
   d = checkTarget(disk)
   if \SysFileExists(archive) then call raiseErr 'mkusb:' archive 'not found'
   work = envOr('MKUSB_WORK', value('TEMP',,'ENVIRONMENT')'\mkusb-arcaos')
   call SysMkDir work
   seven = envOr('SEVENZIP', 'C:\Program Files\7-Zip\7z.exe')
   if \SysFileExists(seven) then call raiseErr 'mkusb: 7-Zip at' seven 'not found (set SEVENZIP)'
   say 'Extracting' archive 'to' work '...'
   address system '"'seven'" x -y -o"'work'" "'archive'"' with output stem junk. error stem err.
   if rc \= 0 then call raiseErr 'mkusb: extracting' archive 'ended with rc='rc
   iso = firstFile(work'\ArcaOS-*.iso', archive, 'ArcaOS-*.iso')
   imz = firstFile(work'\*.imz', archive, '*.imz')
   dfs = firstFile(work'\aosboot.dfs', archive, 'aosboot.dfs')
   dfsee = firstFile(work'\dfsanwin.exe', archive, 'dfsanwin.exe')

   /* Step 4.2 of Arca Noae's readusb.txt: DFSee writes the boot image.
    * DFSee runs in this console and asks before it writes. */
   dfseeDisk = disk + 1
   say ''
   say 'DFSee will list the disks and ask before writing. The target should be'
   say 'its disk' dfseeDisk', about' d~bytes % 1048576 'MiB. Answer N if it is not.'
   here = directory()
   call directory work
   address system '"'dfsee'" -q run aosboot.dfs' dfseeDisk filespec('N', imz)
   dfsRc = rc
   call directory here
   if dfsRc \= 0 then call raiseErr 'mkusb: DFSee ended with rc='dfsRc'; disk' disk 'may be partly written'

   /* Steps 5 and 6: find the stick's volume again, copy the ISO to
    * \ARCA_ISO\ARCAINST.ISO, upper case, and check the copy. */
   letter = stickLetter(disk)
   dest = letter'\ARCA_ISO\ARCAINST.ISO'
   call SysMkDir letter'\ARCA_ISO'
   say 'Copying' iso 'to' dest '...'
   call SysFileCopy iso, dest
   if result \= 0 then call raiseErr 'mkusb: copying' iso 'to' dest 'failed (SysFileCopy rc='result')'
   if hashOf(iso) \== hashOf(dest) then call raiseErr 'mkusb: copy of' iso 'to' dest 'does not match (SHA-512)'
   say 'ArcaOS install stick on disk' disk '('letter') is ready; eject it before removing it.'
   return 0

::routine mkusbOpenSUSE public
   use strict arg disk, iso
   call needAdmin
   d = checkTarget(disk)
   if \SysFileExists(iso) then call raiseErr 'mkusb:' iso 'not found'
   sumFile = iso'.sha512'
   if SysFileExists(sumFile) then do
      want = linein(sumFile)~word(1)~lower
      call stream sumFile, 'c', 'close'
      got = hashOf(iso)
      if got \== want then call raiseErr 'mkusb:' iso 'SHA-512' got 'differs from' sumFile want
      say 'ISO matches' filespec('N', sumFile)'.'
   end
   else say 'No' filespec('N', sumFile) 'beside the ISO; its download is not checked.'
   call helper 'clear', disk
   say 'Writing' iso 'to disk' disk '...'
   call helper 'write', disk, iso, .true
   say 'Reading it back to check ...'
   out = helper('verify', disk, iso)
   say 'Verified:' out[1]~word(1)
   say 'openSUSE install stick on disk' disk 'is ready; eject it before removing it.'
   return 0

/* ---------------------------------------------------------------- */

::routine checkTarget
   use strict arg disk
   if \disk~dataType('W') then call raiseErr 'mkusb: disk number' disk 'is not a whole number'
   out = helper('info', disk)
   d = parseDisk(out[1])
   parse value out[1] with . '|' . '|' . '|' . '|' . '|' bus '|' isBoot '|' isSystem
   if bus \== 'USB' | isBoot = 'True' | isSystem = 'True' then
      call raiseErr 'mkusb: disk' disk 'is' bus', boot='isBoot', system='isSystem'; refused'
   protect = envOr('MKUSB_PROTECT', '')
   do label over d~labels
      if protect~caselessWordPos(label) > 0 then
         call raiseErr 'mkusb: disk' disk 'holds protected volume' label'; refused'
   end
   maxGB = envOr('MKUSB_MAXGB', 128)
   gb = d~bytes / 1e9
   if gb > maxGB then call raiseErr 'mkusb: disk' disk 'is' format(gb,,1) 'GB, over MKUSB_MAXGB='maxGB'; refused'
   say ''
   say 'Target: disk' disk '--' d~model', serial' d~serial',' format(gb,,1) 'GB'
   if d~labels~items > 0 then say '        volumes:' d~labels~makeString('L', ', ')
   say 'EVERYTHING on this disk will be destroyed.'
   if d~serial \== '' then do; key = d~serial; what = 'serial number'; end
   else do; key = d~bytes; what = 'size in bytes'; end
   say 'To go on, type its' what '('key'):'
   parse pull answer
   if answer~strip \== key then call raiseErr 'mkusb: confirmation for disk' disk 'did not match; nothing written'
   return d

::routine parseDisk
   use strict arg line
   parse var line num '|' model '|' serial '|' bytes '|' labels '|' .
   d = .directory~new
   d~number = num; d~model = model; d~serial = serial; d~bytes = bytes
   d~labels = .array~new
   do l over labels~makeArray(',')
      if l~strip \== '' then d~labels~append(l~strip)
   end
   return d

/* helper(action [, disk [, image [, live]]]) -- run mkusb-disk.ps1; with
 * live, its output goes straight to the console (progress); otherwise it
 * is returned as an Array of lines. */
::routine helper
   use arg action, disk = (-1), image = '', live = .false
   parse source . . me
   ps1 = filespec('L', me)'mkusb-disk.ps1'
   cmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File "'ps1'" -Action' action '-Disk' disk
   if image \== '' then cmd = cmd '-Image "'image'"'
   if live then do
      address system cmd
      hrc = rc
      out = .array~new
   end
   else do
      address system cmd with output stem o. error stem e.
      hrc = rc
      out = .array~new
      do i = 1 to o.0; out~append(o.i); end
   end
   if hrc \= 0 then do
      msg = ''
      if \live then do i = 1 to e.0; msg = msg e.i~strip; end
      if msg \= '' then call raiseErr 'mkusb: disk' disk':' msg~strip
      call raiseErr 'mkusb: helper' action 'for disk' disk 'ended with rc='hrc
   end
   return out

::routine stickLetter
   use strict arg disk
   do try = 1 to 5
      out = helper('letters', disk)
      if out~items > 0 then return out[1]
      call SysSleep 3
   end
   say 'Windows has not mounted the stick yet. Eject it, reinsert it, then press Enter.'
   parse pull .
   out = helper('letters', disk)
   if out~items > 0 then return out[1]
   call raiseErr 'mkusb: no drive letter for disk' disk 'after rescan; eject and reinsert it'

::routine hashOf
   use strict arg file
   return helper('hash', -1, file)[1]~strip~lower

::routine firstFile
   use strict arg pattern, archive, what
   call SysFileTree pattern, 'f.', 'FO'
   if f.0 = 0 then call raiseErr 'mkusb:' archive 'holds no' what
   return f.1

::routine needAdmin
   address system 'net session' with output stem o. error stem e.
   if rc \= 0 then call raiseErr 'mkusb: not running as administrator (net session rc='rc')'
   return

::routine envOr
   use strict arg name, default
   v = value(name,,'ENVIRONMENT')
   if v == '' then return default
   return v

::routine raiseErr
   use strict arg text
   raise syntax 98.900 array (text)
