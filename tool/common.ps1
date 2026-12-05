# Shared steps for BUILD-EXE.bat and BUILD-ANDROID.bat. Dot-sourced, not run directly.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
if (-not $LogName) { $LogName = 'build-log.txt' }
$log = Join-Path $root $LogName
"Leafious $($LogName -replace '-log.txt','') $(Get-Date)" | Set-Content $log -Encoding UTF8

function Say($msg, $color = 'Green') {
  Write-Host "`n==> $msg" -ForegroundColor $color
  "==> $msg" | Add-Content $log -Encoding UTF8
}

function Run([string]$exe, [string[]]$arguments) {
  "> $exe $($arguments -join ' ')" | Add-Content $log -Encoding UTF8
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & $exe @arguments 2>&1 | ForEach-Object { $line = "$_"; Add-Content -Path $log -Value $line -Encoding UTF8; $line } | Out-Host
  $code = $LASTEXITCODE
  $ErrorActionPreference = $prev
  if ($code -ne 0) { throw "'$exe $($arguments -join ' ')' failed (exit code $code)" }
}

function Need-Winget {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget is missing. Install 'App Installer' from the Microsoft Store, then run this again."
  }
}

function Winget-Install([string]$id, [string]$what) {
  Need-Winget
  Say "Installing $what (one time)" 'Yellow'
  Run 'winget' @('install', '-e', '--id', $id, '--silent', '--accept-package-agreements', '--accept-source-agreements')
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + $env:Path
  $env:Path = "$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:Path"
}

function Ensure-Git {
  Say 'Checking Git'
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Winget-Install 'Git.Git' 'Git'
    $env:Path = "$env:ProgramFiles\Git\cmd;$env:Path"
  }
}

function Ensure-Flutter {
  Say 'Checking Flutter'
  $toolsDir = Join-Path $env:LOCALAPPDATA 'ModBotTools'   # shared with earlier builds, avoids a 2nd download
  $flutterBin = Join-Path $toolsDir 'flutter\bin'
  if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path (Join-Path $flutterBin 'flutter.bat'))) {
      Say 'Downloading Flutter (one time, about 1 GB)' 'Yellow'
      $meta = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
      $hash = $meta.current_release.stable
      $rel = $meta.releases | Where-Object { $_.hash -eq $hash -and $_.channel -eq 'stable' } |
             Sort-Object { if ($_.dart_sdk_arch -eq 'x64') { 0 } else { 1 } } | Select-Object -First 1
      $zip = Join-Path $env:TEMP 'flutter_sdk.zip'
      Invoke-WebRequest "$($meta.base_url)/$($rel.archive)" -OutFile $zip
      New-Item -ItemType Directory -Force $toolsDir | Out-Null
      Run 'tar' @('-xf', $zip, '-C', $toolsDir)
      Remove-Item $zip -Force
    }
    $env:Path = "$flutterBin;$env:Path"
  }
  Run 'flutter' @('--disable-analytics')
}

