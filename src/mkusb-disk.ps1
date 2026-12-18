# mkusb-disk.ps1 -- raw-disk helper for mkusb.cls (ooRexx cannot open
# \\.\PhysicalDriveN). Windows only; write, clear and verify need an
# elevated (administrator) session.
#
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File mkusb-disk.ps1
#          -Action list|info|clear|write|verify|hash|letters -Disk N -Image path
#
#   list     one line per USB disk:  number|model|serial|bytes|labels
#   info     the same line for disk N, plus |bus|isboot|issystem
#   clear    remove every partition from disk N (it must be a USB disk)
#   write    copy Image to disk N from sector 0, raw
#   verify   SHA-512 of Image and of the same number of bytes read back
#            from disk N; prints MATCH or MISMATCH
#   hash     SHA-512 of Image
#   letters  rescan disk N and print the drive letters of its volumes
#
# Exit codes: 0 done; 2 bad arguments; 3 not a USB disk, or a boot or
# system disk; 4 an I/O step failed (message on stderr); 5 verify mismatch.
#
# Messages (stderr):
#   "mkusb-disk: disk <n> is <bus>, not USB; refused"
#   "mkusb-disk: disk <n> is a boot or system disk; refused"
#   "mkusb-disk: image <path> not found"
#   "mkusb-disk: writing <path> to disk <n> failed at byte <k>: <reason>"
#   "mkusb-disk: reading disk <n> failed at byte <k>: <reason>"
#
# Written by Claude (Opus 5.5), 2026-12-17.

param(
  [Parameter(Mandatory=$true)][string]$Action,
  [int]$Disk = -1,
  [string]$Image = ''
)
$ErrorActionPreference = 'Stop'
$Block = 4MB

function Fail([int]$code, [string]$msg) { [Console]::Error.WriteLine("mkusb-disk: $msg"); exit $code }

function DiskLine($d) {
  $labels = (Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue |
             Get-Volume -ErrorAction SilentlyContinue |
             ForEach-Object { $_.FileSystemLabel }) -join ','
  "{0}|{1}|{2}|{3}|{4}" -f $d.Number, ($d.FriendlyName.Trim()), ($d.SerialNumber.Trim()), $d.Size, $labels
}

function UsbDisk([int]$n) {
  $d = Get-Disk -Number $n -ErrorAction SilentlyContinue
  if (-not $d) { Fail 2 "there is no disk $n" }
  if ($d.BusType -ne 'USB') { Fail 3 "disk $n is $($d.BusType), not USB; refused" }
  if ($d.IsBoot -or $d.IsSystem) { Fail 3 "disk $n is a boot or system disk; refused" }
  $d
}

function NeedImage { if (-not (Test-Path -LiteralPath $Image -PathType Leaf)) { Fail 2 "image $Image not found" } }

function Sha512File([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA512).Hash.ToLower() }

switch ($Action) {
  'list' {
    Get-Disk | Where-Object BusType -eq 'USB' | ForEach-Object { DiskLine $_ }
  }
  'info' {
    $d = Get-Disk -Number $Disk -ErrorAction SilentlyContinue
    if (-not $d) { Fail 2 "there is no disk $Disk" }
    (DiskLine $d) + "|{0}|{1}|{2}" -f $d.BusType, $d.IsBoot, $d.IsSystem
  }
  'clear' {
    $d = UsbDisk $Disk
    if ($d.IsReadOnly) { Set-Disk -Number $Disk -IsReadOnly $false }
    if ($d.IsOffline)  { Set-Disk -Number $Disk -IsOffline $false }
    if ($d.PartitionStyle -ne 'RAW') { Clear-Disk -Number $Disk -RemoveData -RemoveOEM -Confirm:$false }
    Update-Disk -Number $Disk
  }
  'write' {
    $d = UsbDisk $Disk; NeedImage
    $len = (Get-Item -LiteralPath $Image).Length
    if ($len -gt $d.Size) { Fail 4 "image $Image ($len bytes) is larger than disk $Disk ($($d.Size) bytes)" }
    $src = [IO.File]::OpenRead($Image)
    $dst = New-Object IO.FileStream("\\.\PhysicalDrive$Disk", [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite, $Block, [IO.FileOptions]::WriteThrough)
    $buf = New-Object byte[] $Block; $done = 0L; $next = 256MB
    try {
      while (($n = $src.Read($buf, 0, $Block)) -gt 0) {
        if ($n % 512) { [Array]::Clear($buf, $n, 512 - ($n % 512)); $n += 512 - ($n % 512) }
        $dst.Write($buf, 0, $n); $done += $n
        if ($done -ge $next) { "  {0:N0} of {1:N0} MB written" -f ($done/1MB), ($len/1MB); $next += 256MB }
      }
      $dst.Flush()
    } catch { Fail 4 "writing $Image to disk $Disk failed at byte ${done}: $($_.Exception.Message)" }
    finally { $src.Close(); $dst.Close() }
    "  {0:N0} bytes written to disk {1}" -f $len, $Disk
  }
  'verify' {
    $null = UsbDisk $Disk; NeedImage
    $len = (Get-Item -LiteralPath $Image).Length
    $want = Sha512File $Image
    $sha = [Security.Cryptography.SHA512]::Create()
    $dev = New-Object IO.FileStream("\\.\PhysicalDrive$Disk", [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite, $Block)
    $buf = New-Object byte[] $Block; $done = 0L
    try {
      while ($done -lt $len) {
        $n = $dev.Read($buf, 0, $Block)
        if ($n -le 0) { throw "end of disk" }
        $use = [Math]::Min([long]$n, $len - $done)
        $null = $sha.TransformBlock($buf, 0, [int]$use, $null, 0); $done += $use
      }
      $null = $sha.TransformFinalBlock($buf, 0, 0)
    } catch { Fail 4 "reading disk $Disk failed at byte ${done}: $($_.Exception.Message)" }
    finally { $dev.Close() }
    $got = ($sha.Hash | ForEach-Object { $_.ToString('x2') }) -join ''
    if ($got -eq $want) { "MATCH $want" } else { "MISMATCH image $want disk $got"; exit 5 }
  }
  'hash' { NeedImage; Sha512File $Image }
  'letters' {
    $null = UsbDisk $Disk
    Update-Disk -Number $Disk
    Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue |
      Where-Object { $_.DriveLetter } | ForEach-Object { "$($_.DriveLetter):" }
  }
  default { Fail 2 "unknown action $Action" }
}
exit 0
