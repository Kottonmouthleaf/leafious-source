@echo off
title Leafious - Publish Mobile notes (apk/ipa stay private)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\publish-mobile.ps1"
pause
