# MOBILE release (Android + iPhone). Puts the notes in release-notes-mobile.md
# on the PUBLIC repo github.com/Kottonmouthleaf/leafious-updates so the website
# shows them under Mobile. No app files are attached there (Mobile is
# invite-only) and the release is NOT marked "latest", so Windows users never
# get a pop-up for it. The .apk / .ipa go to your PRIVATE builds repo.
# Started by PUBLISH-MOBILE.bat.
$LogName = 'publish-mobile-log.txt'
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\gh-common.ps1"

try {
  Ensure-Gh
  $version = Get-Version
  $verU = $version -replace '\.', '_'
  $notes = Read-Notes 'release-notes-mobile.md' $version 'Mobile'

  if ((Invoke-Gh @('release', 'view', "v$version", '--repo', $publicRepo)) -eq 0) {
    # Same version already has Windows notes: keep them and add/replace the Mobile part.
    $old = Get-GhText @('release', 'view', "v$version", '--repo', $publicRepo, '--json', 'body', '-q', '.body')
    $oldMobile = Get-Section $old 'Mobile'
    $base = if ($oldMobile) { $old.Replace($oldMobile, '').Trim() } else { $old.Trim() }
    $body = "$base`n`n$(Get-Section $notes 'Mobile')"
    $tmp = Join-Path $env:TEMP 'leafious-notes.md'; $body | Set-Content $tmp -Encoding UTF8
    Say "v$version is already on GitHub - adding the Mobile notes"
    if ((Invoke-Gh @('release', 'edit', "v$version", '--repo', $publicRepo, '--draft=false', '--prerelease=false', '--notes-file', $tmp)) -ne 0) { throw 'editing the release failed' }
  } else {
    $tmp = Join-Path $env:TEMP 'leafious-notes.md'; $notes | Set-Content $tmp -Encoding UTF8
    Say "Publishing Mobile notes v$version"
    if ((Invoke-Gh @('release', 'create', "v$version", '--repo', $publicRepo, '--title', "Leafious $version",
          '--notes-file', $tmp, '--latest=false')) -ne 0) { throw 'creating the release failed' }
  }
  Say "PUBLISHED (Mobile notes): https://github.com/$publicRepo/releases/tag/v$version"

  $files = @(
    (Join-Path $root "dist\Leafious_${verU}.apk"),
    (Join-Path $root "dist\Leafious_${verU}_iPhone-unsigned.ipa")
  ) | Where-Object { (Test-Path $_) -and ((Get-Item $_).Length -gt 1MB) }
  Publish-Private $version $files $notes
} catch {
  Say "PUBLISH FAILED: $_" 'Red'
}
Write-Host "`nYou can close this window."