function Ensure-DevMode {
  Say 'Checking Windows Developer Mode'
  $devKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
  $on = (Get-ItemProperty -Path $devKey -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1
  if ($on) { return }
  Say 'Turning on Developer Mode (one time - click Yes on the admin prompt)' 'Yellow'
  try {
    Start-Process reg.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList @(
      'add', 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock',
      '/t', 'REG_DWORD', '/f', '/v', 'AllowDevelopmentWithoutDevLicense', '/d', '1')
  } catch { }
  $on = (Get-ItemProperty -Path $devKey -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1
  if (-not $on) {
    Start-Process 'ms-settings:developers'
    throw "Developer Mode is still off. Switch 'Developer Mode' On in the Settings window that opened, then run this again."
  }
}

# Creates android/ios/windows folders on first run, then applies Leafious branding.
function Prepare-Project {
  if (-not (Test-Path (Join-Path $root 'windows\runner\main.cpp'))) {
    Say 'Preparing project (first run)'
    Run 'flutter' @('create', '--platforms=windows,android,ios', '--org', 'com.fourleaf', '--project-name', 'leafious', '.')
  }
  Remove-Item (Join-Path $root 'test\widget_test.dart') -ErrorAction SilentlyContinue

  # Windows: window title + icon
  $main = Join-Path $root 'windows\runner\main.cpp'
  if (Test-Path $main) {
    (Get-Content $main -Raw) -replace 'L"(leafious|Leafious)"', 'L"Leafious"' | Set-Content $main -NoNewline
  }
  # Windows: the program file is Leafious.exe (settings stay where they were)
  $cmake = Join-Path $root 'windows\CMakeLists.txt'
  if (Test-Path $cmake) {
    (Get-Content $cmake -Raw) -replace 'set\(BINARY_NAME "[^"]*"\)', 'set(BINARY_NAME "Leafious")' | Set-Content $cmake -NoNewline
  }
  $ico = Join-Path $root 'assets\icons\app_icon.ico'
  $winIco = Join-Path $root 'windows\runner\resources\app_icon.ico'
  if ((Test-Path $ico) -and (Test-Path (Split-Path $winIco))) { Copy-Item $ico $winIco -Force }

  # Android: name, permissions, icon
  $manifest = Join-Path $root 'android\app\src\main\AndroidManifest.xml'
  if (Test-Path $manifest) {
    $m = Get-Content $manifest -Raw
    $m = $m -replace 'android:label="(leafious|Leafious)"', 'android:label="Leafious"'
    if ($m -notmatch 'android.permission.INTERNET') {
      $m = $m -replace '<application', "<uses-permission android:name=`"android.permission.INTERNET`"/>`r`n    <application"
    }
    if ($m -notmatch 'usesCleartextTraffic') {
      # the ChatLeaf panel is served by Leafious itself on http://127.0.0.1
      $m = $m -replace '<application', '<application android:usesCleartextTraffic="true"'
    }
    # Mobile mode: keep running (and talking) while the creator is in the TikTok / Twitch app
    foreach ($perm in @('FOREGROUND_SERVICE', 'FOREGROUND_SERVICE_MEDIA_PLAYBACK', 'POST_NOTIFICATIONS', 'WAKE_LOCK', 'VIBRATE', 'MODIFY_AUDIO_SETTINGS')) {
      if ($m -notmatch "android.permission.$perm`"") {
        $m = $m -replace '<application', "<uses-permission android:name=`"android.permission.$perm`"/>`r`n    <application"
      }
    }
    if ($m -notmatch 'flutter_foreground_task.service.ForegroundService') {
      $m = $m -replace '</application>', "    <service android:name=`"com.pravera.flutter_foreground_task.service.ForegroundService`" android:foregroundServiceType=`"mediaPlayback`" android:stopWithTask=`"false`" android:exported=`"false`"/>`r`n    </application>"
    }
    if ($m -notmatch 'TTS_SERVICE') {
      $m = $m -replace '</manifest>', "    <queries><intent><action android:name=`"android.intent.action.TTS_SERVICE`"/></intent></queries>`r`n</manifest>"
    }
    Set-Content $manifest $m -NoNewline
  }
  $iconSrc = Join-Path $root 'assets\icons\android'
  $res = Join-Path $root 'android\app\src\main\res'
  if ((Test-Path $iconSrc) -and (Test-Path $res)) {
    Get-ChildItem $iconSrc -Directory | ForEach-Object {
      $dest = Join-Path $res $_.Name
      if (Test-Path $dest) { Copy-Item (Join-Path $_.FullName 'ic_launcher.png') $dest -Force }
    }
  }
}

function Get-Version {
  ((Select-String -Path (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)
}

function Finish-Fail($err) {
  Write-Host "`nBUILD FAILED: $err" -ForegroundColor Red
  "BUILD FAILED: $err" | Add-Content $log -Encoding UTF8
  Write-Host "Send build-log.txt (in this folder) to Claude and it'll get fixed." -ForegroundColor Yellow
}
