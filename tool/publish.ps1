# WINDOWS release. Publishes dist\Leafious_x_y_z_x64-setup.exe on the PUBLIC
# repo github.com/Kottonmouthleaf/leafious-updates with the notes in
# release-notes-windows.md, and marks it "latest" so every installed Leafious
# on Windows gets the update pop-up and the website shows the Windows notes.
# Started by PUBLISH.bat (PUBLISH-WINDOWS).
$LogName = 'publish-log.txt'
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\gh-common.ps1"

try {
  Ensure-Gh
  $version = Get-Version
  $verU = $version -replace '\.', '_'
  $setup = Join-Path $root "dist\Leafious_${verU}_x64-setup.exe"
  if (-not (Test-Path $setup)) { throw "Run BUILD-EXE.bat first - $setup is missing" }
  $notes = Read-Notes 'release-notes-windows.md' $version 'Windows'

  if ((Invoke-Gh @('release', 'view', "v$version", '--repo', $publicRepo)) -eq 0) {
    # Same version already has Mobile notes: keep them and add the Windows part.
    $old = Get-GhText @('release', 'view', "v$version", '--repo', $publicRepo, '--json', 'body', '-q', '.body')
    $mobile = Get-Section $old 'Mobile'
    $body = if ($mobile) { "$notes`n`n$mobile" } else { $notes }
    $tmp = Join-Path $env:TEMP 'leafious-notes.md'; $body | Set-Content $tmp -Encoding UTF8
    Say "v$version is already on GitHub - adding the Windows installer and notes"
    if ((Invoke-Gh @('release', 'upload', "v$version", $setup, '--repo', $publicRepo, '--clobber')) -ne 0) { throw 'upload failed' }
    if ((Invoke-Gh @('release', 'edit', "v$version", '--repo', $publicRepo, '--draft=false', '--prerelease=false', '--latest', '--notes-file', $tmp)) -ne 0) { throw 'editing the release failed' }
  } else {
    $tmp = Join-Path $env:TEMP 'leafious-notes.md'; $notes | Set-Content $tmp -Encoding UTF8
    Say "Publishing Windows v$version"
    if ((Invoke-Gh @('release', 'create', "v$version", $setup, '--repo', $publicRepo, '--title', "Leafious $version",
          '--notes-file', $tmp, '--latest')) -ne 0) { throw 'creating the release failed' }
  }
  Say "PUBLISHED (Windows): https://github.com/$publicRepo/releases/tag/v$version"
} catch {
  Say "PUBLISH FAILED: $_" 'Red'
}
Write-Host "`nYou can close this window."
