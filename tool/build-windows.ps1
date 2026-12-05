# One-click Windows build -> dist\Leafious_x_y_z_x64-setup.exe  (started by BUILD-EXE.bat)
. (Join-Path $PSScriptRoot 'common.ps1')

try {
  Ensure-Git

  Say 'Checking C++ build tools'
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  $vs = $null
  if (Test-Path $vswhere) { $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
  if (-not $vs) {
    Need-Winget
    Say 'Installing Visual Studio C++ Build Tools (one time, several GB - accept the admin prompt)' 'Yellow'
    Run 'winget' @('install', '-e', '--id', 'Microsoft.VisualStudio.2022.BuildTools', '--accept-package-agreements', '--accept-source-agreements',
                   '--override', '--passive --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended')
  }

  Say 'Checking NuGet (needed for the built-in browser)'
  $env:Path = "$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:Path"
  if (-not (Get-Command nuget -ErrorAction SilentlyContinue)) { Winget-Install 'Microsoft.NuGet' 'NuGet' }

  Ensure-Flutter
  Run 'flutter' @('config', '--enable-windows-desktop')
  Ensure-DevMode
  Prepare-Project

  Say 'Building Leafious for Windows'
  Run 'flutter' @('pub', 'get')
  Run 'flutter' @('build', 'windows', '--release')
  $release = Join-Path $root 'build\windows\x64\runner\Release'
  foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    $src = Join-Path $env:WINDIR "System32\$dll"
    if (Test-Path $src) { Copy-Item $src $release -Force }
  }

  $version = Get-Version
  $verU = $version -replace '\.', '_'
  $dist = Join-Path $root 'dist'
  New-Item -ItemType Directory -Force $dist | Out-Null

  Say 'Making portable zip'
  $portable = Join-Path $dist "Leafious_${verU}_x64-portable.zip"
  if (Test-Path $portable) { Remove-Item $portable }
  Compress-Archive -Path (Join-Path $release '*') -DestinationPath $portable

  Say 'Making installer'
  $candidates = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")
  $iscc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $iscc) {
    Winget-Install 'JRSoftware.InnoSetup' 'Inno Setup'
    $iscc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
  }
  if ($iscc) {
    Run $iscc @("/DMyAppVersion=$version", "/DVerU=$verU", (Join-Path $root 'installer\leafious.iss'))
    Say "DONE: dist\Leafious_${verU}_x64-setup.exe - starting the installer now"
    Get-Process Leafious -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Process (Join-Path $dist "Leafious_${verU}_x64-setup.exe")
  } else {
    Say "DONE: dist\Leafious_${verU}_x64-portable.zip (installer tool unavailable)"
  }
  Start-Process explorer.exe $dist
}
catch { Finish-Fail $_ }
finally { Read-Host "`nPress Enter to close" }
