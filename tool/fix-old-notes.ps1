# One-time: rewrites the v0.10.1 notes in the new Windows / Mobile format.
$LogName = 'fix-notes-log.txt'
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\gh-common.ps1"
try {
  Ensure-Gh
  $notes = Read-Notes 'release-notes-windows.md' '0.10.1' 'Windows'
  $tmp = Join-Path $env:TEMP 'leafious-notes.md'; $notes | Set-Content $tmp -Encoding UTF8
  if ((Invoke-Gh @('release', 'edit', 'v0.10.1', '--repo', $publicRepo, '--notes-file', $tmp)) -ne 0) { throw 'edit failed' }
  Say 'NOTES FIXED: v0.10.1'
} catch { Say "FIX FAILED: $_" 'Red' }
