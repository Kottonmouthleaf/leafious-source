@echo off
title Leafious - quick code check
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "if (Test-Path 'leafious-update.zip') { Expand-Archive -Path 'leafious-update.zip' -DestinationPath '..' -Force; Remove-Item 'leafious-update.zip' };" ^
  "$f = Join-Path $env:LOCALAPPDATA 'ModBotTools\flutter\bin'; if (Test-Path $f) { $env:Path = \"$f;$env:Path\" };" ^
  "'Leafious check ' + (Get-Date) | Set-Content check-log.txt -Encoding UTF8;" ^
  "flutter pub get 2>&1 | Add-Content check-log.txt -Encoding UTF8;" ^
  "flutter analyze --no-fatal-infos --no-fatal-warnings 2>&1 | Add-Content check-log.txt -Encoding UTF8;" ^
  "'CHECK DONE' | Add-Content check-log.txt -Encoding UTF8"
