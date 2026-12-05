# One-click Android build -> dist\Leafious_x_y_z.apk  (started by BUILD-ANDROID.bat)
. (Join-Path $PSScriptRoot 'common.ps1')

try {
  Ensure-Git

  # ---------- Java 17 ----------
  Say 'Checking Java'
  $jdk = Get-ChildItem "$env:ProgramFiles\Microsoft" -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue | Select-Object -Last 1
  if (-not $jdk) {
    Winget-Install 'Microsoft.OpenJDK.17' 'Java 17'
    $jdk = Get-ChildItem "$env:ProgramFiles\Microsoft" -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue | Select-Object -Last 1
  }
  if (-not $jdk) { throw 'Java 17 could not be installed.' }
  $env:JAVA_HOME = $jdk.FullName
  $env:Path = "$($jdk.FullName)\bin;$env:Path"

  # ---------- Android SDK ----------
  Say 'Checking Android SDK'
  $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
  $sdkmanager = Join-Path $sdk 'cmdline-tools\latest\bin\sdkmanager.bat'
  if (-not (Test-Path $sdkmanager)) {
    Say 'Downloading Android command-line tools (one time)' 'Yellow'
    $zip = Join-Path $env:TEMP 'android_cmdline_tools.zip'
    $ok = $false
    foreach ($v in '14742923', '13114758', '11076708') {
      try { Invoke-WebRequest "https://dl.google.com/android/repository/commandlinetools-win-${v}_latest.zip" -OutFile $zip; $ok = $true; break } catch { }
    }
    if (-not $ok) { throw 'Could not download the Android command-line tools.' }
    $tmp = Join-Path $env:TEMP 'android_cmdline_tools'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Run 'tar' @('-xf', $zip, '-C', $env:TEMP)
    Rename-Item (Join-Path $env:TEMP 'cmdline-tools') $tmp -ErrorAction SilentlyContinue
    if (-not (Test-Path $tmp)) { $tmp = Join-Path $env:TEMP 'cmdline-tools' }
    New-Item -ItemType Directory -Force (Join-Path $sdk 'cmdline-tools') | Out-Null
    Move-Item $tmp (Join-Path $sdk 'cmdline-tools\latest') -Force
    Remove-Item $zip -Force
  }
  $env:ANDROID_HOME = $sdk
  $env:ANDROID_SDK_ROOT = $sdk

  Say 'Accepting Android licenses and installing platform tools (one time)'
  $yes = (1..30 | ForEach-Object { 'y' }) -join "`n"
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $yes | & $sdkmanager --licenses 2>&1 | Out-Null
  $ErrorActionPreference = $prev
  Run $sdkmanager @('platform-tools', 'platforms;android-36', 'build-tools;36.0.0')

  Ensure-Flutter
  Run 'flutter' @('config', "--android-sdk=$sdk")
  Ensure-DevMode
  Prepare-Project

  Say 'Building Leafious for Android (first build downloads extra tools - can take 10+ minutes)'
  Run 'flutter' @('pub', 'get')
  Run 'flutter' @('build', 'apk', '--release')

  $version = Get-Version
  $verU = $version -replace '\.', '_'
  $dist = Join-Path $root 'dist'
  New-Item -ItemType Directory -Force $dist | Out-Null
  $apk = Join-Path $dist "Leafious_${verU}.apk"
  Copy-Item (Join-Path $root 'build\app\outputs\flutter-apk\app-release.apk') $apk -Force
  Say "DONE: dist\Leafious_${verU}.apk  - copy it to your phone and tap it to install."
  Start-Process explorer.exe $dist
}
catch { Finish-Fail $_ }
finally { Read-Host "`nPress Enter to close" }
