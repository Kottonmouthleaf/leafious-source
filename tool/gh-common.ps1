# Shared GitHub helpers for the publish scripts.
$publicRepo = 'Kottonmouthleaf/leafious-updates'   # PUBLIC: website + Windows update pop-up read it
$privateRepo = 'Kottonmouthleaf/leafious-builds'   # PRIVATE: your test builds (apk / ipa)

function Invoke-Gh([string[]]$a) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & gh.exe @a 2>&1 | ForEach-Object { "$_" }
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  $out | Add-Content $log -Encoding UTF8
  return $code
}

function Get-GhText([string[]]$a) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = (& gh.exe @a 2>$null) -join "`n"
  $ErrorActionPreference = $prev
  return $out
}

function Ensure-Gh {
  Say 'Checking GitHub CLI'
  $ghDir = "$env:ProgramFiles\GitHub CLI"
  if (Test-Path "$ghDir\gh.exe") { $env:Path = "$ghDir;$env:Path" }
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Winget-Install 'GitHub.cli' 'GitHub CLI'
    $env:Path = "$ghDir;$env:Path"
  }
  if ((Invoke-Gh @('auth', 'status', '-h', 'github.com')) -ne 0) {
    Say 'Sign in to GitHub (one time): open github.com/login/device and enter the code below' 'Yellow'
    $env:GH_BROWSER = 'cmd /c rem'
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    '' | & gh.exe auth login -h github.com -p https --web 2>&1 | ForEach-Object {
      $line = "$_"; Add-Content -Path $log -Value $line -Encoding UTF8; Write-Host $line
    }
    $code = $LASTEXITCODE; $ErrorActionPreference = $prev
    if ($code -ne 0) { throw 'GitHub sign-in did not finish' }
  }
}

# Reads a notes file and checks it is for this version and has the right section.
function Read-Notes([string]$file, [string]$version, [string]$section) {
  $path = Join-Path $root $file
  if (-not (Test-Path $path)) { throw "$file is missing" }
  $text = (Get-Content $path -Raw -Encoding UTF8).Trim()
  if ($text -notmatch [regex]::Escape("Leafious $version")) { throw "$file is not written for version $version yet" }
  if ($text -notmatch "(?m)^## $section\s*$") { throw "$file has no '## $section' section" }
  return $text
}

# The '## <section>' part of some notes (up to the next '## ' heading).
function Get-Section([string]$text, [string]$section) {
  $m = [regex]::Match($text, "(?ms)^## $section\s*$.*?(?=^## |\z)")
  if ($m.Success) { return $m.Value.Trim() }
  return ''
}

# Uploads files to the PRIVATE builds repo (only you can see it).
function Publish-Private([string]$version, [string[]]$files, [string]$notes) {
  if (-not $files) { return }
  if ((Invoke-Gh @('repo', 'view', $privateRepo)) -ne 0) {
    Say "Creating private repo $privateRepo"
    if ((Invoke-Gh @('repo', 'create', $privateRepo, '--private', '--add-readme', '--description', 'Leafious private test builds')) -ne 0) {
      throw 'could not create the private repo'
    }
  }
  Invoke-Gh @('repo', 'edit', $privateRepo, '--visibility', 'private', '--accept-visibility-change-consequences') | Out-Null
  $tmp = Join-Path $env:TEMP 'leafious-private-notes.md'
  $notes | Set-Content $tmp -Encoding UTF8
  if ((Invoke-Gh @('release', 'view', "v$version", '--repo', $privateRepo)) -eq 0) {
    if ((Invoke-Gh (@('release', 'upload', "v$version") + $files + @('--repo', $privateRepo, '--clobber'))) -ne 0) { throw 'private upload failed' }
  } else {
    if ((Invoke-Gh (@('release', 'create', "v$version") + $files + @('--repo', $privateRepo, '--title', "Leafious $version", '--notes-file', $tmp))) -ne 0) {
      throw 'private release failed'
    }
  }
  Say "Private copy: https://github.com/$privateRepo/releases/tag/v$version"
}
