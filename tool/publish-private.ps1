# PRIVATE only: uploads this version's .apk / .ipa (and the Windows installer if
# built) to github.com/Kottonmouthleaf/leafious-builds, which only you can see.
# Does not touch the public update page. Started by PUBLISH-PRIVATE.bat.
$LogName = 'publish-private-log.txt'
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\gh-common.ps1"
try {
  Ensure-Gh
  $version = Get-Version
  $verU = $version -replace '\.', '_'
  $files = @(
    (Join-Path $root "dist\Leafious_${verU}.apk"),
    (Join-Path $root "dist\Leafious_${verU}_iPhone-unsigned.ipa"),
    (Join-Path $root "dist\Leafious_${verU}_x64-setup.exe")
  ) | Where-Object { (Test-Path $_) -and ((Get-Item $_).Length -gt 1MB) }
  if (-not $files) { throw "No builds for $version in dist" }
  $files | ForEach-Object { Say "  + $(Split-Path $_ -Leaf)" }
  Publish-Private $version $files "Leafious $version (private test build)"
  Say 'PRIVATE UPLOAD DONE'
} catch { Say "PRIVATE UPLOAD FAILED: $_" 'Red' }
Write-Host "`nYou can close this window."
