# Builds the Leafious iPhone app without a Mac: sends the code to a PRIVATE
# GitHub repo (only you can see it), GitHub's Mac builds it, and the app is
# downloaded to dist\. Started by BUILD-IPHONE.bat.
$LogName = 'iphone-log.txt'
. "$PSScriptRoot\common.ps1"
$owner = 'Kottonmouthleaf'
$repo = "$owner/leafious-source"

function Invoke-Gh([string[]]$a) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & gh.exe @a 2>&1 | ForEach-Object { "$_" }
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  $out | Add-Content $log -Encoding UTF8
  $script:ghOut = $out
  return $code
}

function Gh-Interactive([string[]]$a, [string]$what) {
  # Device sign-in: the code is shown here and saved in iphone-log.txt.
  $env:GH_BROWSER = 'cmd /c rem'
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  '' | & gh.exe @a 2>&1 | ForEach-Object { $line = "$_"; Add-Content -Path $log -Value $line -Encoding UTF8; Write-Host $line }
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  if ($code -ne 0) { throw "$what did not finish" }
}

try {
  Ensure-Git
  Say 'Checking GitHub CLI'
  $ghDir = "$env:ProgramFiles\GitHub CLI"
  if (Test-Path "$ghDir\gh.exe") { $env:Path = "$ghDir;$env:Path" }
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Winget-Install 'GitHub.cli' 'GitHub CLI'
    $env:Path = "$ghDir;$env:Path"
  }
  if ((Invoke-Gh @('auth', 'status', '-h', 'github.com')) -ne 0) {
    Say 'Sign in to GitHub (one time): open github.com/login/device and enter the code below' 'Yellow'
    Gh-Interactive @('auth', 'login', '-h', 'github.com', '-p', 'https', '-s', 'workflow', '--web') 'GitHub sign-in'
  }
  # Starting a build on GitHub needs the "workflow" permission (one time).
  Invoke-Gh @('auth', 'status', '-h', 'github.com') | Out-Null
  if (($script:ghOut -join "`n") -notmatch 'workflow') {
    Say 'Allow iPhone builds (one time): open github.com/login/device and enter the code below' 'Yellow'
    Gh-Interactive @('auth', 'refresh', '-h', 'github.com', '-s', 'workflow') 'GitHub permission'
  }
  Invoke-Gh @('auth', 'setup-git', '-h', 'github.com') | Out-Null

  if ((Invoke-Gh @('repo', 'view', $repo)) -ne 0) {
    Say "Creating your private code repo $repo (only you can see it)"
    if ((Invoke-Gh @('repo', 'create', $repo, '--private', '--description', 'Leafious source code (private)')) -ne 0) {
      throw 'Could not create the private repo'
    }
  }

  $version = Get-Version
  $verU = $version -replace '\.', '_'
  Say "Sending Leafious $version to GitHub"
  $stage = Join-Path $env:TEMP 'leafious-iphone'
  if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
  $null = robocopy $root $stage /E /NFL /NDL /NJH /NJS /NP `
    /XD (@('build', '.dart_tool', 'dist', 'android', 'ios', 'windows', 'linux', 'macos', 'web', '.idea', '.git') | ForEach-Object { Join-Path $root $_ }) `
    /XF *-log.txt leafious-update.zip *.iml .flutter-plugins-dependencies
  if ($LASTEXITCODE -ge 8) { throw "Copying the code failed (robocopy $LASTEXITCODE)" }
  Push-Location $stage
  try {
    Run 'git' @('init', '-q', '-b', 'main')
    Run 'git' @('add', '-A')
    Run 'git' @('-c', 'user.name=Leafious build', '-c', 'user.email=build@4leaf.local', 'commit', '-q', '-m', "Leafious $version")
    Run 'git' @('push', '-q', '-f', "https://github.com/$repo.git", 'main')
  } finally { Pop-Location }

  Say "Starting the iPhone build on GitHub's Mac"
  $started = $false
  for ($i = 0; $i -lt 8 -and -not $started; $i++) {
    Start-Sleep -Seconds 5
    $started = (Invoke-Gh @('workflow', 'run', 'iphone.yml', '--repo', $repo, '--ref', 'main')) -eq 0
  }
  if (-not $started) { throw 'Could not start the build' }
  Start-Sleep -Seconds 10
  Invoke-Gh @('run', 'list', '--repo', $repo, '--workflow', 'iphone.yml', '-L', '1', '--json', 'databaseId', '-q', '.[0].databaseId') | Out-Null
  $id = ($script:ghOut | Select-Object -Last 1).Trim()
  if (-not $id) { throw 'Could not find the build' }
  Say "Building... (about 10-20 minutes). Watch it live: https://github.com/$repo/actions/runs/$id"
  $ok = (Invoke-Gh @('run', 'watch', $id, '--repo', $repo, '--exit-status', '--interval', '30')) -eq 0
  if (-not $ok) {
    Invoke-Gh @('run', 'view', $id, '--repo', $repo, '--log-failed') | Out-Null
    throw "The iPhone build failed - details are in iphone-log.txt"
  }

  Say 'Downloading the iPhone app'
  $dl = Join-Path $root 'dist\iphone-download'
  if (Test-Path $dl) { Remove-Item $dl -Recurse -Force }
  if ((Invoke-Gh @('run', 'download', $id, '--repo', $repo, '-n', 'Leafious-iPhone', '-D', $dl)) -ne 0) { throw 'Download failed' }
  $ipa = Join-Path $root "dist\Leafious_${verU}_iPhone-unsigned.ipa"
  Move-Item (Join-Path $dl 'Leafious-iPhone-unsigned.ipa') $ipa -Force
  Remove-Item $dl -Recurse -Force
  Say "IPHONE BUILD DONE: $ipa"
} catch {
  Say "IPHONE BUILD FAILED: $_" 'Red'
}
Write-Host "`nYou can close this window."
